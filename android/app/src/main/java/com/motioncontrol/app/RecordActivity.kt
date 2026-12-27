package com.motioncontrol.app

import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.ScrollView
import androidx.activity.ComponentActivity

/** Records new gestures and shows live which ones are recognised. */
class RecordActivity : ComponentActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var preview: CameraView
    private lateinit var root: LinearLayout
    private lateinit var form: LinearLayout
    private lateinit var tracker: Tracker
    private var recognizer = Recognizer(emptyList())
    private var side = Side.RIGHT
    private var motion = false
    private var name = ""
    private var samples: MutableList<Pair<Long, Track>>? = null
    private var busy = false
    private var snapshot: Bitmap? = null
    private var firedTitle = ""
    private var firedUntil = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Store.load(this)
        TrackingService.stop(this) // only one user of the camera at a time
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        preview = CameraView(this, 20f).apply { message = "در حال روشن شدن دوربین…" }
        form = column(16)
        root = LinearLayout(this).apply { setBackgroundColor(BACKGROUND) }
        root.addView(preview)
        root.addView(ScrollView(this).apply { addView(form) })
        setContentView(root)
        arrange(resources.configuration)
        recognizer = Recognizer(Store.gestures.toList())
        buildForm()
        tracker = Tracker(this, true, ::onFrame) { preview.message = it }
        tracker.start(this)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        arrange(newConfig)
    }

    private fun arrange(c: Configuration) {
        val wide = c.orientation == Configuration.ORIENTATION_LANDSCAPE
        root.orientation = if (wide) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL
        for (i in 0 until root.childCount) root.getChildAt(i).layoutParams =
            if (wide) LinearLayout.LayoutParams(0, MATCH_PARENT, 1f) else LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f)
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        tracker.stop()
        Store.save(this)
        super.onDestroy()
    }

    private fun onFrame(f: Frame, bitmap: Bitmap) {
        f[side]?.let { t ->
            samples?.let {
                it.add(f.time to t)
                if (it.size == 8) snapshot = bitmap
            }
        }
        recognizer.update(f)
        recognizer.fired.firstOrNull()?.let {
            firedTitle = Store.gestureTitle(it)
            firedUntil = f.time + 1500
        }
        if (!busy) preview.message = (recognizer.held.map { Store.gestureTitle(it) } +
            if (f.time < firedUntil) listOf("★ $firedTitle") else emptyList()).joinToString("\n")
        preview.show(f, bitmap)
    }

    private fun record() {
        if (busy) return
        busy = true
        for (i in 3 downTo 1) handler.postDelayed({ preview.message = i.fa() }, (3 - i) * 1000L)
        handler.postDelayed({
            preview.message = if (motion) "حرکت را انجام دهید" else "ثابت نگه دارید"
            samples = mutableListOf()
        }, 3000)
        handler.postDelayed(::finishRecording, 3000L + if (motion) 2000 else 1200)
    }

    private fun finishRecording() {
        val recorded = samples.orEmpty()
        samples = null
        val photo = snapshot
        snapshot = null
        val title = name.ifBlank { "حرکت ${(Store.gestures.size + 1).fa()}" }
        val g = if (motion) Motion.record(title, side, recorded, Store.newId())
        else Pose.record(title, side, recorded.map { it.second }, Store.newId())
        if (g != null) {
            photo?.let { savePhoto(g.id, it) }
            Store.gestures += g
            Store.save(this)
            recognizer = Recognizer(Store.gestures.toList())
            name = ""
            buildForm()
            offerAction(g)
        }
        preview.message = when {
            g != null -> "ثبت شد: $title"
            recorded.size < 5 -> "${side.title} کامل در کادر نبود؛ دوباره امتحان کنید"
            motion -> "حرکت کوچک بود یا کامل دیده نشد؛ دوباره امتحان کنید"
            else -> "کامل دیده نشد؛ دوباره امتحان کنید"
        }
        handler.postDelayed({ busy = false }, 1500)
    }

    private fun buildForm(): Unit = with(form) {
        removeAllViews()
        val field = input(name, "نام حرکت، مثلاً: کلیک")
        fun rebuild(change: () -> Unit) {
            if (busy) return
            name = field.text.toString()
            change()
            buildForm()
        }
        full(field)
        choices("با کدام عضو", Side.entries, side, { it.title }) { rebuild { side = it } }
        choices("چه نوعی", listOf(false, true), motion, { if (it) "حرکت (مثل تکان دادن)" else "حالت ثابت (مثل مشت)" }) {
            rebuild { motion = it }
        }
        full(button("ضبط (بعد از ۳ ثانیه)", ACCENT) { name = field.text.toString(); record() }, 12)
        full(button("بستن") { finish() }, 8)
    }

    private fun savePhoto(id: String, b: Bitmap) {
        try {
            val file = Store.photo(this, id)
            file.parentFile?.mkdirs()
            val w = 360
            val small = Bitmap.createScaledBitmap(b, w, w * b.height / b.width, true)
            file.outputStream().use { small.compress(Bitmap.CompressFormat.JPEG, 85, it) }
        } catch (e: Exception) {
            android.util.Log.w("RecordActivity", "photo", e) // the gesture itself is saved anyway
        }
    }

    /** A recording does nothing by itself, so offer to give it a job straight away. */
    private fun offerAction(g: Gesture) {
        val profile = Store.active
        sheet("«${g.name}» چه کاری انجام دهد؟") { close ->
            preview(g, 180)
            item("فعلاً هیچ", "بعداً از صفحهٔ خانه تعیین می‌کنم", MUTED) { close() }
            for (a in Action.entries) item(a.title, a.hint) {
                close()
                profile.bindings += Binding(Store.newId(), g.id, a)
                if (a.needsCursor) profile.cursor.enabled = true
                Store.save(this@RecordActivity)
                preview.message = "${g.name}: ${a.title}"
            }
        }
    }
}
