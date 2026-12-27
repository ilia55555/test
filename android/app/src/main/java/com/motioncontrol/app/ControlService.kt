package com.motioncontrol.app

import android.accessibilityservice.AccessibilityService
import android.annotation.SuppressLint
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.media.AudioManager
import android.os.Build
import android.os.SystemClock
import android.view.ContextThemeWrapper
import android.view.Display
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import android.view.accessibility.AccessibilityEvent
import android.widget.ImageView
import android.widget.LinearLayout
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
    private var camera: CameraView? = null
    private var playButton: ImageView? = null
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
        showCamera(Store.showCamera)
        // With a cursor the user sees what will be touched, so it can start right away.
        if (Store.active.cursor.enabled) setPlaying(true)
    }

    fun detach() {
        setPlaying(false)
        tracking = null
        overlay?.let { windows.removeView(it) }
        overlay = null
        showCamera(false)
        hideBubble()
    }

    fun onFrame(f: Frame, bitmap: Bitmap) {
        overlay?.invalidate()
        camera?.let { view ->
            val held = tracking?.engine?.held.orEmpty()
            view.message = held.joinToString("\n") { Store.gestureTitle(it) }
            view.show(f, bitmap)
            val height = view.layoutParams.width * bitmap.height / bitmap.width
            if (view.layoutParams.height != height) {
                view.layoutParams.height = height
                windows.updateViewLayout(view, view.layoutParams)
            }
        }
    }

    /** Runs an action that is not a touch. */
    fun perform(a: Action) {
        if (a == Action.PAUSE) return setPlaying(!playing)
        if (!playing) return
        val audio = getSystemService(AudioManager::class.java)
        fun volume(direction: Int) = audio.adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, AudioManager.FLAG_SHOW_UI)
        when (a) {
            Action.BACK -> performGlobalAction(GLOBAL_ACTION_BACK)
            Action.HOME -> performGlobalAction(GLOBAL_ACTION_HOME)
            Action.RECENTS -> performGlobalAction(GLOBAL_ACTION_RECENTS)
            Action.NOTIFICATIONS -> performGlobalAction(GLOBAL_ACTION_NOTIFICATIONS)
            Action.QUICK_SETTINGS -> performGlobalAction(GLOBAL_ACTION_QUICK_SETTINGS)
            Action.SCREENSHOT -> if (Build.VERSION.SDK_INT >= 28) performGlobalAction(GLOBAL_ACTION_TAKE_SCREENSHOT)
            Action.LOCK -> if (Build.VERSION.SDK_INT >= 28) performGlobalAction(GLOBAL_ACTION_LOCK_SCREEN)
            Action.VOLUME_UP -> volume(AudioManager.ADJUST_RAISE)
            Action.VOLUME_DOWN -> volume(AudioManager.ADJUST_LOWER)
            Action.PLAY_PAUSE -> for (type in intArrayOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
                audio.dispatchMediaKeyEvent(KeyEvent(type, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE))
            }
            else -> Unit // touches come from the engine
        }
    }

    private fun setPlaying(on: Boolean) {
        playing = on && tracking != null
        tracking?.engine?.clearPlanned()
        if (playing) injector.start() else injector.stop()
        playButton?.setImageDrawable(themed.icon(if (playing) Icon.PAUSE else Icon.PLAY))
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

    private fun showBubble() {
        val params = LayoutParams(
            LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT, LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            LayoutParams.FLAG_NOT_FOCUSABLE or LayoutParams.FLAG_LAYOUT_IN_SCREEN, PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = dp(8)
            y = dp(8)
        }
        val box = LinearLayout(themed).apply {
            background = rounded(0xE6181D25.toInt(), 24)
            layoutDirection = View.LAYOUT_DIRECTION_LTR
        }
        fun item(icon: Icon, description: String, onClick: () -> Unit) = ImageView(themed).apply {
            setImageDrawable(themed.icon(icon))
            scaleType = ImageView.ScaleType.CENTER
            contentDescription = description
            setOnClickListener { onClick() }
            box.addView(this, LinearLayout.LayoutParams(dp(48), dp(48)))
        }
        val handle = item(Icon.MENU, "جمع یا باز کردن منو") {
            for (i in 1 until box.childCount) box.getChildAt(i).let { it.visibility = if (it.visibility == View.GONE) View.VISIBLE else View.GONE }
        }
        playButton = item(if (playing) Icon.PAUSE else Icon.PLAY, "شروع یا توقف لمس‌ها") { setPlaying(!playing) }
        item(Icon.CAMERA, "نمایش یا پنهان کردن دوربین") {
            Store.showCamera = !Store.showCamera
            Store.save(this)
            showCamera(Store.showCamera)
        }
        item(Icon.TARGET, "تنظیم مرکز") { tracking?.engine?.calibrate() }
        if (Store.active.controls.isNotEmpty()) item(Icon.EDIT, "ویرایش دکمه‌های روی صفحه") { openEditor() }
        item(Icon.CLOSE, "خاموش کردن") { TrackingService.stop(this) }
        draggable(box, handle, params) {}
        windows.addView(box, params)
        bubble = box
    }

    /** Rebuilds what depends on the active profile. */
    fun profileChanged() {
        if (bubble != null) { hideBubble(); showBubble() }
        overlay?.invalidate()
    }

    /** Dragging [handle] moves [window]; a tap on it still counts as a click. */
    @SuppressLint("ClickableViewAccessibility")
    private fun draggable(window: View, handle: View, params: LayoutParams, onMoved: () -> Unit) {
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
                        val size = screenSize()
                        params.x = (startX + dx).coerceIn(0, maxOf(0, size.x - window.width))
                        params.y = (startY + dy).coerceIn(0, maxOf(0, size.y - window.height))
                        windows.updateViewLayout(window, params)
                    }
                }
                MotionEvent.ACTION_UP -> if (dragging) onMoved() else v.performClick()
            }
            true
        }
    }

    // ---- camera box ----

    fun refreshCamera() = showCamera(Store.showCamera)

    /** Small window where the user sees themselves: drag to move, tap to change size. */
    private fun showCamera(show: Boolean) {
        if (!show) {
            camera?.let { windows.removeView(it) }
            camera = null
            return
        }
        if (camera != null || tracking == null) return
        val size = screenSize()
        val width = dp(Store.cameraWidth)
        val params = LayoutParams(
            width, width * 4 / 3, LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            LayoutParams.FLAG_NOT_FOCUSABLE or LayoutParams.FLAG_LAYOUT_IN_SCREEN, PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = Store.cameraX.coerceIn(0, maxOf(0, size.x - width))
            y = Store.cameraY.coerceIn(0, maxOf(0, size.y - height))
        }
        val view = CameraView(themed, 11f).apply {
            background = rounded(0xFF181D25.toInt(), 16)
            clipToOutline = true
            contentDescription = "تصویر دوربین"
        }
        view.setOnClickListener {
            Store.cameraWidth = when (Store.cameraWidth) { 90 -> 130; 130 -> 200; else -> 90 }
            Store.save(this)
            params.height = params.height * dp(Store.cameraWidth) / params.width
            params.width = dp(Store.cameraWidth)
            windows.updateViewLayout(view, params)
        }
        draggable(view, view, params) {
            Store.cameraX = params.x
            Store.cameraY = params.y
            Store.save(this)
        }
        windows.addView(view, params)
        camera = view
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
        showCamera(false)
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
        if (tracking != null && bubble == null) {
            showBubble()
            showCamera(Store.showCamera)
        }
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
            val finger = if (playing) engine.fingerAt else null
            (finger ?: engine.cursorAt)?.let {
                painter.cursor(canvas, it.x * width, it.y * height, finger != null, playing, engine.dwellProgress)
            }
            val status = when {
                t.frame == null -> "در حال روشن شدن دوربین…"
                !engine.calibrated -> "دست (یا سر) را یک ثانیه در حالت راحت وسط نگه دارید"
                !playing -> "متوقف است؛ برای شروع دکمهٔ پخش را بزنید"
                else -> return
            }
            painter.status(canvas, status, width)
        }
    }

    companion object {
        /** Set while the user has the service switched on. */
        var instance: ControlService? = null
            private set
    }
}
