package com.motioncontrol.app

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.View
import kotlin.math.min

/** Mirrored camera picture with the tracked points and a message on it. */
@SuppressLint("ViewConstructor")
class CameraView(context: Context, private val messageSize: Float) : View(context) {
    var message = ""
        set(v) {
            if (field == v) return
            field = v
            invalidate()
        }
    private var frame: Frame? = null
    private var bitmap: Bitmap? = null
    private val density = resources.displayMetrics.density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val label = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textAlign = Paint.Align.CENTER
        textSize = messageSize * density
        setShadowLayer(4 * density, 0f, 0f, Color.BLACK)
    }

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
            paint.color = Color.WHITE
            canvas.drawBitmap(b, null, RectF(left, top, left + b.width * s, top + b.height * s), paint)
            val unit = b.height * s // landmarks are in units of image height
            fun points(t: Track?, color: Int) {
                paint.color = color
                if (t != null) for (i in 0 until t.pts.size / 3)
                    canvas.drawCircle(left + t.pts[i * 3] * unit, top + t.pts[i * 3 + 1] * unit, unit / 130, paint)
            }
            points(frame?.body, Color.LTGRAY)
            points(frame?.left, Color.YELLOW)
            points(frame?.right, ACCENT)
        }
        val lines = message.split("\n")
        val step = label.textSize * 1.4f
        lines.forEachIndexed { i, s -> canvas.drawText(s, width / 2f, height - step * (lines.size - i) + label.textSize * 0.8f, label) }
    }
}
