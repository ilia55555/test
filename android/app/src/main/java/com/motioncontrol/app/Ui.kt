package com.motioncontrol.app

import android.app.Dialog
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.EditText
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import android.widget.TextView
import androidx.core.graphics.PathParser
import kotlin.math.roundToInt

val BACKGROUND = Color.parseColor("#0E1116")
val CARD = Color.parseColor("#181D25")
val CHIP = Color.parseColor("#262D38")
val ACCENT = Color.parseColor("#4DD0B1")
val ON_ACCENT = Color.parseColor("#06251E")
val MUTED = Color.parseColor("#97A3B2")
val DANGER = Color.parseColor("#F08080")

/** Material icon outlines on a 24x24 grid. */
enum class Icon(val path: String) {
    HOME("M10,20v-6h4v6h5v-8h3L12,3 2,12h3v8z"),
    HAND("M23,5.5V20c0,2.2 -1.8,4 -4,4h-7.3c-1.08,0 -2.1,-0.43 -2.85,-1.19L1,14.83s1.26,-1.23 1.3,-1.25c0.22,-0.19 0.49,-0.29 0.79,-0.29 0.22,0 0.42,0.06 0.6,0.16 0.04,0.01 4.31,2.46 4.31,2.46V4c0,-0.83 0.67,-1.5 1.5,-1.5S11,3.17 11,4v7h1V1.5c0,-0.83 0.67,-1.5 1.5,-1.5S15,0.67 15,1.5V11h1V2.5c0,-0.83 0.67,-1.5 1.5,-1.5s1.5,0.67 1.5,1.5V11h1V5.5c0,-0.83 0.67,-1.5 1.5,-1.5s1.5,0.67 1.5,1.5z"),
    TUNE("M3,17v2h6v-2H3zM3,5v2h10V5H3zM13,21v-2h8v-2h-8v-2h-2v6h2zM7,9v2H3v2h4v2h2V9H7zM21,13v-2H11v2h10zM15,9h2V7h4V5h-4V3h-2v6z"),
    PLAY("M8,5v14l11,-7z"),
    PAUSE("M6,19h4V5H6v14zM14,5v14h4V5h-4z"),
    EDIT("M3,17.25V21h3.75L17.81,9.94l-3.75,-3.75L3,17.25zM20.71,7.04c0.39,-0.39 0.39,-1.02 0,-1.41l-2.34,-2.34c-0.39,-0.39 -1.02,-0.39 -1.41,0l-1.83,1.83 3.75,3.75 1.83,-1.83z"),
    TARGET("M12,8c-2.21,0 -4,1.79 -4,4s1.79,4 4,4 4,-1.79 4,-4 -1.79,-4 -4,-4zM20.94,11c-0.46,-4.17 -3.77,-7.48 -7.94,-7.94V1h-2v2.06C6.83,3.52 3.52,6.83 3.06,11H1v2h2.06c0.46,4.17 3.77,7.48 7.94,7.94V23h2v-2.06c4.17,-0.46 7.48,-3.77 7.94,-7.94H23v-2h-2.06zM12,19c-3.87,0 -7,-3.13 -7,-7s3.13,-7 7,-7 7,3.13 7,7 -3.13,7 -7,7z"),
    CAMERA("M17,10.5V7c0,-0.55 -0.45,-1 -1,-1H4c-0.55,0 -1,0.45 -1,1v10c0,0.55 0.45,1 1,1h12c0.55,0 1,-0.45 1,-1v-3.5l4,4v-11l-4,4z"),
    CLOSE("M19,6.41L17.59,5 12,10.59 6.41,5 5,6.41 10.59,12 5,17.59 6.41,19 12,13.41 17.59,19 19,17.59 13.41,12z"),
    MENU("M3,18h18v-2H3v2zM3,13h18v-2H3v2zM3,6v2h18V6H3z"),
}

private class IconDrawable(icon: Icon, private val size: Int, color: Int) : Drawable() {
    private val path = PathParser.createPathFromPathData(icon.path)
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    override fun draw(canvas: Canvas) {
        canvas.save()
        canvas.translate(bounds.left.toFloat(), bounds.top.toFloat())
        canvas.scale(bounds.width() / 24f, bounds.height() / 24f)
        canvas.drawPath(path, paint)
        canvas.restore()
    }

    override fun getIntrinsicWidth() = size
    override fun getIntrinsicHeight() = size
    override fun setAlpha(alpha: Int) { paint.alpha = alpha }
    override fun setColorFilter(filter: ColorFilter?) { paint.colorFilter = filter }
    @Deprecated("Deprecated in Java")
    override fun getOpacity() = PixelFormat.TRANSLUCENT
}

fun Context.icon(icon: Icon, color: Int = Color.WHITE, size: Int = 24): Drawable = IconDrawable(icon, dp(size), color)

/** Persian digits. */
fun Int.fa() = toString().map { if (it in '0'..'9') '۰' + (it - '0') else it }.joinToString("")

fun Context.dp(v: Int) = (v * resources.displayMetrics.density).roundToInt()

fun Context.rounded(color: Int, radius: Int = 12) = GradientDrawable().apply {
    setColor(color)
    cornerRadius = dp(radius).toFloat()
}

private fun Context.pressable(color: Int, radius: Int) =
    RippleDrawable(ColorStateList.valueOf(0x33FFFFFF), rounded(color, radius), rounded(Color.WHITE, radius))

fun Context.column(padding: Int = 0) = LinearLayout(this).apply {
    orientation = LinearLayout.VERTICAL
    layoutDirection = View.LAYOUT_DIRECTION_RTL
    dp(padding).let { setPadding(it, it, it, it) }
}

fun Context.row() = LinearLayout(this).apply {
    layoutDirection = View.LAYOUT_DIRECTION_RTL
    gravity = Gravity.CENTER_VERTICAL
}

fun Context.text(s: String, size: Float = 15f, color: Int = Color.WHITE, bold: Boolean = false) = TextView(this).apply {
    text = s
    textSize = size
    setTextColor(color)
    textDirection = View.TEXT_DIRECTION_RTL
    if (bold) typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
}

fun Context.button(s: String, color: Int = CHIP, onClick: () -> Unit) =
    text(s, 15f, when (color) { ACCENT -> ON_ACCENT; DANGER -> DANGER; else -> Color.WHITE }, bold = color == ACCENT).apply {
        gravity = Gravity.CENTER
        minHeight = dp(48)
        setPadding(dp(16), dp(8), dp(16), dp(8))
        background = pressable(if (color == DANGER) 0x26F08080 else color, 14)
        setOnClickListener { onClick() }
    }

fun Context.iconButton(icon: Icon, description: String, color: Int = MUTED, onClick: () -> Unit) = ImageView(this).apply {
    setImageDrawable(icon(icon, color, 20))
    scaleType = ImageView.ScaleType.CENTER
    contentDescription = description
    background = pressable(Color.TRANSPARENT, 24)
    minimumWidth = dp(48)
    minimumHeight = dp(48)
    setOnClickListener { onClick() }
}

fun Context.input(value: String, hintText: String = "") = EditText(this).apply {
    setText(value)
    hint = hintText
    setSingleLine()
    setTextColor(Color.WHITE)
    setHintTextColor(MUTED)
    textDirection = View.TEXT_DIRECTION_RTL
    background = rounded(CHIP, 14)
    setPadding(dp(16), dp(12), dp(16), dp(12))
}

fun LinearLayout.full(v: View, top: Int = 0) = addView(v, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = context.dp(top) })
fun LinearLayout.weighted(v: View) = addView(v, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))

/** Heading above a card. */
fun LinearLayout.section(title: String, build: LinearLayout.() -> Unit) {
    full(context.text(title, 14f, MUTED, bold = true).apply { setPadding(context.dp(6), 0, context.dp(6), 0) }, 24)
    full(context.column(6).apply { background = context.rounded(CARD, 20); build() }, 8)
}

/** Title over a caption, with an optional view at the end. */
fun LinearLayout.item(
    title: String,
    caption: String? = null,
    color: Int = Color.WHITE,
    end: View? = null,
    lead: View? = null,
    onClick: (() -> Unit)? = null,
) {
    val row = context.row().apply { setPadding(context.dp(12), context.dp(8), context.dp(12), context.dp(8)); minimumHeight = context.dp(56) }
    lead?.let { row.addView(it, LinearLayout.LayoutParams(context.dp(52), context.dp(52)).apply { marginEnd = context.dp(12) }) }
    val texts = context.column()
    texts.full(context.text(title, 16f, color))
    if (caption != null) texts.full(context.text(caption, 13f, MUTED), 2)
    row.weighted(texts)
    end?.let { row.addView(it) }
    if (onClick != null) {
        row.background = context.pressable(Color.TRANSPARENT, 14)
        row.setOnClickListener { onClick() }
    }
    full(row)
}

fun LinearLayout.toggle(title: String, caption: String?, value: Boolean, set: (Boolean) -> Unit) {
    val switch = Switch(context).apply {
        isChecked = value
        thumbTintList = ColorStateList(arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()), intArrayOf(ACCENT, MUTED))
        contentDescription = title
        setOnCheckedChangeListener { _, on -> set(on) }
    }
    item(title, caption, end = switch) { switch.toggle() }
}

/** A titled slider over [min]..[max]. */
fun LinearLayout.slider(title: String, min: Float, max: Float, value: Float, onChange: (Float) -> Unit) {
    fun caption(v: Float) = "$title: ${(v * 100).roundToInt().fa()}٪"
    val box = context.column().apply { setPadding(context.dp(12), context.dp(8), context.dp(12), context.dp(8)) }
    val label = context.text(caption(value), 14f)
    box.full(label)
    box.full(SeekBar(context).apply {
        this.max = 100
        progress = ((value - min) / (max - min) * 100).roundToInt()
        progressTintList = ColorStateList.valueOf(ACCENT)
        thumbTintList = ColorStateList.valueOf(ACCENT)
        contentDescription = title
        setPadding(context.dp(12), context.dp(10), context.dp(12), context.dp(10))
        setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar, p: Int, fromUser: Boolean) {
                if (!fromUser) return
                val v = min + (max - min) * p / 100f
                label.text = caption(v)
                onChange(v)
            }

            override fun onStartTrackingTouch(bar: SeekBar) = Unit
            override fun onStopTrackingTouch(bar: SeekBar) = Unit
        })
    })
    full(box)
}

/** Mutually exclusive options, up to three per row. */
fun <T> LinearLayout.choices(title: String, options: List<T>, selected: T, name: (T) -> String, onPick: (T) -> Unit) {
    val box = context.column().apply { setPadding(context.dp(6), context.dp(8), context.dp(6), context.dp(8)) }
    box.full(context.text(title, 14f, MUTED).apply { setPadding(context.dp(6), 0, context.dp(6), 0) })
    for (group in options.chunked(if (options.size == 3) 3 else 2)) {
        val row = context.row()
        for (o in group) row.addView(
            context.button(name(o), if (o == selected) ACCENT else CHIP) { onPick(o) }.apply {
                textSize = 14f
                setPadding(context.dp(6), context.dp(6), context.dp(6), context.dp(6))
                maxLines = 2
                ellipsize = TextUtils.TruncateAt.END
            },
            LinearLayout.LayoutParams(0, MATCH_PARENT, 1f).apply { context.dp(3).let { setMargins(it, it, it, it) } }
        )
        box.full(row, 2)
    }
    full(box)
}

/** Dialog rising from the bottom of the screen; [build] gets the function that closes it. */
fun Context.sheet(title: String, build: LinearLayout.(close: () -> Unit) -> Unit) {
    val dialog = Dialog(this, android.R.style.Theme_Material_Dialog_NoActionBar)
    val box = column(12)
    box.full(text(title, 18f, bold = true).apply { setPadding(dp(12), dp(12), dp(12), dp(8)) })
    box.build { dialog.dismiss() }
    dialog.setContentView(ScrollView(this).apply { background = rounded(CARD, 24); addView(box) })
    dialog.window?.apply {
        setBackgroundDrawable(null)
        setGravity(Gravity.BOTTOM)
        setLayout(MATCH_PARENT, WRAP_CONTENT)
    }
    dialog.show()
}

fun Context.askName(title: String, current: String, onName: (String) -> Unit) = sheet(title) { close ->
    val field = context.input(current)
    full(field, 4)
    full(context.button("تأیید", ACCENT) {
        field.text.toString().trim().takeIf { it.isNotEmpty() }?.let { onName(it); close() }
    }, 12)
}

/** Lists recorded and built-in gestures. [onRecord] adds an entry for recording a new one. */
fun Context.pickGesture(current: String?, onRecord: (() -> Unit)?, onPick: (String) -> Unit) = sheet("کدام حرکت؟") { close ->
    fun option(id: String, title: String) = item(title, color = if (id == current) ACCENT else Color.WHITE) { close(); onPick(id) }
    if (onRecord != null) item("ضبط حرکت جدید", "هر حالت یا حرکتی که خودتان بخواهید", ACCENT) { close(); onRecord() }
    if (Store.gestures.isNotEmpty()) section("حرکت‌های من") {
        for (g in Store.gestures) item(Store.gestureTitle(g.id), color = if (g.id == current) ACCENT else Color.WHITE, lead = context.thumb(g)) {
            close()
            onPick(g.id)
        }
    }
    for (side in listOf(Side.RIGHT, Side.LEFT)) section(side.title) { BuiltIn.entries.forEach { option(it.id(side), it.title) } }
}

fun Context.pickAction(current: Action?, onPick: (Action) -> Unit) = sheet("چه کاری انجام شود؟") { close ->
    for (a in Action.entries) item(a.title, a.hint, if (a == current) ACCENT else Color.WHITE) { close(); onPick(a) }
}
