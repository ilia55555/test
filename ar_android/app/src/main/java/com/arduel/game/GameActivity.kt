package com.arduel.game

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.media.ToneGenerator
import android.opengl.GLES20.*
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Pose
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.CameraNotAvailableException
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

private const val MAX_HP = 100
private const val MAG = 12
private const val HEAD_DMG = 50
private const val BODY_DMG = 20
private const val RESPAWN_MS = 3000L
private const val RELOAD_MS = 1500L

/** A short visible bullet line in world space. */
private class Tracer(val from: FloatArray, val to: FloatArray, val mine: Boolean, val born: Long)

class GameActivity : AppCompatActivity(), GLSurfaceView.Renderer {
    private lateinit var gl: GLSurfaceView
    private var session: Session? = null
    private var installRequested = false
    private lateinit var net: Net
    private val bg = Background()
    private val shader = Shader()
    private lateinit var box: Mesh
    private lateinit var ball: Mesh
    private lateinit var cyl: Mesh

    // calibration: world -> shared game frame
    @Volatile private var calib: Pose = Pose.IDENTITY
    @Volatile private var calibrated = false
    @Volatile private var calibrateRequested = false

    // local player
    @Volatile private var hp = MAX_HP
    @Volatile private var ammo = MAG
    @Volatile private var reloadUntil = 0L
    @Volatile private var deadUntil = 0L
    @Volatile private var kills = 0
    @Volatile private var deaths = 0
    @Volatile private var fireRequested = false
    private var lastShot = 0L
    private var lastSend = 0L
    @Volatile private var hurtFlash = 0L

    // remote player (in shared game frame)
    @Volatile private var remotePose: Pose? = null
    @Volatile private var remoteHp = MAX_HP
    @Volatile private var remoteSeen = 0L
    @Volatile private var hitMarker = 0L
    @Volatile private var aimOnEnemy = false
    private val tracers = java.util.concurrent.CopyOnWriteArrayList<Tracer>()

    private val tone by lazy { ToneGenerator(AudioManager.STREAM_MUSIC, 80) }
    private val vibrator by lazy { getSystemService(VIBRATOR_SERVICE) as Vibrator }

    // HUD
    private lateinit var status: TextView
    private lateinit var score: TextView
    private lateinit var ammoText: TextView
    private lateinit var hpBar: ProgressBar
    private lateinit var enemyBar: ProgressBar
    private lateinit var crosshair: TextView
    private lateinit var flash: View
    private lateinit var center: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        val isHost = intent.getBooleanExtra("host", true)
        val name = intent.getStringExtra("name") ?: "Player"
        net = Net(this, isHost, intent.getStringExtra("ip"), name, ::onNet)
        buildUi(isHost)
    }

    // ------------------------------------------------------------------ UI
    private fun buildUi(isHost: Boolean) {
        val dp = resources.displayMetrics.density
        fun d(v: Int) = (v * dp).toInt()
        val root = FrameLayout(this)
        gl = GLSurfaceView(this).apply {
            preserveEGLContextOnPause = true; setEGLContextClientVersion(2); setEGLConfigChooser(8, 8, 8, 8, 16, 0)
            setRenderer(this@GameActivity); renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
        }
        root.addView(gl)
        flash = View(this).apply { setBackgroundColor(Color.argb(110, 255, 0, 0)); alpha = 0f }
        root.addView(flash, FrameLayout.LayoutParams(-1, -1))
        crosshair = TextView(this).apply { text = "＋"; textSize = 44f; setTextColor(Color.WHITE); setShadowLayer(4f, 0f, 0f, Color.BLACK) }
        root.addView(crosshair, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
        center = TextView(this).apply { textSize = 28f; setTextColor(Color.WHITE); gravity = Gravity.CENTER; setShadowLayer(6f, 0f, 0f, Color.BLACK); setTypeface(typeface, Typeface.BOLD) }
        root.addView(center, FrameLayout.LayoutParams(-1, -2, Gravity.CENTER).apply { topMargin = d(140) })

        val top = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(d(14), d(30), d(14), d(8)); setBackgroundColor(Color.argb(120, 0, 0, 0)) }
        score = TextView(this).apply { textSize = 20f; setTextColor(Color.WHITE); gravity = Gravity.CENTER; setTypeface(typeface, Typeface.BOLD) }
        status = TextView(this).apply { textSize = 13f; setTextColor(Color.rgb(200, 210, 235)); gravity = Gravity.CENTER }
        fun bar(color: Int) = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = MAX_HP; progress = MAX_HP; progressDrawable.setTint(color)
        }
        hpBar = bar(Color.rgb(40, 220, 110)); enemyBar = bar(Color.rgb(255, 70, 70))
        top.addView(score); top.addView(status)
        top.addView(TextView(this).apply { text = "سلامتی شما"; textSize = 11f; setTextColor(Color.LTGRAY) }); top.addView(hpBar)
        top.addView(TextView(this).apply { text = "سلامتی حریف"; textSize = 11f; setTextColor(Color.LTGRAY) }); top.addView(enemyBar)
        root.addView(top, FrameLayout.LayoutParams(-1, -2, Gravity.TOP))

        fun round(color: Int) = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(color); setStroke(d(3), Color.WHITE) }
        val fire = Button(this).apply {
            text = "🔫"; textSize = 34f; background = round(Color.argb(200, 230, 40, 40))
            setOnTouchListener { v, e -> if (e.action == MotionEvent.ACTION_DOWN) { fireRequested = true; v.isPressed = true } else if (e.action == MotionEvent.ACTION_UP) v.isPressed = false; true }
        }
        root.addView(fire, FrameLayout.LayoutParams(d(110), d(110), Gravity.BOTTOM or Gravity.END).apply { setMargins(0, 0, d(24), d(40)) })
        val fire2 = Button(this).apply {
            text = "🔫"; textSize = 26f; background = round(Color.argb(160, 230, 40, 40))
            setOnTouchListener { _, e -> if (e.action == MotionEvent.ACTION_DOWN) fireRequested = true; true }
        }
        root.addView(fire2, FrameLayout.LayoutParams(d(84), d(84), Gravity.BOTTOM or Gravity.START).apply { setMargins(d(24), 0, 0, d(52)) })
        ammoText = TextView(this).apply { textSize = 18f; setTextColor(Color.WHITE); setShadowLayer(4f, 0f, 0f, Color.BLACK); setTypeface(typeface, Typeface.BOLD) }
        root.addView(ammoText, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply { bottomMargin = d(150) })
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
        fun small(t: String, on: () -> Unit) = Button(this).apply {
            text = t; isAllCaps = false; textSize = 13f; setTextColor(Color.WHITE)
            background = GradientDrawable().apply { cornerRadius = d(20).toFloat(); setColor(Color.argb(170, 30, 40, 70)) }
            setPadding(d(14), 0, d(14), 0); setOnClickListener { on() }
            layoutParams = LinearLayout.LayoutParams(-2, d(44)).apply { setMargins(d(4), 0, d(4), 0) }
        }
        row.addView(small("🎯 همگام‌سازی") { calibrateRequested = true })
        row.addView(small("🔄 خشاب") { reload() })
        row.addView(small("✖ خروج") { finish() })
        root.addView(row, FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM).apply { bottomMargin = d(8) })
        setContentView(root)
        center.text = if (isHost) "منتظر حریف…" else "در حال اتصال…"
        hud()
    }

    private fun hud() {
        if (isFinishing) return
        val now = System.currentTimeMillis()
        score.text = "شما $kills  :  $deaths ${net.peerName.ifEmpty { "حریف" }}"
        status.text = when {
            !net.connected -> "اتصال برقرار نیست…"
            !calibrated -> "گوشی‌ها را کنار هم، رو به یک جهت بگیرید و «همگام‌سازی» را بزنید"
            now - remoteSeen > 1500 -> "حریف ردیابی نمی‌شود"
            else -> "متصل ✔"
        }
        hpBar.progress = hp; enemyBar.progress = remoteHp
        ammoText.text = if (now < reloadUntil) "در حال پر کردن خشاب…" else "مهمات: $ammo / $MAG"
        crosshair.setTextColor(if (now - hitMarker < 250) Color.YELLOW else if (aimOnEnemy) Color.RED else Color.WHITE)
        flash.alpha = ((350 - (now - hurtFlash)).coerceAtLeast(0) / 350f)
        center.text = when {
            now < deadUntil -> "💀 کشته شدید!\nبازگشت در ${(deadUntil - now) / 1000 + 1}"
            !net.connected -> center.text.takeIf { it.isNotEmpty() && !it.startsWith("💀") } ?: "اتصال قطع شد…"
            else -> ""
        }
        crosshair.postDelayed(::hud, 100)
    }

    // ------------------------------------------------------------------ lifecycle
    override fun onResume() {
        super.onResume()
        if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.CAMERA), 1); return
        }
        if (session == null) {
            try {
                if (ArCoreApk.getInstance().requestInstall(this, !installRequested) == ArCoreApk.InstallStatus.INSTALL_REQUESTED) { installRequested = true; return }
                session = Session(this).apply {
                    configure(Config(this).apply { focusMode = Config.FocusMode.AUTO; updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE; planeFindingMode = Config.PlaneFindingMode.DISABLED })
                }
            } catch (e: Exception) { Toast.makeText(this, "ARCore در دسترس نیست: ${e.message}", Toast.LENGTH_LONG).show(); finish(); return }
        }
        try { session?.resume() } catch (e: CameraNotAvailableException) { Toast.makeText(this, "دوربین در دسترس نیست", Toast.LENGTH_LONG).show(); finish(); return }
        gl.onResume()
    }

    override fun onPause() { super.onPause(); gl.onPause(); session?.pause() }
    override fun onDestroy() { super.onDestroy(); net.send("BYE"); net.close(); session?.close(); session = null; tone.release() }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (grantResults.firstOrNull() != PackageManager.PERMISSION_GRANTED) { Toast.makeText(this, "مجوز دوربین لازم است", Toast.LENGTH_LONG).show(); finish() }
    }

    // ------------------------------------------------------------------ network
    private fun onNet(msg: String) {
        val p = msg.split(' ')
        when (p[0]) {
            "P" -> if (p.size >= 9) {
                val f = p.subList(1, 9).map { it.toFloat() }
                remotePose = Pose(floatArrayOf(f[0], f[1], f[2]), floatArrayOf(f[3], f[4], f[5], f[6]))
                remoteHp = f[7].toInt(); remoteSeen = System.currentTimeMillis()
            }
            "S" -> if (p.size >= 7) { // opponent shot: origin + end in game frame
                val f = p.subList(1, 7).map { it.toFloat() }
                val c = calib
                tracers += Tracer(c.transformPoint(floatArrayOf(f[0], f[1], f[2])), c.transformPoint(floatArrayOf(f[3], f[4], f[5])), false, System.currentTimeMillis())
                runOnUiThread { tone.startTone(ToneGenerator.TONE_PROP_ACK, 60) }
            }
            "H" -> if (p.size >= 2 && System.currentTimeMillis() >= deadUntil) {
                hp = (hp - p[1].toInt()).coerceAtLeast(0); hurtFlash = System.currentTimeMillis()
                vibe(120)
                if (hp == 0) {
                    deaths++; deadUntil = System.currentTimeMillis() + RESPAWN_MS; net.send("K")
                    vibe(500)
                    crosshair.postDelayed({ hp = MAX_HP; ammo = MAG }, RESPAWN_MS)
                }
            }
            "K" -> { kills++; runOnUiThread { tone.startTone(ToneGenerator.TONE_CDMA_CONFIRM, 400) } }
            "C" -> runOnUiThread { Toast.makeText(this, "حریف همگام‌سازی کرد", Toast.LENGTH_SHORT).show() }
            "BYE" -> { net.connected = false }
        }
    }

    private fun vibe(ms: Long) { try { vibrator.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE)) } catch (_: Exception) { } }

    private fun reload() {
        if (System.currentTimeMillis() < reloadUntil || ammo == MAG) return
        reloadUntil = System.currentTimeMillis() + RELOAD_MS
        crosshair.postDelayed({ ammo = MAG }, RELOAD_MS)
    }

    // ------------------------------------------------------------------ rendering
    override fun onSurfaceCreated(g: GL10?, config: EGLConfig?) {
        glClearColor(0f, 0f, 0f, 1f)
        bg.init(); shader.init()
        box = Mesh.box(); ball = Mesh.sphere(); cyl = Mesh.cylinder()
        glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
    }

    override fun onSurfaceChanged(g: GL10?, width: Int, height: Int) {
        glViewport(0, 0, width, height)
        session?.setDisplayGeometry(display?.rotation ?: 0, width, height)
    }

    private val view = FloatArray(16)
    private val proj = FloatArray(16)
    private val vp = FloatArray(16)

    override fun onDrawFrame(g: GL10?) {
        glClear(GL_COLOR_BUFFER_BIT or GL_DEPTH_BUFFER_BIT)
        val s = session ?: return
        s.setCameraTextureName(bg.textureId)
        val frame = try { s.update() } catch (_: Exception) { return }
        bg.draw(frame)
        val cam = frame.camera
        if (cam.trackingState != TrackingState.TRACKING) return
        val pose = cam.displayOrientedPose
        val now = System.currentTimeMillis()

        if (calibrateRequested) {
            calibrateRequested = false
            val z = pose.zAxis // forward = -z
            val yaw = atan2(z[0], z[2]) // rotation about Y that maps game -Z onto the horizontal forward
            calib = Pose(pose.translation, floatArrayOf(0f, sin(yaw / 2), 0f, cos(yaw / 2)))
            calibrated = true; net.send("C")
            runOnUiThread { Toast.makeText(this, "همگام‌سازی شد ✔", Toast.LENGTH_SHORT).show() }
        }
        val c = calib
        val gamePose = c.inverse().compose(pose)

        if (now - lastSend > 50 && net.connected) {
            lastSend = now
            val t = gamePose.translation; val q = gamePose.rotationQuaternion
            net.send("P %.3f %.3f %.3f %.4f %.4f %.4f %.4f %d".format(java.util.Locale.US, t[0], t[1], t[2], q[0], q[1], q[2], q[3], hp))
        }

        cam.getViewMatrix(view, 0); cam.getProjectionMatrix(proj, 0, 0.05f, 100f)
        Matrix.multiplyMM(vp, 0, proj, 0, view, 0)

        // opponent in my world
        val rp = remotePose
        val enemy = if (rp != null && now - remoteSeen < 1500) c.compose(rp) else null
        val origin = pose.translation
        val zf = pose.zAxis; val dir = floatArrayOf(-zf[0], -zf[1], -zf[2])
        val aim = enemy?.let { hitTest(origin, dir, it) }
        aimOnEnemy = aim != null

        if (fireRequested) {
            fireRequested = false
            if (now >= deadUntil && now >= reloadUntil && now - lastShot > 160) {
                if (ammo == 0) runOnUiThread { reload() } else {
                    ammo--; lastShot = now
                    val dist = aim?.first ?: 25f
                    val start = pose.transformPoint(floatArrayOf(0.06f, -0.08f, -0.1f))
                    val end = FloatArray(3) { origin[it] + dir[it] * dist }
                    tracers += Tracer(start, end, true, now)
                    val inv = c.inverse(); val gs = inv.transformPoint(start); val ge = inv.transformPoint(end)
                    net.send("S %.3f %.3f %.3f %.3f %.3f %.3f".format(java.util.Locale.US, gs[0], gs[1], gs[2], ge[0], ge[1], ge[2]))
                    runOnUiThread { tone.startTone(ToneGenerator.TONE_PROP_BEEP, 40) }
                    vibe(30)
                    if (aim != null && remoteHp > 0) { net.send("H ${aim.second}"); hitMarker = now }
                    if (ammo == 0) runOnUiThread { reload() }
                }
            }
        }

        glUseProgram(shader.prog)
        enemy?.let { drawEnemy(it, now) }
        tracers.removeAll { now - it.born > 180 }
        for (t in tracers) drawBeam(t.from, t.to, if (t.mine) floatArrayOf(1f, .9f, .3f, .9f) else floatArrayOf(1f, .2f, .2f, .9f))
    }

    /** Head + body of the opponent derived from their phone pose. Returns world positions. */
    private fun enemyParts(p: Pose): Pair<FloatArray, FloatArray> {
        val t = p.translation; val z = p.zAxis
        var fx = -z[0]; var fz = -z[2]; val l = sqrt(fx * fx + fz * fz).coerceAtLeast(1e-4f); fx /= l; fz /= l
        val head = floatArrayOf(t[0] - fx * 0.3f, t[1] + 0.05f, t[2] - fz * 0.3f)
        return head to floatArrayOf(head[0], head[1] - 1.45f, head[2]) // body bottom
    }

    /** Returns distance and damage if the ray hits the opponent. */
    private fun hitTest(o: FloatArray, d: FloatArray, p: Pose): Pair<Float, Int>? {
        val (head, foot) = enemyParts(p)
        var best: Pair<Float, Int>? = null
        // head sphere r=0.16
        run {
            val ox = o[0] - head[0]; val oy = o[1] - head[1]; val oz = o[2] - head[2]
            val b = ox * d[0] + oy * d[1] + oz * d[2]; val cc = ox * ox + oy * oy + oz * oz - 0.16f * 0.16f
            val disc = b * b - cc
            if (disc >= 0) { val t = -b - sqrt(disc); if (t > 0) best = t to HEAD_DMG }
        }
        // body: vertical cylinder r=0.26 from foot to neck
        run {
            val ox = o[0] - foot[0]; val oz = o[2] - foot[2]
            val a = d[0] * d[0] + d[2] * d[2]; if (a < 1e-6f) return@run
            val b = ox * d[0] + oz * d[2]; val cc = ox * ox + oz * oz - 0.26f * 0.26f
            val disc = b * b - a * cc; if (disc < 0) return@run
            val t = (-b - sqrt(disc)) / a
            val y = o[1] + d[1] * t
            if (t > 0 && y >= foot[1] && y <= head[1] - 0.16f && (best == null || t < best!!.first)) best = t to BODY_DMG
        }
        return best
    }

    private val model = FloatArray(16)
    private val mvp = FloatArray(16)
    private fun drawMesh(mesh: Mesh, color: FloatArray, glow: Float = 0f) {
        Matrix.multiplyMM(mvp, 0, vp, 0, model, 0)
        val prog = shader.prog
        glUniformMatrix4fv(glGetUniformLocation(prog, "mvp"), 1, false, mvp, 0)
        glUniformMatrix4fv(glGetUniformLocation(prog, "model"), 1, false, model, 0)
        glUniform4fv(glGetUniformLocation(prog, "color"), 1, color, 0)
        glUniform1f(glGetUniformLocation(prog, "glow"), glow)
        mesh.draw(prog)
    }

    private fun drawEnemy(p: Pose, now: Long) {
        val (head, foot) = enemyParts(p)
        val hit = now - hitMarker < 150
        val dead = remoteHp <= 0
        val body = when { dead -> floatArrayOf(.4f, .4f, .4f, .5f); hit -> floatArrayOf(1f, 1f, 1f, .85f); else -> floatArrayOf(1f, .25f, .2f, .55f) }
        Matrix.setIdentityM(model, 0); Matrix.translateM(model, 0, head[0], head[1], head[2]); Matrix.scaleM(model, 0, .16f, .16f, .16f)
        drawMesh(ball, if (dead) body else floatArrayOf(1f, .8f, .2f, .7f), if (hit) 1f else .2f)
        Matrix.setIdentityM(model, 0); Matrix.translateM(model, 0, foot[0], foot[1], foot[2]); Matrix.scaleM(model, 0, .26f, 1.45f - .16f, .26f)
        drawMesh(cyl, body, if (hit) 1f else .1f)
        // their phone / gun
        p.toMatrix(model, 0); Matrix.translateM(model, 0, 0f, 0f, -0.08f); Matrix.scaleM(model, 0, .08f, .05f, .3f)
        drawMesh(box, floatArrayOf(.15f, .15f, .18f, 1f))
        // floating HP bar
        val w = .5f * remoteHp / MAX_HP
        Matrix.setIdentityM(model, 0); Matrix.translateM(model, 0, head[0], head[1] + .3f, head[2]); Matrix.scaleM(model, 0, w.coerceAtLeast(.01f), .05f, .05f)
        drawMesh(box, floatArrayOf(.2f, 1f, .4f, .9f), 1f)
    }

    private fun drawBeam(a: FloatArray, b: FloatArray, color: FloatArray) {
        val dx = b[0] - a[0]; val dy = b[1] - a[1]; val dz = b[2] - a[2]
        val len = sqrt(dx * dx + dy * dy + dz * dz).coerceAtLeast(1e-3f)
        val zx = dx / len; val zy = dy / len; val zz = dz / len
        var ux = 0f; var uy = 1f; var uz = 0f
        if (kotlin.math.abs(zy) > .95f) { ux = 1f; uy = 0f }
        var xx = uy * zz - uz * zy; var xy = uz * zx - ux * zz; var xz = ux * zy - uy * zx
        val xl = sqrt(xx * xx + xy * xy + xz * xz); xx /= xl; xy /= xl; xz /= xl
        val yx = zy * xz - zz * xy; val yy = zz * xx - zx * xz; val yz = zx * xy - zy * xx
        val m = floatArrayOf(xx, xy, xz, 0f, yx, yy, yz, 0f, zx, zy, zz, 0f, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, 1f)
        System.arraycopy(m, 0, model, 0, 16)
        Matrix.scaleM(model, 0, .012f, .012f, len)
        drawMesh(box, color, 1f)
    }
}
