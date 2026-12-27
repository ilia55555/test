package com.motioncontrol.app

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.WindowManager
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import androidx.activity.ComponentActivity
import kotlin.math.min

/** Records new gestures and shows live which ones are recognised. */
class RecordActivity : ComponentActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var preview: PreviewView
    private lateinit var root: LinearLayout
    private lateinit var form: LinearLayout
    private lateinit var tracker: Tracker
    private var recognizer = Recognizer(emptyList())
    private var side = Side.RIGHT
    private var motion = false
    private var name = ""
    private var samples: MutableList<Pair<Long, Track>>? = null
    private var busy = false
    private var firedTitle = ""
    private var firedUntil = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Store.load(this)
        TrackingService.stop(this) // only one user of the camera at a time
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        preview = PreviewView(this)
        form = column(12)
        root = LinearLayout(this)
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
        f[side]?.let { samples?.add(f.time to it) }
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
        for (i in 3 downTo 1) handler.postDelayed({ preview.message = "$i" }, (3 - i) * 1000L)
        handler.postDelayed({
            preview.message = if (motion) "حرکت را انجام دهید" else "ثابت نگه دارید"
            samples = mutableListOf()
        }, 3000)
        handler.postDelayed(::finishRecording, 3000L + if (motion) 2000 else 1200)
    }

    private fun finishRecording() {
        val recorded = samples.orEmpty()
        samples = null
        val title = name.ifBlank { "حرکت ${Store.gestures.size + 1}" }
        val g = if (motion) Motion.record(title, side, recorded, Store.newId())
        else Pose.record(title, side, recorded.map { it.second }, Store.newId())
        if (g != null) {
            Store.gestures += g
            Store.save(this)
            recognizer = Recognizer(Store.gestures.toList())
            name = ""
            buildForm()
        }
        preview.message = when {
            g != null -> "ثبت شد: $title"
            recorded.size < 5 -> "${side.title} دیده نشد؛ دوباره امتحان کنید"
            motion -> "حرکت کوچک بود یا کامل دیده نشد؛ دوباره امتحان کنید"
            else -> "کامل دیده نشد؛ دوباره امتحان کنید"
        }
        handler.postDelayed({ busy = false }, 1500)
    }

    private fun buildForm(): Unit = with(form) {
        removeAllViews()
        val input = EditText(context).apply {
            hint = "نام حرکت (مثلاً: شلیک)"
            setText(name)
            setSingleLine()
        }
        fun rebuild(change: () -> Unit) {
            if (busy) return
            name = input.text.toString()
            change()
            buildForm()
        }
        full(input)
        choices("با کدام عضو", Side.entries, side, { it.title }) { rebuild { side = it } }
        choices("نوع", listOf(false, true), motion, { if (it) "حرکت (مثل تکان دادن)" else "حالت ثابت (مثل مشت)" }) {
            rebuild { motion = it }
        }
        full(button("● ضبط (بعد از ۳ ثانیه)", ACCENT) { name = input.text.toString(); record() }, 8)
        full(text("حرکت‌های من", 17f), 12)
        if (Store.gestures.isEmpty()) full(text("هنوز چیزی ثبت نشده است.", 14f))
        for (g in Store.gestures.toList()) {
            val card = column(8).apply { background = rounded(CARD) }
            val head = row()
            head.weighted(text("${g.name} - ${g.side.title} - ${if (g.isMotion) "حرکت" else "حالت ثابت"}"))
            head.addView(button("حذف", DANGER) {
                rebuild {
                    Store.deleteGesture(g)
                    Store.save(context)
                    recognizer = Recognizer(Store.gestures.toList())
                }
            })
            card.full(head)
            card.slider("آسان‌گیری در تشخیص", 0.1f, 0.6f, g.tolerance) { g.tolerance = it }
            full(card, 8)
        }
    }

    /** Camera picture with the tracked points on it. */
    private class PreviewView(context: Context) : View(context) {
        var message = "در حال روشن شدن دوربین…"
            set(v) { field = v; invalidate() }
        private var frame: Frame? = null
        private var bitmap: Bitmap? = null
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        private val density = resources.displayMetrics.density

        fun show(f: Frame, b: Bitmap) {
            frame = f
            bitmap = b
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            bitmap?.let { b ->
                val s = min(width.toFloat() / b.width, height.toFloat() / b.height)
                val left = (width - b.width * s) / 2
                val top = (height - b.height * s) / 2
                canvas.drawBitmap(b, null, RectF(left, top, left + b.width * s, top + b.height * s), paint)
                val unit = b.height * s // landmarks are in units of image height
                fun points(t: Track?, color: Int) {
                    paint.color = color
                    if (t != null) for (i in 0 until t.pts.size / 3)
                        canvas.drawCircle(left + t.pts[i * 3] * unit, top + t.pts[i * 3 + 1] * unit, 3 * density, paint)
                }
                points(frame?.body, Color.LTGRAY)
                points(frame?.left, Color.YELLOW)
                points(frame?.right, ACCENT)
            }
            paint.color = Color.WHITE
            paint.textAlign = Paint.Align.CENTER
            paint.textSize = 20 * density
            paint.setShadowLayer(4 * density, 0f, 0f, Color.BLACK)
            message.split("\n").forEachIndexed { i, s -> canvas.drawText(s, width / 2f, (36 + i * 28) * density, paint) }
            paint.clearShadowLayer()
        }
    }
}
