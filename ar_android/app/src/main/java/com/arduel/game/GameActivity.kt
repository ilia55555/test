package com.arduel.game

import android.Manifest
import android.annotation.SuppressLint
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.util.Size
import android.view.WindowManager
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.camera.core.resolutionselector.ResolutionStrategy
import android.graphics.PointF
import android.graphics.RectF
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.widget.FrameLayout
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.pose.Pose
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max

/**
 * Laser-tag style AR: the camera image is analysed with ML Kit pose detection, so the
 * opponent is the person seen in the camera. Works on any phone (no ARCore needed).
 */
class GameActivity : AppCompatActivity(), SensorEventListener {
    companion object {
        const val MAG = 12
        const val RELOAD_MS = 1600L
        const val MAX_HP = 100
        const val HEAD_DMG = 45
        const val BODY_DMG = 18
        const val RESPAWN_MS = 4000L
        const val FIRE_GAP_MS = 150L
    }

    private lateinit var net: Net
    private lateinit var sfx: Sfx
    private lateinit var hud: HudView
    private lateinit var preview: PreviewView
    private val vibrator by lazy { getSystemService(VIBRATOR_SERVICE) as Vibrator }
    private val camExec = Executors.newSingleThreadExecutor()
    private val detector = PoseDetection.getClient(PoseDetectorOptions.Builder().setDetectorMode(PoseDetectorOptions.STREAM_MODE).build())

    // shared with HudView
    @Volatile var triggerDown = false
    @Volatile var target: Target? = null
    @Volatile var aimOnEnemy = false
    @Volatile var hp = MAX_HP
    @Volatile var remoteHp = MAX_HP
    @Volatile var ammo = MAG
    @Volatile var reloadUntil = 0L
    @Volatile var deadUntil = 0L
    @Volatile var kills = 0
    @Volatile var deaths = 0
    @Volatile var lastShot = 0L
    @Volatile var hitTime = 0L
    @Volatile var lastHead = false
    @Volatile var hurtTime = 0L
    @Volatile var enemyShotTime = 0L
    @Volatile var killBanner = 0L
    private var targetSeen = 0L

    // pre-game scan / match state
    @Volatile var playing = false
    @Volatile var scanning = false
    @Volatile var scanProgress = 0f
    @Volatile var iAmReady = false
    @Volatile private var peerReady = false
    @Volatile private var startAt = 0L
    @Volatile private var signature: FloatArray? = null
    private val scanSamples = ArrayList<FloatArray>()
    @Volatile private var similarity = 0f
    @Volatile private var lastSample: FloatArray? = null
    @Volatile private var wristsUp = true
    @Volatile var distanceM = 0f
    @Volatile private var myArmed = false
    @Volatile private var remoteArmed = false
    @Volatile private var remoteBeat = 0L
    val hasSignature get() = signature != null
    val peerConnected get() = net.connected
    /** Person on screen is the scanned opponent, holding their (connected, raised) phone. */
    val enemyConfirmed get() = target != null && signature != null && similarity > 0.72f && wristsUp &&
        net.connected && remoteArmed && System.currentTimeMillis() - remoteBeat < 1500
    private val sensors by lazy { getSystemService(SENSOR_SERVICE) as SensorManager }
    val popups = CopyOnWriteArrayList<Popup>()
    val peerName: String get() = net.peerName.ifEmpty { "حریف" }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (android.os.Build.VERSION.SDK_INT >= 28)
            window.attributes = window.attributes.apply { layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES }
        WindowCompat.setDecorFitsSystemWindows(window, false)
        sfx = Sfx(this)
        net = Net(this, intent.getBooleanExtra("host", true), intent.getStringExtra("ip"), intent.getStringExtra("name") ?: "Player", ::onNet)
        preview = PreviewView(this).apply { scaleType = PreviewView.ScaleType.FILL_CENTER; implementationMode = PreviewView.ImplementationMode.COMPATIBLE }
        hud = HudView(this, this)
        setContentView(FrameLayout(this).apply { setBackgroundColor(Color.BLACK); addView(preview); addView(hud) })
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) startCamera()
        else requestPermissions(arrayOf(Manifest.permission.CAMERA), 1)
        tick()
        immersive()
    }

    private fun immersive() {
        WindowInsetsControllerCompat(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.systemBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) { super.onWindowFocusChanged(hasFocus); if (hasFocus) immersive() }

    override fun onResume() {
        super.onResume(); immersive()
        sensors.getDefaultSensor(Sensor.TYPE_GRAVITY)?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_UI) }
            ?: sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_UI) }
    }

    override fun onPause() { super.onPause(); sensors.unregisterListener(this) }

    /** Phone is "raised" (aiming) when held roughly upright, camera facing forward. */
    override fun onSensorChanged(e: SensorEvent) {
        val (x, y, z) = Triple(e.values[0], e.values[1], e.values[2])
        val g = kotlin.math.sqrt(x * x + y * y + z * z).coerceAtLeast(0.1f)
        myArmed = y / g > 0.55f && abs(z / g) < 0.8f
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    fun startScan() {
        if (scanning) return
        scanSamples.clear(); scanProgress = 0f; scanning = true; signature = null; iAmReady = false
    }

    fun pressReady() {
        if (signature == null || iAmReady || !net.connected) return
        iAmReady = true; net.send("R"); checkStart()
    }

    private fun checkStart() {
        if (iAmReady && peerReady && startAt == 0L) startAt = System.currentTimeMillis() + 3000
    }

    fun scanHint(): String = when {
        !net.connected -> "اول حریف باید به بازی وصل شود"
        scanning && target == null -> "حریف را کامل در کادر بگیرید"
        scanning -> "در حال اسکن… ثابت نگه دارید"
        signature == null -> "حریف را در کادر بگیرید و «اسکن» را بزنید"
        startAt > 0 -> "بازی شروع می‌شود…"
        else -> "اسکن شد ✔  شباهت فعلی: ${(similarity * 100).toInt()}٪"
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) startCamera()
        else { Toast.makeText(this, "مجوز دوربین لازم است", Toast.LENGTH_LONG).show(); finish() }
    }

    private fun startCamera() {
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            val provider = future.get()
            val sel = ResolutionSelector.Builder().setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY).build()
            val pv = Preview.Builder().setResolutionSelector(sel).build().also { it.surfaceProvider = preview.surfaceProvider }
            val asel = ResolutionSelector.Builder().setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
                .setResolutionStrategy(ResolutionStrategy(Size(640, 480), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER)).build()
            val analysis = ImageAnalysis.Builder().setResolutionSelector(asel).setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888).setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
            analysis.setAnalyzer(camExec, ::analyze)
            provider.unbindAll()
            provider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, pv, analysis)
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
            val pose = com.google.android.gms.tasks.Tasks.await(detector.process(InputImage.fromBitmap(bmp, 0)))
            runOnUiThread { updateTarget(pose, bmp.width, bmp.height) }
            appearance(pose, bmp)
        } catch (_: Exception) { }
    }

    /** HSV colour histogram of torso + legs: identifies the scanned opponent by their clothes. */
    private fun appearance(pose: Pose, bmp: Bitmap) {
        fun p(t: Int) = pose.getPoseLandmark(t)?.takeIf { it.inFrameLikelihood > 0.5f }?.position
        val ls = p(PoseLandmark.LEFT_SHOULDER); val rs = p(PoseLandmark.RIGHT_SHOULDER)
        val lh = p(PoseLandmark.LEFT_HIP); val rh = p(PoseLandmark.RIGHT_HIP)
        if (ls == null || rs == null) { lastSample = null; return }
        val sw = abs(ls.x - rs.x).coerceAtLeast(8f)
        val top = (ls.y + rs.y) / 2 + sw * 0.1f
        val hipY = if (lh != null && rh != null) (lh.y + rh.y) / 2 else top + sw * 1.3f
        val left = minOf(ls.x, rs.x) + sw * 0.15f; val right = maxOf(ls.x, rs.x) - sw * 0.15f
        val legs = hipY + (hipY - top) * 0.8f
        val hist = FloatArray(2 * 36)
        val hsv = FloatArray(3)
        fun region(y0: Float, y1: Float, off: Int) {
            val x0 = left.toInt().coerceIn(0, bmp.width - 1); val x1 = right.toInt().coerceIn(0, bmp.width - 1)
            val a = y0.toInt().coerceIn(0, bmp.height - 1); val b = y1.toInt().coerceIn(0, bmp.height - 1)
            if (x1 - x0 < 4 || b - a < 4) return
            val stepX = max(1, (x1 - x0) / 24); val stepY = max(1, (b - a) / 24)
            var y = a
            while (y < b) { var x = x0; while (x < x1) {
                android.graphics.Color.colorToHSV(bmp.getPixel(x, y), hsv)
                val bin = if (hsv[1] < 0.2f || hsv[2] < 0.15f) 24 + (hsv[2] * 11.99f).toInt() else (hsv[0] / 30f).toInt().coerceIn(0, 11) * 2 + if (hsv[2] > 0.55f) 1 else 0
                hist[off + bin]++
                x += stepX }; y += stepY }
        }
        region(top, hipY, 0); region(hipY, legs, 36)
        for (o in intArrayOf(0, 36)) { val sum = (o until o + 36).sumOf { hist[it].toDouble() }.toFloat(); if (sum > 0) for (i in o until o + 36) hist[i] /= sum }
        lastSample = hist
        if (scanning) {
            scanSamples += hist; scanProgress = scanSamples.size / 25f
            if (scanSamples.size >= 25) {
                signature = FloatArray(hist.size) { i -> scanSamples.sumOf { it[i].toDouble() }.toFloat() / scanSamples.size }
                scanning = false
                runOnUiThread { sfx.play(sfx.kill, 0.6f); vibe(60) }
            }
        }
        signature?.let { sig ->
            // Bhattacharyya coefficient, torso weighted more
            fun bc(o: Int) = (o until o + 36).sumOf { kotlin.math.sqrt((sig[it] * hist[it]).toDouble()) }.toFloat()
            val legsValid = (36 until 72).any { hist[it] > 0 }
            val sim = if (legsValid) bc(0) * 0.65f + bc(36) * 0.35f else bc(0)
            similarity = similarity * 0.6f + sim * 0.4f
        }
        // phone held in hands: at least one wrist raised between hips and head
        val lw = p(PoseLandmark.LEFT_WRIST); val rw = p(PoseLandmark.RIGHT_WRIST)
        wristsUp = (lw == null && rw == null) || listOfNotNull(lw, rw).any { it.y < hipY + sw * 0.2f }
        distanceM = (0.40f * bmp.width * 0.85f / sw).coerceIn(0.5f, 40f)
    }

    /** Maps ML Kit landmarks (upright image px) to HUD px for a FILL_CENTER preview. */
    private fun updateTarget(pose: Pose, iw: Int, ih: Int) {
        val vw = hud.width.toFloat(); val vh = hud.height.toFloat()
        if (vw == 0f) return
        val s = max(vw / iw, vh / ih); val ox = (vw - iw * s) / 2; val oy = (vh - ih * s) / 2
        fun lm(type: Int): PointF? = pose.getPoseLandmark(type)?.takeIf { it.inFrameLikelihood > 0.5f }?.position?.let { PointF(it.x * s + ox, it.y * s + oy) }
        val ls = lm(PoseLandmark.LEFT_SHOULDER); val rs = lm(PoseLandmark.RIGHT_SHOULDER)
        val nose = lm(PoseLandmark.NOSE)
        if (ls == null || rs == null || nose == null) {
            if (System.currentTimeMillis() - targetSeen > 300) target = null
            return
        }
        val shoulderW = hypot(ls.x - rs.x, ls.y - rs.y).coerceAtLeast(20f)
        val le = lm(PoseLandmark.LEFT_EAR); val re = lm(PoseLandmark.RIGHT_EAR)
        val head = if (le != null && re != null) PointF((le.x + re.x + nose.x) / 3, (le.y + re.y + nose.y) / 3) else nose
        val headR = max(shoulderW * 0.33f, if (le != null && re != null) hypot(le.x - re.x, le.y - re.y) * 0.75f else 0f)
        val pts = listOfNotNull(ls, rs, lm(PoseLandmark.LEFT_HIP), lm(PoseLandmark.RIGHT_HIP), lm(PoseLandmark.LEFT_KNEE), lm(PoseLandmark.RIGHT_KNEE),
            lm(PoseLandmark.LEFT_ELBOW), lm(PoseLandmark.RIGHT_ELBOW))
        val body = RectF(pts.minOf { it.x }, head.y + headR * 0.8f, pts.maxOf { it.x }, max(pts.maxOf { it.y }, head.y + shoulderW * 1.6f))
        body.inset(-shoulderW * 0.12f, 0f)
        val bonesIdx = listOf(
            PoseLandmark.LEFT_SHOULDER to PoseLandmark.RIGHT_SHOULDER, PoseLandmark.LEFT_SHOULDER to PoseLandmark.LEFT_ELBOW, PoseLandmark.LEFT_ELBOW to PoseLandmark.LEFT_WRIST,
            PoseLandmark.RIGHT_SHOULDER to PoseLandmark.RIGHT_ELBOW, PoseLandmark.RIGHT_ELBOW to PoseLandmark.RIGHT_WRIST, PoseLandmark.LEFT_SHOULDER to PoseLandmark.LEFT_HIP,
            PoseLandmark.RIGHT_SHOULDER to PoseLandmark.RIGHT_HIP, PoseLandmark.LEFT_HIP to PoseLandmark.RIGHT_HIP, PoseLandmark.LEFT_HIP to PoseLandmark.LEFT_KNEE,
            PoseLandmark.LEFT_KNEE to PoseLandmark.LEFT_ANKLE, PoseLandmark.RIGHT_HIP to PoseLandmark.RIGHT_KNEE, PoseLandmark.RIGHT_KNEE to PoseLandmark.RIGHT_ANKLE)
        val bones = bonesIdx.mapNotNull { (a, b) -> val pa = lm(a); val pb = lm(b); if (pa != null && pb != null) pa to pb else null }
        target = Target(head, headR, body, bones)
        targetSeen = System.currentTimeMillis()
    }

    /** Which zone (if any) the screen-centre crosshair is on. */
    private fun aimZone(): Int? {
        val t = target ?: return null
        if (!enemyConfirmed) return null
        val cx = hud.width / 2f; val cy = hud.height / 2f
        val tol = hud.width * 0.025f
        if (hypot(cx - t.head.x, cy - t.head.y) <= t.headR + tol) return HEAD_DMG
        if (cx >= t.body.left - tol && cx <= t.body.right + tol && cy >= t.body.top && cy <= t.body.bottom + tol) return BODY_DMG
        return null
    }

    // ------------------------------------------------------------------ game loop (UI thread, 60 Hz)
    private var lastStatus = 0L
    private fun tick() {
        if (isFinishing) return
        val now = System.currentTimeMillis()
        if (now - targetSeen > 400) target = null
        val zone = aimZone(); aimOnEnemy = zone != null
        if (triggerDown && playing) fire(now, zone)
        if (now - lastStatus > 250 && net.connected) { lastStatus = now; net.send("P $hp ${if (myArmed) 1 else 0}") }
        if (!playing && startAt > 0 && now >= startAt) { playing = true; hp = MAX_HP; remoteHp = MAX_HP; ammo = MAG; sfx.play(sfx.reload) }
        hud.postDelayed(::tick, 16)
    }

    private fun fire(now: Long, zone: Int?) {
        if (now < deadUntil || now < reloadUntil || now - lastShot < FIRE_GAP_MS) return
        if (ammo == 0) { sfx.play(sfx.empty); lastShot = now; requestReload(); return }
        ammo--; lastShot = now
        sfx.play(sfx.shot, 1f, 0.95f + Math.random().toFloat() * 0.1f); vibe(25, 180)
        net.send("S")
        if (zone != null && remoteHp > 0 && net.connected) {
            net.send("H $zone"); hitTime = now; lastHead = zone == HEAD_DMG
            remoteHp = (remoteHp - zone).coerceAtLeast(0)
            sfx.play(if (lastHead) sfx.head else sfx.hit)
            val t = target
            popups += Popup(if (lastHead) "💥 $zone" else "-$zone", (t?.head?.x ?: hud.width / 2f) + 20, (t?.head?.y ?: hud.height / 2f), if (lastHead) Color.rgb(255, 210, 0) else Color.WHITE, now)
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

    private fun onNet(msg: String) {
        val p = msg.split(' ')
        runOnUiThread {
            val now = System.currentTimeMillis()
            when (p[0]) {
                "P" -> { p.getOrNull(1)?.toIntOrNull()?.let { remoteHp = it }; remoteArmed = p.getOrNull(2) != "0"; remoteBeat = now }
                "R" -> { peerReady = true; checkStart() }
                "S" -> { enemyShotTime = now; sfx.play(sfx.farShot, 0.6f) }
                "H" -> if (playing && now >= deadUntil) {
                    val dmg = p.getOrNull(1)?.toIntOrNull() ?: BODY_DMG
                    hp = (hp - dmg).coerceAtLeast(0); hurtTime = now; hud.onHurt()
                    sfx.play(sfx.hurt); vibe(if (dmg >= HEAD_DMG) 220 else 110)
                    if (hp == 0) {
                        deaths++; deadUntil = now + RESPAWN_MS; net.send("K"); net.send("P 0"); vibe(600)
                        hud.postDelayed({ hp = MAX_HP; ammo = MAG; reloadUntil = 0; net.send("P $MAX_HP") }, RESPAWN_MS)
                    }
                }
                "K" -> { kills++; killBanner = now; sfx.play(sfx.kill); vibe(80) }
                "BYE" -> net.connected = false
            }
        }
    }

    fun statusLine(now: Long): String = when {
        !net.connected -> "در انتظار اتصال حریف…"
        !playing -> "مرحلهٔ آماده‌سازی: حریف را اسکن کنید"
        target == null -> "حریف را در کادر دوربین پیدا کنید"
        !enemyConfirmed -> "فرد دیده‌شده دشمن تأیید نشد"
        aimOnEnemy -> "🎯 روی هدف! (~${distanceM.toInt()} متر)"
        else -> "دشمن شناسایی شد ✔ (~${distanceM.toInt()} متر)"
    }

    fun centerMessage(now: Long): Pair<String, String>? = when {
        !playing && startAt > 0 -> "${(startAt - now) / 1000 + 1}" to "آماده شوید!"
        now < deadUntil -> "💀 حذف شدید" to "بازگشت در ${(deadUntil - now) / 1000 + 1} ثانیه"
        now - killBanner < 1800 -> "☠ ${peerName} حذف شد!" to "امتیاز شما: $kills"
        !playing -> null
        !net.connected -> (if (intent.getBooleanExtra("host", true)) "منتظر حریف…" else "در حال اتصال…") to "هر دو گوشی باید روی یک وای‌فای باشند"
        else -> null
    }

    override fun onDestroy() {
        super.onDestroy(); net.send("BYE"); net.close(); sfx.release(); detector.close(); camExec.shutdown()
    }
}
