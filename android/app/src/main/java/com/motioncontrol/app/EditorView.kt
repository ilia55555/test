package com.motioncontrol.app

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.text.Editable
import android.text.TextWatcher
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import kotlin.math.hypot
import kotlin.math.min

class ControlPainter(view: View) {
    private val density = view.resources.displayMetrics.density
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = 2 * density }
    private val label = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        textSize = 13 * density
        setShadowLayer(3 * density, 0f, 0f, Color.BLACK)
    }

    fun draw(canvas: Canvas, c: Control, w: Int, h: Int, on: Boolean, opacity: Float) {
        val x = c.x * w
        val y = c.y * h
        val r = c.size * min(w, h)
        fill.color = if (on) ACCENT else Color.BLACK
        fill.alpha = (opacity * if (on) 200 else 110).toInt()
        line.color = if (on) ACCENT else Color.WHITE
        line.alpha = (opacity * 255).toInt()
        canvas.drawCircle(x, y, r, fill)
        canvas.drawCircle(x, y, r, line)
        when (c.type) {
            ControlType.JOYSTICK -> canvas.drawCircle(x, y, r * 0.35f, line)
            ControlType.LOOK -> {
                canvas.drawLine(x - r * 0.3f, y, x + r * 0.3f, y, line)
                canvas.drawLine(x, y - r * 0.3f, x, y + r * 0.3f, line)
            }
            ControlType.SWIPE -> canvas.drawLine(x, y, x + c.direction.dx * 2 * r, y + c.direction.dy * 2 * r, line)
            ControlType.BUTTON -> Unit
        }
        val drop = if (c.type == ControlType.LOOK) r * 0.6f else 0f // clear of the cross
        canvas.drawText(c.label, x, y + drop + label.textSize / 3, label)
    }

    fun status(canvas: Canvas, s: String, w: Int) {
        val half = label.measureText(s) / 2 + 14 * density
        fill.color = 0xCC181D25.toInt()
        canvas.drawRoundRect(w / 2f - half, 40 * density, w / 2f + half, 72 * density, 16 * density, 16 * density, fill)
        canvas.drawText(s, w / 2f, 61 * density, label)
    }

    fun cursor(canvas: Canvas, x: Float, y: Float, touching: Boolean, active: Boolean, progress: Float) {
        val r = (if (touching) 11 else 16) * density
        fill.color = if (touching) ACCENT else Color.BLACK
        fill.alpha = if (touching) 220 else 70
        canvas.drawCircle(x, y, r, fill)
        line.color = if (active) ACCENT else Color.LTGRAY
        line.alpha = 255
        canvas.drawCircle(x, y, r, line)
        fill.color = Color.WHITE
        canvas.drawCircle(x, y, 3 * density, fill)
        if (progress > 0.15f) {
            line.color = Color.WHITE
            val o = r + 5 * density
            canvas.drawArc(x - o, y - o, x + o, y + o, -90f, 360 * progress, false, line)
        }
    }
}

/** Full-screen layout editor shown over the game: drag controls, tap one to configure it. */
@SuppressLint("ViewConstructor")
class EditorView(context: Context, private val profile: Profile, private val onDone: () -> Unit) : FrameLayout(context) {
    private val board = Board()
    private val toolbar = context.row()
    private val panel = ScrollView(context).apply {
        background = context.rounded(0xF0181D25.toInt())
        visibility = View.GONE
        isClickable = true // keep touches from reaching the board behind
    }
    private var selected: Control? = null

    init {
        setBackgroundColor(0x66000000)
        layoutDirection = View.LAYOUT_DIRECTION_LTR
        isFocusableInTouchMode = true
        addView(board, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        toolbar.background = context.rounded(0xF0181D25.toInt(), 20)
        context.dp(6).let { toolbar.setPadding(it, it, it, it) }
        toolbar.addView(context.button("ذخیره", ACCENT) { onDone() })
        toolbar.addView(context.button("+ افزودن") { showAdd() })
        addView(toolbar, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT, Gravity.TOP or Gravity.CENTER_HORIZONTAL))
        addView(panel)
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        requestFocus()
    }

    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        if (e.keyCode != KeyEvent.KEYCODE_BACK) return super.dispatchKeyEvent(e)
        if (e.action == KeyEvent.ACTION_UP) if (panel.visibility == View.VISIBLE) closePanel() else onDone()
        return true
    }

    private fun closePanel() {
        selected = null
        panel.visibility = View.GONE
        board.invalidate()
    }

    /** Fills the side panel, placed on whichever side leaves [near] visible. */
    private fun show(near: Control?, content: LinearLayout.() -> Unit) {
        val box = context.column(10)
        val head = context.row()
        head.weighted(context.text(near?.label ?: "افزودن", 17f))
        head.addView(context.button("بستن") { closePanel() })
        box.full(head)
        box.content()
        panel.removeAllViews()
        panel.addView(box)
        val side = if ((near?.x ?: 0f) < 0.5f) Gravity.RIGHT else Gravity.LEFT
        panel.layoutParams = LayoutParams(min(context.dp(320), width * 4 / 5), LayoutParams.MATCH_PARENT, side)
        panel.visibility = View.VISIBLE
        board.invalidate()
    }

    private fun showAdd() {
        selected = null
        show(null) {
            for (type in ControlType.entries) full(context.button(type.title) {
                val big = type == ControlType.JOYSTICK || type == ControlType.LOOK
                val c = Control(
                    Store.newId(), type.title, type, 0.5f, 0.5f, if (big) 0.16f else 0.08f,
                    pointer = if (type == ControlType.LOOK) Pointer.RIGHT_PALM else Pointer.LEFT_PALM,
                )
                profile.controls += c
                select(c)
            })
        }
    }

    private fun select(c: Control) {
        selected = c
        show(c) {
            full(context.text("نام", 14f))
            full(EditText(context).apply {
                setText(c.label)
                setSingleLine()
                addTextChangedListener(object : TextWatcher {
                    override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, n: Int) = Unit
                    override fun onTextChanged(s: CharSequence?, a: Int, b: Int, n: Int) = Unit
                    override fun afterTextChanged(s: Editable) {
                        c.label = s.toString()
                        board.invalidate()
                    }
                })
            })
            slider("اندازه", 0.03f, 0.4f, c.size) { c.size = it; board.invalidate() }
            when (c.type) {
                ControlType.BUTTON -> {
                    gesturePicker(c)
                    choices("نوع لمس", PressMode.entries, c.mode, { it.title }) { c.mode = it; select(c) }
                }
                ControlType.SWIPE -> {
                    gesturePicker(c)
                    choices("جهت", Direction.entries, c.direction, { it.title }) { c.direction = it; select(c) }
                }
                ControlType.JOYSTICK, ControlType.LOOK -> {
                    choices("با چه چیزی حرکت کند", Pointer.entries, c.pointer, { it.title }) { c.pointer = it; select(c) }
                    slider("حساسیت", 0.3f, 3f, c.sensitivity) { c.sensitivity = it }
                    slider("ناحیهٔ بی‌حرکت وسط", 0.05f, 0.6f, c.deadZone) { c.deadZone = it }
                    if (c.type == ControlType.LOOK) {
                        choices("روش چرخش", listOf(true, false), c.continuous, { if (it) "پیوسته" else "همراه دست" }) {
                            c.continuous = it
                            select(c)
                        }
                    }
                }
            }
            full(context.button("حذف این مورد", DANGER) { profile.controls.remove(c); closePanel() }, 12)
        }
    }

    private fun LinearLayout.gesturePicker(c: Control) {
        full(context.text("حرکت", 14f), 6)
        full(context.button(Store.gestureTitle(c.gestureId), ACCENT) { showGestures(c) })
    }

    private fun showGestures(c: Control) = show(c) {
        fun option(id: String?) = full(context.button(Store.gestureTitle(id), if (id == c.gestureId) ACCENT else CHIP) {
            c.gestureId = id
            select(c)
        })
        full(context.text("حرکت‌های ثبت‌شدهٔ من", 14f), 6)
        if (Store.gestures.isEmpty()) full(context.text("هنوز چیزی ثبت نشده؛ از بخش حرکت‌ها در اپ ثبت کنید.", 13f))
        Store.gestures.forEach { option(it.id) }
        full(context.text("حرکت‌های آماده", 14f), 6)
        for (side in listOf(Side.RIGHT, Side.LEFT)) BuiltIn.entries.forEach { option(it.id(side)) }
        option(null)
    }

    private inner class Board : View(context) {
        private val painter = ControlPainter(this)
        private var grabbed: Control? = null
        private var dx = 0f
        private var dy = 0f
        private var moved = false
        private var downX = 0f
        private var downY = 0f

        override fun onDraw(canvas: Canvas) {
            for (c in profile.controls) painter.draw(canvas, c, width, height, c === selected, 1f)
        }

        @SuppressLint("ClickableViewAccessibility")
        override fun onTouchEvent(e: MotionEvent): Boolean {
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    // Prefer the smallest hit, so a button on top of a big look pad stays reachable.
                    grabbed = profile.controls.filter {
                        hypot(e.x - it.x * width, e.y - it.y * height) <= maxOf(it.size * min(width, height), context.dp(20).toFloat())
                    }.minByOrNull { it.size }
                    grabbed?.let { dx = it.x * width - e.x; dy = it.y * height - e.y }
                    downX = e.x
                    downY = e.y
                    moved = false
                }
                MotionEvent.ACTION_MOVE -> grabbed?.let {
                    if (hypot(e.x - downX, e.y - downY) > context.dp(8)) moved = true
                    if (moved) {
                        it.x = ((e.x + dx) / width).coerceIn(0f, 1f)
                        it.y = ((e.y + dy) / height).coerceIn(0f, 1f)
                        invalidate()
                    }
                }
                MotionEvent.ACTION_UP -> {
                    val c = grabbed
                    if (c == null) closePanel() else if (!moved) select(c)
                    grabbed = null
                }
            }
            return true
        }
    }
}
