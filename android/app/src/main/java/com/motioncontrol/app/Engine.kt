package com.motioncontrol.app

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

data class Point(val x: Float, val y: Float)

/**
 * Maps recognised gestures to the fingers that should be on the screen right now.
 * Pure logic: [onFrame] is fed by the camera, [touches] is polled by the touch injector.
 */
class Engine(private val controls: List<Control>, gestures: List<Gesture>) {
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

    private val recognizer = Recognizer(gestures)
    private val states = controls.associate { it.id to State() }
    private val pointers = Pointer.entries.associateWith { PointerState() }
    private var lastFrame = 0L

    val held get() = recognizer.held
    /** Ids of controls pressed at the last [touches] call, for highlighting. */
    var pressed: Set<String> = emptySet()
        private set

    /** Forget the centre positions; each is learnt again after its hand or head is visible for a second. */
    fun calibrate() = pointers.values.forEach { it.neutral = null; it.seenSince = 0 }

    val calibrated get() = controls.filter { it.type == ControlType.JOYSTICK || it.type == ControlType.LOOK }
        .all { pointers.getValue(it.pointer).neutral != null }

    fun onFrame(f: Frame) {
        lastFrame = f.time
        recognizer.update(f)
        updatePointer(Pointer.LEFT_PALM, f.left?.let { Point(it.ax, it.ay) }, f.time)
        updatePointer(Pointer.RIGHT_PALM, f.right?.let { Point(it.ax, it.ay) }, f.time)
        updatePointer(Pointer.HEAD, f.body?.let { Point(it.feat[0], it.feat[1]) }, f.time)

        for (c in controls) {
            if (c.type != ControlType.BUTTON && c.type != ControlType.SWIPE) continue
            val st = states.getValue(c.id)
            val on = c.gestureId != null && c.gestureId in recognizer.held
            val motion = c.gestureId != null && c.gestureId in recognizer.fired
            if (on && !st.wasOn || motion) {
                st.startedAt = f.time
                when {
                    c.type == ControlType.SWIPE -> { st.swipeAt = f.time; st.serial++ }
                    c.mode == PressMode.TOGGLE -> st.toggled = !st.toggled
                    c.mode == PressMode.TAP || motion -> st.tapUntil = f.time + TAP_MS
                }
            }
            st.wasOn = on
        }
    }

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
    private fun deflection(c: Control): Point? {
        val st = pointers.getValue(c.pointer)
        val p = st.pos ?: return null
        val n = st.neutral ?: return null
        val r = c.pointer.range / c.sensitivity
        return Point((p.x - n.x) / r, (p.y - n.y) / r)
    }

    /** Finger positions in pixels. A changed key means: lift the old finger and put down a new one. */
    fun touches(now: Long, w: Int, h: Int): Map<String, Point> {
        val out = LinkedHashMap<String, Point>()
        // If the camera stalls, let go of everything rather than leaving fingers stuck.
        if (now - lastFrame > 500) {
            states.values.forEach { it.down = false; it.lastPos = null }
            pressed = emptySet()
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
        return out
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
        private const val SWIPE_MS = 200f
        private const val LOOK_SPEED = 6f
    }
}
