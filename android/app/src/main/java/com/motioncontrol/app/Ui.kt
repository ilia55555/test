package com.motioncontrol.app

import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.LinearLayout
import android.widget.SeekBar
import android.widget.TextView
import kotlin.math.roundToInt

val ACCENT = Color.parseColor("#4DD0B1")
val CARD = Color.parseColor("#1C232A")
val CHIP = Color.parseColor("#2B353E")
val DANGER = Color.parseColor("#EF6C6C")

fun Context.dp(v: Int) = (v * resources.displayMetrics.density).roundToInt()

fun Context.rounded(color: Int, radius: Int = 12) = GradientDrawable().apply {
    setColor(color)
    cornerRadius = dp(radius).toFloat()
}

fun Context.column(padding: Int = 0) = LinearLayout(this).apply {
    orientation = LinearLayout.VERTICAL
    layoutDirection = View.LAYOUT_DIRECTION_RTL
    dp(padding).let { setPadding(it, it, it, it) }
}

fun Context.row() = LinearLayout(this).apply {
    layoutDirection = View.LAYOUT_DIRECTION_RTL
    gravity = Gravity.CENTER_VERTICAL
}

fun Context.text(s: String, size: Float = 15f, color: Int = Color.WHITE) = TextView(this).apply {
    text = s
    textSize = size
    setTextColor(color)
    dp(4).let { setPadding(it, it, it, it) }
}

fun Context.button(s: String, color: Int = CHIP, onClick: () -> Unit) = Button(this).apply {
    text = s
    isAllCaps = false
    backgroundTintList = ColorStateList.valueOf(color)
    setTextColor(if (color == ACCENT) Color.BLACK else Color.WHITE)
    setOnClickListener { onClick() }
}

fun LinearLayout.full(v: View, top: Int = 0) = addView(v, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = context.dp(top) })
fun LinearLayout.weighted(v: View) = addView(v, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))

/** A titled slider over [min]..[max]. */
fun LinearLayout.slider(title: String, min: Float, max: Float, value: Float, onChange: (Float) -> Unit) {
    fun caption(v: Float) = "$title: ${(v * 100).roundToInt()}٪"
    val label = context.text(caption(value), 14f)
    full(label, 6)
    full(SeekBar(context).apply {
        this.max = 100
        progress = ((value - min) / (max - min) * 100).roundToInt()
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
}

/** Mutually exclusive buttons, two per row. */
fun <T> LinearLayout.choices(title: String, options: List<T>, selected: T, name: (T) -> String, onPick: (T) -> Unit) {
    full(context.text(title, 14f), 6)
    for (pair in options.chunked(2)) {
        val row = context.row()
        for (o in pair) row.weighted(context.button(name(o), if (o == selected) ACCENT else CHIP) { onPick(o) })
        full(row)
    }
}
