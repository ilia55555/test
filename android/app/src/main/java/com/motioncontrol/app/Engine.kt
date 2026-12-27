package com.motioncontrol.app

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.min

enum class ControlType(val title: String) { BUTTON("دکمه"), JOYSTICK("جوی‌استیک"), LOOK("چرخش دید"), SWIPE("کشیدن") }
enum class PressMode(val title: String) { HOLD("نگه‌داشتن"), TAP("یک ضربه"), REPEAT("ضربهٔ پشت‌سرهم"), TOGGLE("روشن/خاموش") }
enum class Direction(val title: String, val dx: Int, val dy: Int) {
    UP("بالا", 0, -1), DOWN("پایین", 0, 1), LEFT("چپ", -1, 0), RIGHT("راست", 1, 0)
}

/** What drives a joystick or look pad. [range] is the travel that means full deflection at sensitivity 1. */
enum class Pointer(val title: String, val range: Float) {
    LEFT_PALM("کف دست چپ", 0.16f), RIGHT_PALM("کف دست راست", 0.16f), HEAD("سر", 0.3f)
}

/** An on-screen control. [x], [y] are fractions of the screen; [size] is the radius as a fraction of its short side. */
data class Control(
    val id: String,
    var label: String,
    var type: ControlType,
    var x: Float,
    var y: Float,
    var size: Float,
    var gestureId: String? = null,
    var mode: PressMode = PressMode.HOLD,
    var direction: Direction = Direction.UP,
    var pointer: Pointer = Pointer.LEFT_PALM,
    var sensitivity: Float = 1f,
    var deadZone: Float = 0.25f,
    /** Look pad only: keep turning while the palm is off-centre, instead of following its movement 1:1. */
    var continuous: Boolean = true,
)

/** What a gesture does away from any fixed on-screen button. [needsCursor] ones happen where the cursor is. */
enum class Action(val title: String, val hint: String, val needsCursor: Boolean = false) {
    TOUCH("کلیک و کشیدن", "روی جای نشانگر: کوتاه = کلیک، طولانی = نگه‌داشتن، همراه حرکت = کشیدن", true),
    CLICK("یک کلیک", "یک کلیک روی جای نشانگر", true),
    DOUBLE_CLICK("دوبار کلیک", "دو کلیک پشت‌سرهم روی جای نشانگر", true),
    LONG_PRESS("نگه‌داشتن", "لمس طولانی روی جای نشانگر", true),
    SCROLL("اسکرول با دست", "حرکت را نگه دارید و دست را بالا، پایین یا کنار ببرید", true),
    PAGE_DOWN("پایین رفتن صفحه", "با نگه‌داشتن تکرار می‌شود"),
    PAGE_UP("بالا رفتن صفحه", "با نگه‌داشتن تکرار می‌شود"),
    SWIPE_LEFT("ورق زدن به چپ", "کشیدن انگشت از راست به چپ"),
    SWIPE_RIGHT("ورق زدن به راست", "کشیدن انگشت از چپ به راست"),
    BACK("برگشت", "دکمهٔ برگشت گوشی"),
    HOME("صفحهٔ خانه", "دکمهٔ خانهٔ گوشی"),
    RECENTS("برنامه‌های باز", "فهرست برنامه‌های اخیر"),
    NOTIFICATIONS("اعلان‌ها", "پایین کشیدن نوار اعلان"),
    QUICK_SETTINGS("تنظیمات سریع", "وای‌فای، بلوتوث و..."),
    PLAY_PAUSE("پخش و توقف", "موسیقی یا ویدیوی در حال پخش"),
    VOLUME_UP("زیاد کردن صدا", "با نگه‌داشتن تکرار می‌شود"),
    VOLUME_DOWN("کم کردن صدا", "با نگه‌داشتن تکرار می‌شود"),
    SCREENSHOT("عکس از صفحه", "اندروید ۹ به بالا"),
    LOCK("قفل کردن گوشی", "اندروید ۹ به بالا"),
    RECENTER("تنظیم مرکز نشانگر", "جای فعلی دست، وسط صفحه می‌شود"),
    PAUSE("توقف و ادامهٔ کنترل", "روشن و خاموش کردن لمس‌ها با حرکت"),
}

class Binding(val id: String, var gestureId: String, var action: Action)

data class Cursor(
    var enabled: Boolean = false,
    var pointer: Pointer = Pointer.RIGHT_PALM,
    var speed: Float = 1f,
    /** Click by keeping the cursor still, for use without any hand shape. */
    var dwell: Boolean = false,
)

data class Point(val x: Float, val y: Float)

/**
 * Maps recognised gestures to the fingers that should be on the screen right now.
 * Pure logic: [onFrame] is fed by the camera, [touches] is polled by the touch injector.
 */
class Engine(
    private val controls: List<Control>,
    gestures: List<Gesture>,
    private val cursor: Cursor = Cursor(),
    bindings: List<Binding> = emptyList(),
    private val onAction: (Action) -> Unit = {},
) {
    private class State {
        var wasOn = false
        var toggled = false
        var startedAt = 0L
        var tapUntil = 0L
        var swipeAt = 0L
        var down = false
        var x = 0f
        var y = 0f
        var serial = 0
        var movedAt = 0L
        var lastTick = 0L
        var lastPos: Point? = null
    }

    private class PointerState {
        val fx = OneEuro()
        val fy = OneEuro()
        var pos: Point? = null
        var neutral: Point? = null
        var seenSince = 0L
        var lastSeen = 0L
    }

    private class BindingState(val gestureId: String, val action: Action) {
        var wasOn = false
        var nextAt = 0L
    }

    /** A pre-planned finger movement, in fractions of the screen. */
    private class Script(val start: Long, val end: Long, val from: Point, val to: Point)

    private val recognizer = Recognizer(gestures)
    private val bindings = bindings.map { BindingState(it.gestureId, it.action) }
    private val trail = ArrayDeque<Pair<Long, Point>>()
    private val scripts = ArrayDeque<Script>()
    private var serial = 0
    private var running: Script? = null

    /** Cursor position as a fraction of the screen; null while its hand or head is out of sight. */
    var cursorAt: Point? = null
        private set
    /** 0..1 while waiting for a click by stillness. */
    var dwellProgress = 0f
        private set
    private var dwellFrom: Point? = null
    private var dwellSince = 0L
    private var dwellDone = false

    private var touchFrom: Point? = null // where the finger went down
    private var touchCursor = Point(0f, 0f) // where the cursor was at that moment
    private var dragging = false

    private var scrollFrom: Point? = null
    private var scrollAxis = 0 // 0 lifted, 1 vertical, 2 horizontal
    private var scrollPos = 0f
    private var scrollTick = 0L
    private val states = controls.associate { it.id to State() }
    private val pointers = Pointer.entries.associateWith { PointerState() }
    private var lastFrame = 0L

    val held get() = recognizer.held
    /** Ids of controls pressed at the last [touches] call, for highlighting. */
    var pressed: Set<String> = emptySet()
        private set

    /** Forget the centre positions; each is learnt again after its hand or head is visible for a second. */
    fun calibrate() = pointers.values.forEach { it.neutral = null; it.seenSince = 0 }

    val calibrated get() = (!cursor.enabled || pointers.getValue(cursor.pointer).neutral != null) &&
        controls.filter { it.type == ControlType.JOYSTICK || it.type == ControlType.LOOK }
            .all { pointers.getValue(it.pointer).neutral != null }

    /** [now] is later than the frame's own time by however long recognition took. */
    fun onFrame(f: Frame, now: Long) {
        lastFrame = now
        recognizer.update(f)
        updatePointer(Pointer.LEFT_PALM, f.left?.let { Point(it.ax, it.ay) }, f.time)
        updatePointer(Pointer.RIGHT_PALM, f.right?.let { Point(it.ax, it.ay) }, f.time)
        updatePointer(Pointer.HEAD, f.body?.let { Point(it.feat[0], it.feat[1]) }, f.time)

        updateCursor(now)
        for (b in bindings) updateBinding(b, now)

        for (c in controls) {
            if (c.type != ControlType.BUTTON && c.type != ControlType.SWIPE) continue
            val st = states.getValue(c.id)
            val on = c.gestureId != null && c.gestureId in recognizer.held
            val motion = c.gestureId != null && c.gestureId in recognizer.fired
            if (on && !st.wasOn || motion) {
                st.startedAt = now
                when {
                    c.type == ControlType.SWIPE -> { st.swipeAt = now; st.serial++ }
                    c.mode == PressMode.TOGGLE -> st.toggled = !st.toggled
                    c.mode == PressMode.TAP || motion -> st.tapUntil = now + TAP_MS
                }
            }
            st.wasOn = on
        }
    }

    private fun updateCursor(now: Long) {
        cursorAt = if (!cursor.enabled) null else deflection(cursor.pointer, cursor.speed)?.let {
            Point((0.5f + it.x / 2).coerceIn(0f, 1f), (0.5f + it.y / 2).coerceIn(0f, 1f))
        }
        val at = cursorAt
        if (at == null) {
            trail.clear()
            touchFrom = null
            scrollFrom = null
            dwellFrom = null
            dwellProgress = 0f
            return
        }
        trail.addLast(now to at)
        while (now - trail.first().first > 400) trail.removeFirst()
        if (!cursor.dwell) return
        val from = dwellFrom
        if (from == null || hypot(at.x - from.x, at.y - from.y) > 0.04f || touchFrom != null || scrollFrom != null) {
            dwellFrom = at
            dwellSince = now
            dwellDone = false
        } else if (!dwellDone && now - dwellSince > DWELL_MS) {
            dwellDone = true // once per stop; moving away arms it again
            tap(from, now)
        }
        dwellProgress = if (dwellDone) 0f else ((now - dwellSince).toFloat() / DWELL_MS).coerceIn(0f, 1f)
    }

    /** Closing the hand nudges the palm, so aim at where the cursor was just before the gesture. */
    private fun aim(now: Long): Point? = (trail.lastOrNull { now - it.first >= 150 } ?: trail.firstOrNull())?.second

    private fun updateBinding(b: BindingState, now: Long) {
        val on = b.gestureId in recognizer.held
        val motion = b.gestureId in recognizer.fired
        val began = on && !b.wasOn
        val ended = !on && b.wasOn
        b.wasOn = on
        when (b.action) {
            Action.TOUCH -> when {
                motion -> aim(now)?.let { tap(it, now) }
                began -> aim(now)?.let { touchFrom = it; touchCursor = it; dragging = false; serial++ }
                ended -> touchFrom = null
            }
            Action.SCROLL -> when {
                began -> { scrollFrom = aim(now); scrollAxis = 0 }
                ended -> scrollFrom = null
            }
            Action.CLICK -> if (began || motion) aim(now)?.let { tap(it, now) }
            Action.DOUBLE_CLICK -> if (began || motion) aim(now)?.let { tap(it, now); tap(it, now + 2 * TAP_MS) }
            Action.LONG_PRESS -> if (began || motion) aim(now)?.let { scripts += Script(now, now + 800, it, it) }
            Action.PAGE_DOWN, Action.PAGE_UP, Action.SWIPE_LEFT, Action.SWIPE_RIGHT -> {
                if (began || motion || on && now >= b.nextAt) {
                    b.nextAt = now + 900
                    val x = cursorAt?.x?.coerceIn(0.1f, 0.9f) ?: 0.5f
                    val (from, to) = when (b.action) {
                        Action.PAGE_DOWN -> Point(x, 0.7f) to Point(x, 0.3f)
                        Action.PAGE_UP -> Point(x, 0.3f) to Point(x, 0.7f)
                        Action.SWIPE_LEFT -> Point(0.8f, 0.5f) to Point(0.2f, 0.5f)
                        else -> Point(0.2f, 0.5f) to Point(0.8f, 0.5f)
                    }
                    scripts += Script(now, now + 220, from, to)
                }
            }
            else -> {
                // System actions wait a moment, so passing through a shape does not leave the app.
                if (began) b.nextAt = now + 400
                if (motion || on && now >= b.nextAt) {
                    val repeats = b.action == Action.VOLUME_UP || b.action == Action.VOLUME_DOWN
                    b.nextAt = if (repeats) now + 300 else Long.MAX_VALUE
                    if (b.action == Action.RECENTER) calibrate() else onAction(b.action)
                }
            }
        }
    }

    private fun tap(at: Point, start: Long) { scripts += Script(start, start + TAP_MS, at, at) }

    private fun updatePointer(p: Pointer, raw: Point?, now: Long) {
        val st = pointers.getValue(p)
        if (raw == null) {
            if (now - st.lastSeen > 200) { st.pos = null; st.seenSince = 0 }
            return
        }
        if (st.seenSince == 0L) st.seenSince = now
        st.lastSeen = now
        val pos = Point(st.fx.filter(raw.x, now), st.fy.filter(raw.y, now))
        st.pos = pos
        if (st.neutral == null && now - st.seenSince > 1000) st.neutral = pos
    }

    /** Deflection from centre; 1 is full. Null when the pointer is not visible or not calibrated. */
    private fun deflection(c: Control) = deflection(c.pointer, c.sensitivity)

    private fun deflection(pointer: Pointer, sensitivity: Float): Point? {
        val st = pointers.getValue(pointer)
        val p = st.pos ?: return null
        val n = st.neutral ?: return null
        val r = pointer.range / sensitivity
        return Point((p.x - n.x) / r, (p.y - n.y) / r)
    }

    /** Finger positions in pixels. A changed key means: lift the old finger and put down a new one. */
    fun touches(now: Long, w: Int, h: Int): Map<String, Point> {
        val out = LinkedHashMap<String, Point>()
        // If the camera stalls, let go of everything rather than leaving fingers stuck.
        if (now - lastFrame > 500) {
            states.values.forEach { it.down = false; it.lastPos = null }
            pressed = emptySet()
            scripts.clear()
            touchFrom = null
            scrollFrom = null
            fingerAt = null
            return out
        }
        val on = mutableSetOf<String>()
        for (c in controls) {
            val st = states.getValue(c.id)
            val cx = c.x * w
            val cy = c.y * h
            val r = c.size * min(w, h)
            val p = when (c.type) {
                ControlType.BUTTON -> if (buttonDown(c, st, now)) Point(cx, cy) else null
                ControlType.SWIPE -> swipe(c, st, now, cx, cy, r)
                ControlType.JOYSTICK -> joystick(c, st, cx, cy, r)
                ControlType.LOOK -> look(c, st, now, cx, cy, r)
            } ?: continue
            on += c.id
            out["${c.id}#${st.serial}"] = Point(p.x.coerceIn(0f, w - 1f), p.y.coerceIn(0f, h - 1f))
        }
        pressed = on
        fingerAt = cursorFinger(now, w, h)
        fingerAt?.let {
            out["cursor#$serial"] = Point((it.x * w).coerceIn(0f, w - 1f), (it.y * h).coerceIn(0f, h - 1f))
        }
        return out
    }

    /** Where the cursor's finger touches the screen, as a fraction of it; null when lifted. */
    var fingerAt: Point? = null
        private set

    /** Drops touches planned while control was paused. */
    fun clearPlanned() { scripts.clear(); running = null; fingerAt = null }

    private fun cursorFinger(now: Long, w: Int, h: Int): Point? {
        while (scripts.isNotEmpty() && now > scripts.first().end) scripts.removeFirst()
        val script = scripts.firstOrNull()?.takeIf { now >= it.start }
        if (script !== running) {
            running = script
            if (script != null) serial++
        }
        if (script != null) {
            val f = (now - script.start).toFloat() / (script.end - script.start)
            return Point(script.from.x + (script.to.x - script.from.x) * f, script.from.y + (script.to.y - script.from.y) * f)
        }
        val at = cursorAt ?: return null
        touchFrom?.let { from ->
            val dx = at.x - touchCursor.x
            val dy = at.y - touchCursor.y
            // Small wobble stays a click; a clear move becomes a drag.
            if (!dragging && hypot(dx * w, dy * h) > 0.05f * min(w, h)) dragging = true
            return if (dragging) Point(from.x + dx, from.y + dy) else from
        }
        return scrollFrom?.let { scroll(it, at, now) }
    }

    /** Works like a joystick: the further the hand is from where it started, the faster the page moves. */
    private fun scroll(from: Point, at: Point, now: Long): Point? {
        val dt = ((now - scrollTick) / 1000f).coerceIn(0f, 0.1f)
        scrollTick = now
        val dx = at.x - from.x
        val dy = at.y - from.y
        val axis = if (abs(dy) >= abs(dx)) 1 else 2
        val d = if (axis == 1) dy else dx
        if (abs(d) < 0.08f) {
            scrollAxis = 0
            return null
        }
        // Hand down shows what is further down, so the finger goes up.
        val step = -(d - if (d > 0) 0.08f else -0.08f) * SCROLL_SPEED * dt
        if (axis != scrollAxis || scrollPos + step !in 0.2f..0.8f) {
            scrollAxis = axis
            scrollPos = if (d > 0) 0.8f else 0.2f
            serial++
        } else scrollPos += step
        return if (axis == 1) Point(from.x, scrollPos) else Point(scrollPos, from.y)
    }

    private fun buttonDown(c: Control, st: State, now: Long) = now < st.tapUntil || when (c.mode) {
        PressMode.HOLD -> st.wasOn
        PressMode.TAP -> false
        PressMode.REPEAT -> st.wasOn && (now - st.startedAt) % (2 * TAP_MS) < TAP_MS
        PressMode.TOGGLE -> st.toggled
    }

    private fun swipe(c: Control, st: State, now: Long, cx: Float, cy: Float, r: Float): Point? {
        val f = (now - st.swipeAt) / SWIPE_MS
        if (st.swipeAt == 0L || f > 1.2f) return null
        val d = 2 * r * min(f, 1f)
        return Point(cx + c.direction.dx * d, cy + c.direction.dy * d)
    }

    private fun joystick(c: Control, st: State, cx: Float, cy: Float, r: Float): Point? {
        val v = deflection(c)
        val mag = v?.let { hypot(it.x, it.y) } ?: 0f
        // Letting go slightly later than pressing stops flicker at the edge of the dead zone.
        if (v == null || mag < if (st.down) c.deadZone * 0.8f else c.deadZone) {
            st.down = false
            return null
        }
        if (!st.down) {
            st.down = true
            st.serial++
            return Point(cx, cy) // games need the finger to land on the stick before it moves
        }
        val out = min(1f, mag) * r / mag
        return Point(cx + v.x * out, cy + v.y * out)
    }

    private fun look(c: Control, st: State, now: Long, cx: Float, cy: Float, r: Float): Point? {
        val dt = ((now - st.lastTick) / 1000f).coerceIn(0f, 0.1f)
        st.lastTick = now
        val v = deflection(c)
        var mx = 0f
        var my = 0f
        if (v != null) {
            if (c.continuous) {
                val mag = hypot(v.x, v.y)
                if (mag > c.deadZone) {
                    val m = min(1.5f, mag - c.deadZone)
                    val speed = r * LOOK_SPEED * m * (0.4f + m) / mag
                    mx = v.x * speed * dt
                    my = v.y * speed * dt
                }
            } else {
                st.lastPos?.let { mx = (v.x - it.x) * r; my = (v.y - it.y) * r }
            }
        }
        st.lastPos = v
        if (hypot(mx, my) > 0.3f) st.movedAt = now
        if (v == null || now - st.movedAt > 250) {
            st.down = false
            return null
        }
        if (!st.down || hypot(st.x + mx - cx, st.y + my - cy) > r) {
            // Start of a drag, or the finger ran out of pad: lift and continue from the middle.
            st.down = true
            st.serial++
            st.x = cx
            st.y = cy
        } else {
            st.x += mx
            st.y += my
        }
        return Point(st.x, st.y)
    }

    companion object {
        const val TAP_MS = 80L
        private const val DWELL_MS = 1200L
        private const val SCROLL_SPEED = 5f
        private const val SWIPE_MS = 200f
        private const val LOOK_SPEED = 6f
    }
}
