package com.arduel.game

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlertDialog
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PointF
import android.graphics.RectF
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.text.InputFilter
import android.util.Size
import android.view.WindowManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.pose.Pose
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sqrt

/** One incoming-damage indicator: absolute compass bearing the shot came from. */
class DamageDir(val bearing: Float, val born: Long)
class Feed(val text: String, val color: Int, val born: Long)

/**
 * Laser-tag style AR for several players in two teams. Bodies are found with ML Kit pose detection;
 * a body only counts as an enemy when it matches a pre-game scan of an enemy player whose phone is
 * connected over Wi-Fi and raised (aiming).
 */
class GameActivity : AppCompatActivity(), SensorEventListener {
    companion object {
        const val MAG = 12
        const val RELOAD_MS = 1600L
        const val MAX_HP = 100
        const val HEAD_DMG = 45
        const val BODY_DMG = 18
        const val RESPAWN_MS = 5000L
        const val FIRE_GAP_MS = 150L
        const val MATCH = 0.72f
        val TEAM_COLORS = intArrayOf(Color.rgb(40, 150, 255), Color.rgb(255, 70, 70))
    }

    lateinit var hub: Hub; private set
    private lateinit var sfx: Sfx
    private lateinit var hud: HudView
    private lateinit var preview: PreviewView
    private val vibrator by lazy { getSystemService(VIBRATOR_SERVICE) as Vibrator }
    private val sensors by lazy { getSystemService(SENSOR_SERVICE) as SensorManager }
    private val camExec = Executors.newSingleThreadExecutor()
    private val detector = PoseDetection.getClient(PoseDetectorOptions.Builder().setDetectorMode(PoseDetectorOptions.STREAM_MODE).build())

    // ---- shared with HudView
    @Volatile var triggerDown = false
    @Volatile var target: Target? = null
    @Volatile var aimOnEnemy = false
    @Volatile var hp = MAX_HP
    @Volatile var ammo = MAG
    @Volatile var reloadUntil = 0L
    @Volatile var deadUntil = 0L
    @Volatile var lastShot = 0L
    @Volatile var hitTime = 0L
    @Volatile var lastHead = false
    @Volatile var hurtTime = 0L
    @Volatile var enemyShotTime = 0L
    @Volatile var killBanner = 0L
    @Volatile var killBannerText = ""
    @Volatile var playing = false
    @Volatile var startAt = 0L
    @Volatile var scanning = false
    @Volatile var scanProgress = 0f
    @Volatile var scanTargetId = -1
    @Volatile var azimuth = 0f
    @Volatile var distanceM = 0f
    @Volatile var enemyId = -1          // confirmed enemy currently on screen
    val popups = CopyOnWriteArrayList<Popup>()
    val damageDirs = CopyOnWriteArrayList<DamageDir>()
    val feed = CopyOnWriteArrayList<Feed>()
    val signatures = ConcurrentHashMap<Int, FloatArray>()

    private var targetSeen = 0L
    private val scanSamples = ArrayList<FloatArray>()
    private val sims = ConcurrentHashMap<Int, Float>()
    @Volatile private var wristsUp = true
    @Volatile private var myArmed = false

    val myTeam get() = hub.me?.team ?: 0
    val enemies get() = hub.players.values.filter { it.id != hub.myId && it.team != myTeam }.sortedBy { it.id }
    val allScanned get() = enemies.isNotEmpty() && enemies.all { signatures.containsKey(it.id) }
    val enemyConfirmed get() = enemyId >= 0
    fun teamScore(t: Int) = hub.players.values.filter { it.team == t }.sumOf { it.kills }
    fun targetPlayer() = hub.players[enemyId]

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (android.os.Build.VERSION.SDK_INT >= 28)
            window.attributes = window.attributes.apply { layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES }
        WindowCompat.setDecorFitsSystemWindows(window, false)
        sfx = Sfx(this)
        try {
            hub = Hub(this, intent.getBooleanExtra("host", true), intent.getStringExtra("ip"), intent.getStringExtra("name") ?: "Player", ::onNet) { }
        } catch (e: Exception) {
            Toast.makeText(this, "خطای شبکه: ${e.message}", Toast.LENGTH_LONG).show(); finish(); return
        }
        preview = PreviewView(this).apply { scaleType = PreviewView.ScaleType.FILL_CENTER; implementationMode = PreviewView.ImplementationMode.COMPATIBLE }
        hud = HudView(this, this)
        setContentView(FrameLayout(this).apply { setBackgroundColor(Color.BLACK); addView(preview); addView(hud) })
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) startCamera()
        else requestPermissions(arrayOf(Manifest.permission.CAMERA), 1)
        immersive()
        tick()
    }

    // ------------------------------------------------------------------ fullscreen
    private fun immersive() {
        WindowInsetsControllerCompat(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.systemBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
    }
    override fun onWindowFocusChanged(hasFocus: Boolean) { super.onWindowFocusChanged(hasFocus); if (hasFocus) immersive() }

    override fun onResume() {
        super.onResume(); immersive()
        listOf(Sensor.TYPE_GRAVITY, Sensor.TYPE_ROTATION_VECTOR).forEach { t -> sensors.getDefaultSensor(t)?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) } }
        if (sensors.getDefaultSensor(Sensor.TYPE_GRAVITY) == null) sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_UI) }
    }
    override fun onPause() { super.onPause(); sensors.unregisterListener(this) }

    // ------------------------------------------------------------------ sensors
    private val rotM = FloatArray(9); private val rotR = FloatArray(9); private val ori = FloatArray(3)
    override fun onSensorChanged(e: SensorEvent) {
        when (e.sensor.type) {
            Sensor.TYPE_ROTATION_VECTOR -> {
                SensorManager.getRotationMatrixFromVector(rotM, e.values)
                // portrait, camera looking forward
                SensorManager.remapCoordinateSystem(rotM, SensorManager.AXIS_X, SensorManager.AXIS_Z, rotR)
                SensorManager.getOrientation(rotR, ori)
                azimuth = ((Math.toDegrees(ori[0].toDouble()) + 360) % 360).toFloat()
            }
            else -> {
                val x = e.values[0]; val y = e.values[1]; val z = e.values[2]
                val g = sqrt(x * x + y * y + z * z).coerceAtLeast(0.1f)
                myArmed = y / g > 0.55f && abs(z / g) < 0.8f
            }
        }
    }
    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    // ------------------------------------------------------------------ camera + detection
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) startCamera()
        else { Toast.makeText(this, "مجوز دوربین لازم است", Toast.LENGTH_LONG).show(); finish() }
    }

    private fun startCamera() {
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            try {
                val provider = future.get()
                val sel = ResolutionSelector.Builder().setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY).build()
                val asel = ResolutionSelector.Builder().setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
                    .setResolutionStrategy(ResolutionStrategy(Size(640, 480), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER)).build()
                val pv = Preview.Builder().setResolutionSelector(sel).build().also { it.surfaceProvider = preview.surfaceProvider }
                val analysis = ImageAnalysis.Builder().setResolutionSelector(asel).setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
                analysis.setAnalyzer(camExec, ::analyze)
                provider.unbindAll()
                provider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, pv, analysis)
            } catch (e: Exception) { Toast.makeText(this, "خطای دوربین: ${e.message}", Toast.LENGTH_LONG).show() }
        }, mainExecutor)
    }

    @SuppressLint("UnsafeOptInUsageError")
    private fun analyze(img: ImageProxy) {
        val bmp: Bitmap = try {
            val raw = img.toBitmap(); val rot = img.imageInfo.rotationDegrees
            if (rot == 0) raw else Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, android.graphics.Matrix().apply { postRotate(rot.toFloat()) }, false)
        } catch (_: Exception) { img.close(); return }
        img.close()
        try {
            val pose = Tasks.await(detector.process(InputImage.fromBitmap(bmp, 0)))
            appearance(pose, bmp)
            runOnUiThread { updateTarget(pose, bmp.width, bmp.height) }
        } catch (_: Exception) { }
    }

    /** HSV colour histogram of torso + legs (identifies players by clothing). */
    private fun appearance(pose: Pose, bmp: Bitmap) {
        fun p(t: Int) = pose.getPoseLandmark(t)?.takeIf { it.inFrameLikelihood > 0.5f }?.position
        val ls = p(PoseLandmark.LEFT_SHOULDER); val rs = p(PoseLandmark.RIGHT_SHOULDER)
        if (ls == null || rs == null) { sims.clear(); enemyId = -1; return }
        val lh = p(PoseLandmark.LEFT_HIP); val rh = p(PoseLandmark.RIGHT_HIP)
        val sw = abs(ls.x - rs.x).coerceAtLeast(8f)
        val top = (ls.y + rs.y) / 2 + sw * 0.1f
        val hipY = if (lh != null && rh != null) (lh.y + rh.y) / 2 else top + sw * 1.3f
        val left = minOf(ls.x, rs.x) + sw * 0.15f; val right = maxOf(ls.x, rs.x) - sw * 0.15f
        val legs = hipY + (hipY - top) * 0.8f
        val hist = FloatArray(72); val hsv = FloatArray(3)
        fun region(y0: Float, y1: Float, off: Int) {
            val x0 = left.toInt().coerceIn(0, bmp.width - 1); val x1 = right.toInt().coerceIn(0, bmp.width - 1)
            val a = y0.toInt().coerceIn(0, bmp.height - 1); val b = y1.toInt().coerceIn(0, bmp.height - 1)
            if (x1 - x0 < 4 || b - a < 4) return
            val sx = max(1, (x1 - x0) / 24); val sy = max(1, (b - a) / 24)
            var y = a
            while (y < b) { var x = x0; while (x < x1) {
                Color.colorToHSV(bmp.getPixel(x, y), hsv)
                val bin = if (hsv[1] < 0.2f || hsv[2] < 0.15f) 24 + (hsv[2] * 11.99f).toInt() else (hsv[0] / 30f).toInt().coerceIn(0, 11) * 2 + if (hsv[2] > 0.55f) 1 else 0
                hist[off + bin]++; x += sx }; y += sy }
        }
        region(top, hipY, 0); region(hipY, legs, 36)
        for (o in intArrayOf(0, 36)) { val sum = (o until o + 36).sumOf { hist[it].toDouble() }.toFloat(); if (sum > 0) for (i in o until o + 36) hist[i] /= sum }

        if (scanning) {
            scanSamples += hist; scanProgress = scanSamples.size / 25f
            if (scanSamples.size >= 25) {
                val id = scanTargetId
                signatures[id] = FloatArray(72) { i -> scanSamples.sumOf { it[i].toDouble() }.toFloat() / scanSamples.size }
                scanning = false
                runOnUiThread { sfx.play(sfx.kill, 0.6f); vibe(60); scanTargetId = enemies.firstOrNull { !signatures.containsKey(it.id) }?.id ?: -1 }
            }
        }
        val legsValid = (36 until 72).any { hist[it] > 0 }
        var best = -1; var bestSim = 0f
        for ((id, sig) in signatures) {
            fun bc(o: Int) = (o until o + 36).sumOf { sqrt((sig[it] * hist[it]).toDouble()) }.toFloat()
            val raw = if (legsValid) bc(0) * 0.65f + bc(36) * 0.35f else bc(0)
            val s = (sims[id] ?: raw) * 0.6f + raw * 0.4f
            sims[id] = s
            if (s > bestSim) { bestSim = s; best = id }
        }
        val lw = p(PoseLandmark.LEFT_WRIST); val rw = p(PoseLandmark.RIGHT_WRIST)
        wristsUp = (lw == null && rw == null) || listOfNotNull(lw, rw).any { it.y < hipY + sw * 0.2f }
        distanceM = (0.40f * bmp.width * 0.85f / sw).coerceIn(0.5f, 40f)
        val pl = hub.players[best]
        val now = System.currentTimeMillis()
        enemyId = if (pl != null && bestSim > MATCH && wristsUp && pl.team != myTeam && pl.armed && now - pl.lastSeen < 2000 && pl.hp > 0) best else -1
    }

    fun similarityTo(id: Int) = sims[id] ?: 0f

    /** Maps ML Kit landmarks (upright image px) to HUD px for a FILL_CENTER preview. */
    private fun updateTarget(pose: Pose, iw: Int, ih: Int) {
        val vw = hud.width.toFloat(); val vh = hud.height.toFloat()
        if (vw == 0f) return
        val s = max(vw / iw, vh / ih); val ox = (vw - iw * s) / 2; val oy = (vh - ih * s) / 2
        fun lm(type: Int): PointF? = pose.getPoseLandmark(type)?.takeIf { it.inFrameLikelihood > 0.5f }?.position?.let { PointF(it.x * s + ox, it.y * s + oy) }
        val ls = lm(PoseLandmark.LEFT_SHOULDER); val rs = lm(PoseLandmark.RIGHT_SHOULDER); val nose = lm(PoseLandmark.NOSE)
        if (ls == null || rs == null || nose == null) return
        val shoulderW = hypot(ls.x - rs.x, ls.y - rs.y).coerceAtLeast(20f)
        val le = lm(PoseLandmark.LEFT_EAR); val re = lm(PoseLandmark.RIGHT_EAR)
        val head = if (le != null && re != null) PointF((le.x + re.x + nose.x) / 3, (le.y + re.y + nose.y) / 3) else nose
        val headR = max(shoulderW * 0.33f, if (le != null && re != null) hypot(le.x - re.x, le.y - re.y) * 0.75f else 0f)
        val pts = listOfNotNull(ls, rs, lm(PoseLandmark.LEFT_HIP), lm(PoseLandmark.RIGHT_HIP), lm(PoseLandmark.LEFT_KNEE), lm(PoseLandmark.RIGHT_KNEE),
            lm(PoseLandmark.LEFT_ELBOW), lm(PoseLandmark.RIGHT_ELBOW))
        val body = RectF(pts.minOf { it.x }, head.y + headR * 0.8f, pts.maxOf { it.x }, max(pts.maxOf { it.y }, head.y + shoulderW * 1.6f))
        body.inset(-shoulderW * 0.12f, 0f)
        val idx = listOf(
            PoseLandmark.LEFT_SHOULDER to PoseLandmark.RIGHT_SHOULDER, PoseLandmark.LEFT_SHOULDER to PoseLandmark.LEFT_ELBOW, PoseLandmark.LEFT_ELBOW to PoseLandmark.LEFT_WRIST,
            PoseLandmark.RIGHT_SHOULDER to PoseLandmark.RIGHT_ELBOW, PoseLandmark.RIGHT_ELBOW to PoseLandmark.RIGHT_WRIST, PoseLandmark.LEFT_SHOULDER to PoseLandmark.LEFT_HIP,
            PoseLandmark.RIGHT_SHOULDER to PoseLandmark.RIGHT_HIP, PoseLandmark.LEFT_HIP to PoseLandmark.RIGHT_HIP, PoseLandmark.LEFT_HIP to PoseLandmark.LEFT_KNEE,
            PoseLandmark.LEFT_KNEE to PoseLandmark.LEFT_ANKLE, PoseLandmark.RIGHT_HIP to PoseLandmark.RIGHT_KNEE, PoseLandmark.RIGHT_KNEE to PoseLandmark.RIGHT_ANKLE)
        target = Target(head, headR, body, idx.mapNotNull { (a, b) -> val pa = lm(a); val pb = lm(b); if (pa != null && pb != null) pa to pb else null })
        targetSeen = System.currentTimeMillis()
    }

    private fun aimZone(): Int? {
        val t = target ?: return null
        if (!enemyConfirmed) return null
        val cx = hud.width / 2f; val cy = hud.height / 2f; val tol = hud.width * 0.025f
        if (hypot(cx - t.head.x, cy - t.head.y) <= t.headR + tol) return HEAD_DMG
        if (cx >= t.body.left - tol && cx <= t.body.right + tol && cy >= t.body.top && cy <= t.body.bottom + tol) return BODY_DMG
        return null
    }

    // ------------------------------------------------------------------ lobby actions (from HUD)
    fun startScan(id: Int) {
        if (scanning || hub.players[id] == null) return
        scanTargetId = id; scanSamples.clear(); scanProgress = 0f; scanning = true; signatures.remove(id)
    }
    fun chooseTeam(t: Int) { if (!playing && startAt == 0L) { hub.send("TEAM $t"); signatures.clear() } }
    fun pressReady() { if (allScanned && hub.me?.ready != true) hub.send("R") }
    fun renameTeam(t: Int) {
        val edit = EditText(this).apply { setText(hub.teamNames[t]); filters = arrayOf(InputFilter.LengthFilter(20)); setSingleLine() }
        AlertDialog.Builder(this).setTitle("نام تیم").setView(edit)
            .setPositiveButton("ذخیره") { _, _ -> edit.text.toString().trim().takeIf { it.isNotEmpty() }?.let { hub.send("TN $t ${it.replace('\t', ' ')}") } }
            .setNegativeButton("لغو", null).setOnDismissListener { immersive() }.show()
    }

    // ------------------------------------------------------------------ game loop (UI thread)
    private var lastBeat = 0L
    private fun tick() {
        if (isFinishing || isDestroyed) return
        val now = System.currentTimeMillis()
        if (now - targetSeen > 400) { target = null; enemyId = -1 }
        aimOnEnemy = aimZone() != null
        hub.me?.let { it.hp = hp; it.armed = myArmed; it.azimuth = azimuth }
        if (now - lastBeat > 250) { lastBeat = now; hub.send("P $hp ${if (myArmed) 1 else 0} ${azimuth.toInt()}") }
        if (hub.started && startAt == 0L && !playing) startAt = now + 3000
        if (!playing && startAt > 0 && now >= startAt) { playing = true; hp = MAX_HP; ammo = MAG; sfx.play(sfx.reload) }
        if (triggerDown && playing) fire(now, aimZone())
        damageDirs.removeAll { now - it.born > 1500 }; feed.removeAll { now - it.born > 5000 }
        hud.postDelayed(::tick, 16)
    }

    private fun fire(now: Long, zone: Int?) {
        if (now < deadUntil || now < reloadUntil || now - lastShot < FIRE_GAP_MS) return
        if (ammo == 0) { sfx.play(sfx.empty); lastShot = now; requestReload(); return }
        ammo--; lastShot = now
        sfx.play(sfx.shot, 1f, 0.95f + Math.random().toFloat() * 0.1f); vibe(25, 180)
        hub.send("S")
        val victim = targetPlayer()
        if (zone != null && victim != null && victim.hp > 0) {
            hub.send("H ${victim.id} $zone ${azimuth.toInt()}")
            hitTime = now; lastHead = zone == HEAD_DMG
            victim.hp = (victim.hp - zone).coerceAtLeast(0)
            sfx.play(if (lastHead) sfx.head else sfx.hit)
            val t = target
            popups += Popup(if (lastHead) "💥 $zone" else "-$zone", (t?.head?.x ?: hud.width / 2f) + 20, t?.head?.y ?: (hud.height / 2f), if (lastHead) Color.rgb(255, 210, 0) else Color.WHITE, now)
        }
        if (ammo == 0) hud.postDelayed({ requestReload() }, 250)
    }

    fun requestReload() {
        val now = System.currentTimeMillis()
        if (now < reloadUntil || ammo == MAG || now < deadUntil) return
        reloadUntil = now + RELOAD_MS; sfx.play(sfx.reload)
        hud.postDelayed({ ammo = MAG }, RELOAD_MS)
    }

    private fun vibe(ms: Long, amp: Int = VibrationEffect.DEFAULT_AMPLITUDE) {
        try { vibrator.vibrate(VibrationEffect.createOneShot(ms, amp)) } catch (_: Exception) { }
    }

    private fun recordKill(victim: Int, killer: Int) {
        val v = hub.players[victim]; val k = hub.players[killer]
        v?.deaths = (v?.deaths ?: 0) + 1; k?.let { it.kills++ }
        val col = TEAM_COLORS[(k?.team ?: 0).coerceIn(0, 1)]
        feed += Feed("${k?.name ?: "?"}  🔫  ${v?.name ?: "?"}", col, System.currentTimeMillis())
        if (feed.size > 5) feed.removeAt(0)
        if (killer == hub.myId) { killBanner = System.currentTimeMillis(); killBannerText = "☠ ${v?.name ?: ""} حذف شد!"; sfx.play(sfx.kill); vibe(80) }
    }

    private fun onNet(from: Int, p: List<String>) {
        runOnUiThread {
            if (isDestroyed) return@runOnUiThread
            val now = System.currentTimeMillis()
            val sender = hub.players[from]
            when (p.firstOrNull()) {
                "P" -> sender?.let { s ->
                    p.getOrNull(1)?.toIntOrNull()?.let { s.hp = it }
                    s.armed = p.getOrNull(2) != "0"; s.azimuth = p.getOrNull(3)?.toFloatOrNull() ?: s.azimuth; s.lastSeen = now
                }
                "S" -> if (sender != null && sender.team != myTeam) { enemyShotTime = now; sfx.play(sfx.farShot, 0.5f) }
                "H" -> {
                    val victim = p.getOrNull(1)?.toIntOrNull() ?: return@runOnUiThread
                    val dmg = p.getOrNull(2)?.toIntOrNull() ?: BODY_DMG
                    if (victim != hub.myId) { hub.players[victim]?.let { it.hp = (it.hp - dmg).coerceAtLeast(0) }; return@runOnUiThread }
                    if (!playing || now < deadUntil) return@runOnUiThread
                    hp = (hp - dmg).coerceAtLeast(0); hurtTime = now; hud.onHurt()
                    val shooterAz = p.getOrNull(3)?.toFloatOrNull() ?: sender?.azimuth ?: azimuth
                    damageDirs += DamageDir((shooterAz + 180f) % 360f, now)
                    sfx.play(sfx.hurt); vibe(if (dmg >= HEAD_DMG) 220 else 110)
                    if (hp == 0) {
                        deadUntil = now + RESPAWN_MS; hub.send("K ${hub.myId} $from"); recordKill(hub.myId, from); vibe(600)
                        hud.postDelayed({ hp = MAX_HP; ammo = MAG; reloadUntil = 0 }, RESPAWN_MS)
                    }
                }
                "K" -> { val v = p.getOrNull(1)?.toIntOrNull(); val k = p.getOrNull(2)?.toIntOrNull(); if (v != null && k != null) recordKill(v, k) }
            }
        }
    }

    fun statusLine(): String = when {
        !hub.connected -> if (hub.isHost) "منتظر پیوستن بازیکنان…" else "در حال اتصال به میزبان…"
        !playing -> "آماده‌سازی: تیم را انتخاب و دشمنان را اسکن کنید"
        target == null -> "دشمن را در کادر دوربین پیدا کنید"
        !enemyConfirmed -> "فرد دیده‌شده دشمن نیست"
        else -> "${targetPlayer()?.name ?: ""} · ~${distanceM.toInt()} متر"
    }

    fun centerMessage(now: Long): Pair<String, String>? = when {
        !playing && startAt > 0 -> "${(startAt - now) / 1000 + 1}" to "آماده شوید!"
        !playing -> null
        now < deadUntil -> "💀 حذف شدید" to "بازگشت در ${(deadUntil - now) / 1000 + 1} ثانیه"
        now - killBanner < 1800 -> killBannerText to "امتیاز تیم شما: ${teamScore(myTeam)}"
        else -> null
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::hub.isInitialized) hub.close()
        sfx.release(); detector.close(); camExec.shutdown()
    }
}
