package com.motioncontrol.app

import android.annotation.SuppressLint
import android.app.Dialog
import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.widget.ImageView
import android.widget.LinearLayout
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

private val HAND_LINES = intArrayOf(
    0, 1, 1, 2, 2, 3, 3, 4, 0, 5, 5, 6, 6, 7, 7, 8, 5, 9, 9, 10, 10, 11, 11, 12,
    9, 13, 13, 14, 14, 15, 15, 16, 13, 17, 17, 18, 18, 19, 19, 20, 0, 17,
)

/** Pairs of indices into [Track.BODY_POINTS]. */
private val BODY_LINES = intArrayOf(1, 2, 1, 3, 3, 5, 2, 4, 4, 6, 1, 7, 2, 8, 7, 8, 7, 9, 9, 11, 8, 10, 10, 12)

/**
 * Draws a gesture's stored landmarks, so the user can see what it is. A motion plays in a loop
 * over the path its palm takes. With [onEdit] the points of a still pose can be dragged.
 */
@SuppressLint("ViewConstructor")
class GestureView(
    context: Context,
    private val g: Gesture,
    private val animate: Boolean = true,
    private val onEdit: (() -> Unit)? = null,
) : View(context) {
    private val frames = if (g.isMotion) Motion.STEPS else 1
    private val row = g.data.size / frames
    private val skip = if (g.isMotion) 2 else 0
    private val density = resources.displayMetrics.density
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeWidth = (if (onEdit != null) 3f else if (animate) 2.5f else 1.5f) * density
    }
    private val dot = Paint(Paint.ANTI_ALIAS_FLAG)
    private var minX = 0f
    private var minY = 0f
    private var spanX = 1f
    private var spanY = 1f
    private var scale = 1f
    private var ox = 0f
    private var oy = 0f
    private var grabbed = -1

    init {
        measureBounds()
        contentDescription = Store.gestureTitle(g.id)
    }

    /** Both hands are stored relative to their own wrists, so they are drawn side by side. */
    private fun shift(i: Int) = if (g.side != Side.BOTH) 0f else if (i < 21) -1.6f else 1.6f
    private fun x(f: Int, i: Int) = g.data[f * row + skip + i * 3] + shift(i) + if (g.isMotion) g.data[f * row] else 0f
    private fun y(f: Int, i: Int) = g.data[f * row + skip + i * 3 + 1] + if (g.isMotion) g.data[f * row + 1] else 0f

    private fun measureBounds() {
        var x0 = Float.MAX_VALUE
        var y0 = Float.MAX_VALUE
        var x1 = -Float.MAX_VALUE
        var y1 = -Float.MAX_VALUE
        for (f in 0 until frames) for (i in g.visible.indices) {
            if (!g.visible[i]) continue
            x0 = min(x0, x(f, i)); x1 = max(x1, x(f, i))
            y0 = min(y0, y(f, i)); y1 = max(y1, y(f, i))
        }
        if (x0 > x1) { x0 = -1f; x1 = 1f; y0 = -1f; y1 = 1f }
        val pad = if (onEdit != null) 0.5f else 0.15f // room to drag points outwards
        minX = x0 - pad; minY = y0 - pad
        spanX = max(x1 - x0 + 2 * pad, 0.5f)
        spanY = max(y1 - y0 + 2 * pad, 0.5f)
        layoutTransform()
    }

    private fun layoutTransform() {
        if (width == 0) return
        val m = (if (animate) 12 else 4) * density
        scale = min((width - 2 * m) / spanX, (height - 2 * m) / spanY)
        ox = (width - spanX * scale) / 2 - minX * scale
        oy = (height - spanY * scale) / 2 - minY * scale
    }

    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) = layoutTransform()

    override fun onDraw(canvas: Canvas) {
        // Which moment of a motion to show: play it, rest a moment on the end, start again.
        var t = (frames - 1) / 2f
        if (g.isMotion && animate) {
            val duration = max(g.durationMs, 700L)
            val phase = SystemClock.uptimeMillis() % (duration + 700)
            t = min(1f, phase.toFloat() / duration) * (Motion.STEPS - 1)
        }
        val f0 = t.toInt()
        val f1 = min(f0 + 1, frames - 1)
        val k = t - f0
        fun sx(i: Int) = ox + (x(f0, i) + (x(f1, i) - x(f0, i)) * k) * scale
        fun sy(i: Int) = oy + (y(f0, i) + (y(f1, i) - y(f0, i)) * k) * scale

        if (g.isMotion) {
            dot.color = Color.WHITE
            dot.alpha = 90
            for (f in 0 until frames) canvas.drawCircle(ox + g.data[f * row] * scale, oy + g.data[f * row + 1] * scale, 2 * density, dot)
            dot.alpha = 255
        }
        fun part(base: Int, lines: IntArray, color: Int) {
            line.color = color
            for (j in lines.indices step 2) {
                val a = base + lines[j]
                val b = base + lines[j + 1]
                if (g.visible[a] && g.visible[b]) canvas.drawLine(sx(a), sy(a), sx(b), sy(b), line)
            }
        }
        val left = Color.YELLOW
        when (g.side) {
            Side.LEFT -> part(0, HAND_LINES, left)
            Side.RIGHT -> part(0, HAND_LINES, ACCENT)
            Side.BOTH -> { part(0, HAND_LINES, left); part(21, HAND_LINES, ACCENT) }
            Side.BODY -> part(0, BODY_LINES, Color.LTGRAY)
        }
        dot.color = Color.WHITE
        val r = (if (onEdit != null) 7f else if (animate) 3f else 1.6f) * density
        for (i in g.visible.indices) {
            if (!g.visible[i]) continue
            dot.color = if (i == grabbed) ACCENT else Color.WHITE
            canvas.drawCircle(sx(i), sy(i), if (g.side == Side.BODY && i == 0) r * 2.5f else r, dot)
        }
        if (g.isMotion && animate) postInvalidateOnAnimation()
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(e: MotionEvent): Boolean {
        if (onEdit == null || g.isMotion) return false
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                grabbed = g.visible.indices.filter { g.visible[it] }
                    .minByOrNull { hypot(ox + x(0, it) * scale - e.x, oy + y(0, it) * scale - e.y) }
                    ?.takeIf { hypot(ox + x(0, it) * scale - e.x, oy + y(0, it) * scale - e.y) < 32 * density } ?: -1
                if (grabbed < 0) return false
                parent?.requestDisallowInterceptTouchEvent(true)
                invalidate()
            }
            MotionEvent.ACTION_MOVE -> if (grabbed >= 0) {
                g.data[grabbed * 3] = (e.x - ox) / scale - shift(grabbed)
                g.data[grabbed * 3 + 1] = (e.y - oy) / scale
                invalidate()
                onEdit.invoke()
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                grabbed = -1
                measureBounds()
                invalidate()
            }
        }
        return true
    }
}

/** Small still picture of a recorded gesture, for lists; null for built-in shapes. */
fun Context.thumb(g: Gesture?): View? = g?.let { GestureView(this, it, animate = false).apply { background = rounded(CHIP, 12) } }

fun Context.thumb(id: String?): View? = thumb(Store.gestures.find { it.id == id })

/** Large moving picture of [g], with the photo from its recording beside it when there is one. */
fun LinearLayout.preview(g: Gesture, heightDp: Int = 200) {
    val row = context.row()
    row.weighted(GestureView(context, g).apply { background = context.rounded(BACKGROUND, 16) })
    Store.photo(context, g.id).takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.path) }?.let { bitmap ->
        row.addView(ImageView(context).apply {
            setImageBitmap(bitmap)
            scaleType = ImageView.ScaleType.CENTER_CROP
            background = context.rounded(BACKGROUND, 16)
            clipToOutline = true
            contentDescription = "عکس هنگام ضبط"
        }, LinearLayout.LayoutParams(0, MATCH_PARENT, 1f).apply { marginStart = context.dp(8) })
    }
    addView(row, LinearLayout.LayoutParams(MATCH_PARENT, context.dp(heightDp)))
}

/** Starting shapes for gestures drawn by hand. */
object Templates {
    private fun hand(thumbRight: Boolean): Track {
        val p = FloatArray(63)
        val m = if (thumbRight) 1f else -1f
        fun s(i: Int, a: Float, b: Float) { p[i * 3] = 0.5f + a * 0.1f * m; p[i * 3 + 1] = 0.6f + b * 0.1f }
        s(0, 0f, 1f); s(1, 0.3f, 0.7f); s(2, 0.5f, 0.4f); s(3, 0.7f, 0.2f); s(4, 0.9f, 0f)
        for ((f, bx) in listOf(5 to 0.3f, 9 to 0.1f, 13 to -0.1f, 17 to -0.3f)) {
            s(f, bx, 0f); s(f + 1, bx, -0.4f); s(f + 2, bx, -0.6f); s(f + 3, bx, -0.9f)
        }
        return Track.hand(p)
    }

    private fun body(): Track {
        val p = FloatArray(99)
        val xy = mapOf(
            0 to (0.5f to 0.2f), 11 to (0.42f to 0.35f), 12 to (0.58f to 0.35f), 13 to (0.38f to 0.5f), 14 to (0.62f to 0.5f),
            15 to (0.37f to 0.63f), 16 to (0.63f to 0.63f), 23 to (0.45f to 0.65f), 24 to (0.55f to 0.65f),
            25 to (0.45f to 0.8f), 26 to (0.55f to 0.8f), 27 to (0.45f to 0.95f), 28 to (0.55f to 0.95f),
        )
        for ((i, v) in xy) { p[i * 3] = v.first; p[i * 3 + 1] = v.second }
        return Track.body(p, FloatArray(33) { 1f })
    }

    /** In the mirrored picture the right hand's thumb points left. */
    fun create(side: Side, name: String): Gesture {
        val t = when (side) {
            Side.LEFT -> hand(true)
            Side.RIGHT -> hand(false)
            Side.BOTH -> Track.both(hand(true), hand(false))
            Side.BODY -> body()
        }
        // A drawn shape has no depth, so allow a little more slack than a recorded one.
        return Gesture(Store.newId(), name, side, false, t.feat.copyOf(), t.visible.copyOf(), 0, Pose.defaultTolerance(side) + 0.07f)
    }
}

/**
 * Full-screen editor for the points of a still pose. Changes go to [g] only on save;
 * [onSaved] then gets the edited gesture.
 */
fun Context.editPoints(g: Gesture, isNew: Boolean, onSaved: (Gesture) -> Unit) {
    val work = Gesture(g.id, g.name, g.side, false, g.data.copyOf(), g.visible.copyOf(), 0, g.tolerance)
    val dialog = Dialog(this, android.R.style.Theme_Material_NoActionBar)
    val box = column(16).apply { setBackgroundColor(BACKGROUND) }
    box.full(text(if (isNew) "ساخت حرکت با نقاط" else "ویرایش نقاط «${g.name}»", 20f, bold = true))
    box.full(text("هر نقطه را بکشید تا شکل دست یا بدن مثل حرکت شما شود. زرد = دست چپ، سبز = دست راست.", 14f, MUTED), 4)
    val name = input(if (isNew) "" else g.name, "نام حرکت")
    if (isNew) box.full(name, 12)
    var view = GestureView(this, work, onEdit = {})
    val holder = LinearLayout(this)
    holder.addView(view, LinearLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
    box.addView(holder, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f).apply { topMargin = dp(12) })
    val buttons = row()
    buttons.weighted(button("ذخیره", ACCENT) {
        work.name = name.text.toString().trim().ifEmpty { if (isNew) "حرکت دستی" else g.name }
        if (!isNew) {
            work.data.copyInto(g.data)
            g.name = work.name
        }
        dialog.dismiss()
        onSaved(if (isNew) work else g)
    })
    buttons.weighted(button("از اول") {
        g.data.copyInto(work.data)
        holder.removeAllViews()
        view = GestureView(this, work, onEdit = {})
        holder.addView(view, LinearLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
    })
    buttons.weighted(button("انصراف") { dialog.dismiss() })
    box.full(buttons, 12)
    dialog.setContentView(box)
    dialog.show()
}
