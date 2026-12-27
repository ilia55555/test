package com.motioncontrol.app

import android.accessibilityservice.AccessibilityService
import android.annotation.SuppressLint
import android.content.Intent
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.SystemClock
import android.view.ContextThemeWrapper
import android.view.Display
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import android.view.accessibility.AccessibilityEvent
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.abs
import android.graphics.Point as ScreenPoint

/** Accessibility service: injects the touches and owns every window drawn over the game. */
class ControlService : AccessibilityService() {
    private lateinit var windows: WindowManager
    private lateinit var themed: ContextThemeWrapper
    private lateinit var injector: TouchInjector
    private var tracking: TrackingService? = null
    private var overlay: PlayOverlay? = null
    private var bubble: View? = null
    private var playButton: TextView? = null
    private var editor: EditorView? = null
    private var playing = false

    override fun onServiceConnected() {
        Store.load(this)
        windows = getSystemService(WINDOW_SERVICE) as WindowManager
        themed = ContextThemeWrapper(this, R.style.AppTheme)
        injector = TouchInjector(this) {
            val size = screenSize()
            tracking?.engine?.touches(SystemClock.uptimeMillis(), size.x, size.y) ?: emptyMap()
        }
        instance = this
        TrackingService.instance?.let { attach(it) }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit

    override fun onInterrupt() = setPlaying(false)

    override fun onUnbind(intent: Intent?): Boolean {
        if (instance === this) {
            instance = null
            closeEditor()
            detach()
        }
        return super.onUnbind(intent)
    }

    fun attach(t: TrackingService) {
        tracking = t
        if (overlay == null) overlay = PlayOverlay().also { windows.addView(it, fullScreen(touchable = false)) }
        if (bubble == null && editor == null) showBubble()
    }

    fun detach() {
        setPlaying(false)
        tracking = null
        overlay?.let { windows.removeView(it) }
        overlay = null
        hideBubble()
    }

    fun onFrame() { overlay?.invalidate() }

    private fun setPlaying(on: Boolean) {
        playing = on && tracking != null
        if (playing) injector.start() else injector.stop()
        playButton?.text = if (playing) "⏸" else "▶"
        overlay?.invalidate()
    }

    @Suppress("DEPRECATION")
    private fun screenSize() = ScreenPoint().also {
        getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY).getRealSize(it)
    }

    private fun fullScreen(touchable: Boolean) = LayoutParams(
        LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT, LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        LayoutParams.FLAG_LAYOUT_IN_SCREEN or LayoutParams.FLAG_LAYOUT_NO_LIMITS or LayoutParams.FLAG_KEEP_SCREEN_ON or
            if (touchable) 0 else LayoutParams.FLAG_NOT_TOUCHABLE or LayoutParams.FLAG_NOT_FOCUSABLE,
        PixelFormat.TRANSLUCENT
    ).apply {
        // Cover the whole panel, so that view and touch coordinates agree.
        if (Build.VERSION.SDK_INT >= 30) {
            layoutInDisplayCutoutMode = LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            fitInsetsTypes = 0
        } else if (Build.VERSION.SDK_INT >= 28) {
            layoutInDisplayCutoutMode = LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    // ---- floating menu ----

    @SuppressLint("ClickableViewAccessibility")
    private fun showBubble() {
        val params = LayoutParams(
            LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT, LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            LayoutParams.FLAG_NOT_FOCUSABLE or LayoutParams.FLAG_LAYOUT_IN_SCREEN, PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = dp(8)
            y = dp(8)
        }
        val box = LinearLayout(themed).apply { background = rounded(0xCC1C232A.toInt(), 20) }
        fun item(symbol: String, description: String, onClick: () -> Unit) = themed.text(symbol, 20f).apply {
            gravity = Gravity.CENTER
            contentDescription = description
            setOnClickListener { onClick() }
            box.addView(this, LinearLayout.LayoutParams(dp(44), dp(44)))
        }
        val handle = item("☰", "منو") {
            for (i in 1 until box.childCount) box.getChildAt(i).let { it.visibility = if (it.visibility == View.GONE) View.VISIBLE else View.GONE }
        }
        playButton = item(if (playing) "⏸" else "▶", "شروع یا توقف لمس‌ها") { setPlaying(!playing) }
        item("⌖", "تنظیم مرکز") { tracking?.engine?.calibrate() }
        item("✎", "ویرایش دکمه‌ها") { openEditor() }
        item("✕", "بستن") { TrackingService.stop(this) }

        val slop = ViewConfiguration.get(this).scaledTouchSlop
        var downX = 0f
        var downY = 0f
        var startX = 0
        var startY = 0
        var dragging = false
        handle.setOnTouchListener { v, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = e.rawX; downY = e.rawY; startX = params.x; startY = params.y; dragging = false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (e.rawX - downX).toInt()
                    val dy = (e.rawY - downY).toInt()
                    if (abs(dx) > slop || abs(dy) > slop) dragging = true
                    if (dragging) {
                        params.x = startX + dx
                        params.y = startY + dy
                        windows.updateViewLayout(box, params)
                    }
                }
                MotionEvent.ACTION_UP -> if (!dragging) v.performClick()
            }
            true
        }
        windows.addView(box, params)
        bubble = box
    }

    private fun hideBubble() {
        bubble?.let { windows.removeView(it) }
        bubble = null
        playButton = null
    }

    // ---- editor ----

    fun openEditor() {
        if (editor != null) return
        setPlaying(false)
        hideBubble()
        overlay?.visibility = View.GONE
        editor = EditorView(themed, Store.active) {
            Store.save(this)
            closeEditor()
            tracking?.reload()
        }.also { windows.addView(it, fullScreen(touchable = true)) }
    }

    private fun closeEditor() {
        editor?.let { windows.removeView(it) }
        editor = null
        overlay?.visibility = View.VISIBLE
        if (tracking != null && bubble == null) showBubble()
    }

    /** Shows the controls and what is being recognised; never receives touches. */
    private inner class PlayOverlay : View(this) {
        private val painter = ControlPainter(this)

        override fun onDraw(canvas: android.graphics.Canvas) {
            val t = tracking ?: return
            val engine = t.engine
            if (Store.showControls) for (c in Store.active.controls) {
                val on = if (playing) c.id in engine.pressed else c.gestureId != null && c.gestureId in engine.held
                painter.draw(canvas, c, width, height, on, 0.45f)
            }
            val f = t.frame
            val status = when {
                f == null -> "در حال روشن شدن دوربین…"
                !engine.calibrated -> "دست‌ها (یا سر) را یک ثانیه در حالت وسط نگه دارید"
                else -> "چپ ${mark(f.left)}   راست ${mark(f.right)}" + if (playing) "" else "   (متوقف)"
            }
            painter.status(canvas, status, width)
        }

        private fun mark(t: Track?) = if (t != null) "✓" else "✗"
    }

    companion object {
        /** Set while the user has the service switched on. */
        var instance: ControlService? = null
            private set
    }
}
