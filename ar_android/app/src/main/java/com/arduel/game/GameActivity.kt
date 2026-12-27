package com.arduel.game

import android.Manifest
import android.annotation.SuppressLint
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.PointF
import android.graphics.RectF
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.WindowManager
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
class GameActivity : AppCompatActivity() {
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
    val popups = CopyOnWriteArrayList<Popup>()
    val peerName: String get() = net.peerName.ifEmpty { "حریف" }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or WindowManager.LayoutParams.FLAG_FULLSCREEN)
        sfx = Sfx(this)
        net = Net(this, intent.getBooleanExtra("host", true), intent.getStringExtra("ip"), intent.getStringExtra("name") ?: "Player", ::onNet)
        preview = PreviewView(this).apply { scaleType = PreviewView.ScaleType.FILL_CENTER; implementationMode = PreviewView.ImplementationMode.COMPATIBLE }
        hud = HudView(this, this)
        setContentView(FrameLayout(this).apply { setBackgroundColor(Color.BLACK); addView(preview); addView(hud) })
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) startCamera()
        else requestPermissions(arrayOf(Manifest.permission.CAMERA), 1)
        tick()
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
            val analysis = ImageAnalysis.Builder().setResolutionSelector(sel).setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
            analysis.setAnalyzer(camExec, ::analyze)
            provider.unbindAll()
            provider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, pv, analysis)
        }, mainExecutor)
    }

    @SuppressLint("UnsafeOptInUsageError")
    private fun analyze(img: ImageProxy) {
        val media = img.image ?: run { img.close(); return }
        val rot = img.imageInfo.rotationDegrees
        val iw = if (rot % 180 == 0) img.width else img.height
        val ih = if (rot % 180 == 0) img.height else img.width
        detector.process(InputImage.fromMediaImage(media, rot))
            .addOnSuccessListener { pose -> updateTarget(pose, iw, ih) }
            .addOnCompleteListener { img.close() }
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
        if (triggerDown) fire(now, zone)
        if (now - lastStatus > 300 && net.connected) { lastStatus = now; net.send("P $hp") }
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
                "P" -> p.getOrNull(1)?.toIntOrNull()?.let { remoteHp = it }
                "S" -> { enemyShotTime = now; sfx.play(sfx.farShot, 0.6f) }
                "H" -> if (now >= deadUntil) {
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
        target == null -> "حریف را در کادر دوربین پیدا کنید"
        aimOnEnemy -> "🎯 روی هدف!"
        else -> "متصل ✔"
    }

    fun centerMessage(now: Long): Pair<String, String>? = when {
        now < deadUntil -> "💀 حذف شدید" to "بازگشت در ${(deadUntil - now) / 1000 + 1} ثانیه"
        now - killBanner < 1800 -> "☠ ${peerName} حذف شد!" to "امتیاز شما: $kills"
        !net.connected -> (if (intent.getBooleanExtra("host", true)) "منتظر حریف…" else "در حال اتصال…") to "هر دو گوشی باید روی یک وای‌فای باشند"
        else -> null
    }

    override fun onDestroy() {
        super.onDestroy(); net.send("BYE"); net.close(); sfx.release(); detector.close(); camExec.shutdown()
    }
}
