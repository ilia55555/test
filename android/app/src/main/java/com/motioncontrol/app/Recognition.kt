package com.motioncontrol.app

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sqrt

enum class Side(val title: String) { LEFT("دست چپ"), RIGHT("دست راست"), BOTH("هر دو دست"), BODY("کل بدن") }

/**
 * One tracked hand or body in one camera frame.
 * [pts] is x,y,z per landmark, all in units of image height, in the mirrored (selfie) image.
 */
class Track private constructor(
    val pts: FloatArray,
    val visible: BooleanArray,
    val feat: FloatArray,
    val ax: Float,
    val ay: Float,
    val scale: Float,
) {
    companion object {
        /** Nose, shoulders, elbows, wrists, hips, knees, ankles. */
        val BODY_POINTS = intArrayOf(0, 11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28)
        private val PALM = intArrayOf(0, 5, 9, 13, 17)

        fun hand(p: FloatArray): Track {
            // Knuckle width backs up palm length, which collapses when the hand tilts at the camera.
            val scale = max(max(d2(p, 0, 9), d2(p, 5, 17) * 1.3f), 0.01f)
            val ax = PALM.map { p[it * 3] }.average().toFloat()
            val ay = PALM.map { p[it * 3 + 1] }.average().toFloat()
            val feat = FloatArray(p.size) {
                val axis = it % 3
                (p[it] - p[axis]) / scale * if (axis == 2) 0.5f else 1f
            }
            return Track(p, BooleanArray(21) { true }, feat, ax, ay, scale)
        }

        /** Both hands as one track: left hand's landmarks first, then the right's. */
        fun both(l: Track, r: Track) = Track(
            l.pts + r.pts, l.visible + r.visible, l.feat + r.feat,
            (l.ax + r.ax) / 2, (l.ay + r.ay) / 2, (l.scale + r.scale) / 2,
        )

        fun body(p: FloatArray, visibility: FloatArray): Track {
            val scale = max(d2(p, 11, 12), 0.02f)
            val cx = (p[33] + p[36]) / 2
            val cy = (p[34] + p[37]) / 2
            val cz = (p[35] + p[38]) / 2
            val feat = FloatArray(BODY_POINTS.size * 3)
            BODY_POINTS.forEachIndexed { i, j ->
                feat[i * 3] = (p[j * 3] - cx) / scale
                feat[i * 3 + 1] = (p[j * 3 + 1] - cy) / scale
                feat[i * 3 + 2] = (p[j * 3 + 2] - cz) / scale * 0.2f
            }
            return Track(p, BooleanArray(BODY_POINTS.size) { visibility[BODY_POINTS[it]] > 0.5f }, feat, cx, cy, scale)
        }

        private fun d2(p: FloatArray, a: Int, b: Int) = hypot(p[a * 3] - p[b * 3], p[a * 3 + 1] - p[b * 3 + 1])
    }
}

class Frame(val time: Long, val left: Track?, val right: Track?, val body: Track?) {
    private val both by lazy { if (left != null && right != null) Track.both(left, right) else null }

    operator fun get(side: Side) = when (side) {
        Side.LEFT -> left
        Side.RIGHT -> right
        Side.BOTH -> both
        Side.BODY -> body
    }
}

/**
 * A user-recorded gesture. A static pose holds one feature vector in [data]; a motion holds
 * [Motion.STEPS] rows of (anchor dx, anchor dy, features...).
 */
class Gesture(
    val id: String,
    var name: String,
    val side: Side,
    val isMotion: Boolean,
    val data: FloatArray,
    val visible: BooleanArray,
    val durationMs: Long,
    var tolerance: Float,
)

/** Mean distance between two feature vectors over the landmarks in [mask]. */
fun featureDistance(a: FloatArray, ao: Int, b: FloatArray, bo: Int, mask: BooleanArray): Float {
    var sum = 0f
    var n = 0
    for (i in mask.indices) {
        if (!mask[i]) continue
        val x = a[ao + i * 3] - b[bo + i * 3]
        val y = a[ao + i * 3 + 1] - b[bo + i * 3 + 1]
        val z = a[ao + i * 3 + 2] - b[bo + i * 3 + 2]
        sum += sqrt(x * x + y * y + z * z)
        n++
    }
    return if (n == 0) Float.MAX_VALUE else sum / n
}

object Pose {
    fun defaultTolerance(side: Side) = if (side == Side.BODY) 0.35f else 0.28f

    /** Averages the recorded frames; null when the target was not seen for long enough. */
    fun record(name: String, side: Side, tracks: List<Track>, id: String): Gesture? {
        if (tracks.size < 5) return null
        val data = FloatArray(tracks[0].feat.size) { i -> tracks.map { it.feat[i] }.average().toFloat() }
        val mask = BooleanArray(tracks[0].visible.size) { i -> tracks.count { it.visible[i] } > tracks.size * 0.7 }
        if (mask.count { it } < 4) return null
        return Gesture(id, name, side, false, data, mask, 0, defaultTolerance(side))
    }

    fun distance(g: Gesture, t: Track): Float {
        for (i in g.visible.indices) if (g.visible[i] && !t.visible[i]) return Float.MAX_VALUE
        return featureDistance(g.data, 0, t.feat, 0, g.visible)
    }
}

object Motion {
    const val STEPS = 16
    const val DEFAULT_TOLERANCE = 0.3f
    private const val MIN_AMPLITUDE = 0.6f
    private const val MAX_GAP_MS = 400

    fun record(name: String, side: Side, samples: List<Pair<Long, Track>>, id: String): Gesture? {
        val s = trim(samples)
        if (s.size < 5) return null
        val data = resample(s, s.first().first, s.last().first) ?: return null
        val mask = BooleanArray(s[0].second.visible.size) { i -> s.count { it.second.visible[i] } > s.size * 0.6 }
        if (amplitude(data, mask) < MIN_AMPLITUDE) return null
        return Gesture(id, name, side, true, data, mask, s.last().first - s.first().first, DEFAULT_TOLERANCE)
    }

    /** 0 is identical; standing still scores about 0.5 against any motion. */
    fun score(g: Gesture, samples: List<Pair<Long, Track>>): Float {
        if (samples.isEmpty()) return Float.MAX_VALUE
        val amp = amplitude(g.data, g.visible)
        val end = samples.last().first
        var best = Float.MAX_VALUE
        for (speed in floatArrayOf(0.7f, 1f, 1.35f)) {
            val start = end - (g.durationMs * speed).toLong()
            if (samples.first().first > start) continue
            val live = resample(samples, start, end) ?: continue
            if (amplitude(live, g.visible) < amp * 0.6f) continue
            val row = live.size / STEPS
            var err = 0f
            for (i in 0 until STEPS) {
                val o = i * row
                err += hypot(g.data[o] - live[o], g.data[o + 1] - live[o + 1]) +
                    featureDistance(g.data, o + 2, live, o + 2, g.visible)
            }
            best = minOf(best, err / STEPS / amp)
        }
        return best
    }

    /** Furthest the motion gets from its first step. */
    private fun amplitude(d: FloatArray, mask: BooleanArray): Float {
        val row = d.size / STEPS
        return (0 until STEPS).maxOf {
            hypot(d[it * row], d[it * row + 1]) + featureDistance(d, it * row + 2, d, 2, mask)
        }
    }

    /** Cuts the stillness before and after the movement. */
    private fun trim(s: List<Pair<Long, Track>>): List<Pair<Long, Track>> {
        if (s.size < 5) return s
        val speed = s.zipWithNext { a, b ->
            val dt = max(1L, b.first - a.first)
            (hypot(b.second.ax - a.second.ax, b.second.ay - a.second.ay) / a.second.scale +
                featureDistance(a.second.feat, 0, b.second.feat, 0, BooleanArray(a.second.visible.size) { true })) / dt
        }
        val limit = speed.max() * 0.2f
        val from = max(0, speed.indexOfFirst { it >= limit } - 1)
        val to = minOf(s.size - 1, speed.indexOfLast { it >= limit } + 2)
        return s.subList(from, to + 1)
    }

    private fun resample(s: List<Pair<Long, Track>>, start: Long, end: Long): FloatArray? {
        if (end <= start) return null
        val n = s[0].second.feat.size
        val out = FloatArray(STEPS * (n + 2))
        var i = s.indexOfLast { it.first <= start }
        if (i < 0) return null
        var x0 = 0f
        var y0 = 0f
        var scale = 1f
        for (k in 0 until STEPS) {
            val t = start + (end - start) * k / (STEPS - 1)
            while (i < s.size - 2 && s[i + 1].first < t) i++
            val a = s[i]
            val b = s[minOf(i + 1, s.size - 1)]
            if (b.first - a.first > MAX_GAP_MS) return null
            val f = if (b.first == a.first) 0f else ((t - a.first).toFloat() / (b.first - a.first)).coerceIn(0f, 1f)
            val x = a.second.ax + (b.second.ax - a.second.ax) * f
            val y = a.second.ay + (b.second.ay - a.second.ay) * f
            if (k == 0) { x0 = x; y0 = y; scale = a.second.scale }
            val o = k * (n + 2)
            out[o] = (x - x0) / scale
            out[o + 1] = (y - y0) / scale
            for (j in 0 until n) out[o + 2 + j] = a.second.feat[j] + (b.second.feat[j] - a.second.feat[j]) * f
        }
        return out
    }
}

/** Hand shapes that work without recording anything. */
enum class BuiltIn(val title: String) {
    PINCH("نیشگون (شست و اشاره)"),
    FIST("مشت"),
    POINT("انگشت اشاره"),
    VICTORY("دو انگشت (V)"),
    THREE("سه انگشت"),
    THUMB("شست بالا"),
    OPEN("کف دست باز");

    fun id(side: Side) = "builtin:$side:$name"

    companion object {
        fun detect(t: Track): BuiltIn? {
            val p = t.feat
            fun d(a: Int, b: Int) = hypot(p[a * 3] - p[b * 3], p[a * 3 + 1] - p[b * 3 + 1])
            fun open(tip: Int) = d(tip, 0) > d(tip - 2, 0) * 1.1f
            val index = open(8)
            val middle = open(12)
            val ring = open(16)
            val pinky = open(20)
            val thumb = d(4, 5) > 0.65f && d(4, 17) > d(3, 17)
            return when {
                d(4, 8) < 0.28f && (middle || ring || pinky) -> PINCH
                index && middle && ring && pinky -> OPEN
                index && middle && ring -> THREE
                index && middle && !pinky -> VICTORY
                index && !middle && !ring && !pinky -> POINT
                !index && !middle && !ring && !pinky ->
                    if (thumb && p[4 * 3 + 1] < p[5 * 3 + 1] - 0.4f) THUMB else FIST
                else -> null
            }
        }

        fun title(id: String): String? {
            val parts = id.split(":")
            if (parts.size != 3 || parts[0] != "builtin") return null
            return "${valueOf(parts[2]).title} - ${Side.valueOf(parts[1]).title}"
        }
    }
}

/** Turns frames into currently held poses ([held]) and motions completed in the latest frame ([fired]). */
class Recognizer(private val gestures: List<Gesture>) {
    private class State {
        var current: String? = null
        var pending: String? = null
        var count = 0
        val history = ArrayDeque<Pair<Long, Track>>()
        var mutedUntil = 0L
    }

    private val states = Side.entries.associateWith { State() }
    var held: Set<String> = emptySet()
        private set
    var fired: Set<String> = emptySet()
        private set

    fun update(frame: Frame) {
        val firedNow = mutableSetOf<String>()
        for ((side, st) in states) {
            val track = frame[side]
            val candidate = track?.let { bestPose(side, it, st.current) }
            if (candidate == st.current) {
                st.count = 0
            } else {
                st.count = if (candidate == st.pending) st.count + 1 else 1
                st.pending = candidate
                // A pose survives brief tracking dropouts longer than it takes to switch poses.
                if (st.count >= if (track == null) 5 else 2) {
                    st.current = candidate
                    st.count = 0
                }
            }
            if (track != null) {
                st.history.addLast(frame.time to track)
                bestMotion(side, st, frame.time)?.let {
                    firedNow += it
                    st.mutedUntil = frame.time + 500
                    st.history.clear()
                }
            }
            while (st.history.isNotEmpty() && frame.time - st.history.first().first > 5000) st.history.removeFirst()
        }
        held = states.values.mapNotNull { it.current }.toSet()
        fired = firedNow
    }

    private fun bestPose(side: Side, t: Track, current: String?): String? {
        val best = gestures.filter { it.side == side && !it.isMotion }
            .map { it to Pose.distance(it, t) / (it.tolerance * if (it.id == current) 1.2f else 1f) }
            .filter { it.second < 1f }
            .minByOrNull { it.second }
        if (best != null) return best.first.id
        return if (side == Side.LEFT || side == Side.RIGHT) BuiltIn.detect(t)?.id(side) else null
    }

    private fun bestMotion(side: Side, st: State, now: Long): String? {
        if (now < st.mutedUntil) return null
        val samples = st.history.toList()
        return gestures.filter { it.side == side && it.isMotion }
            .map { it to Motion.score(it, samples) / it.tolerance }
            .filter { it.second < 1f }
            .minByOrNull { it.second }?.first?.id
    }
}

/** 1€ filter: steady when still, responsive when moving. */
class OneEuro(private val minCutoff: Float = 1.5f, private val beta: Float = 6f) {
    private var x = Float.NaN
    private var dx = 0f
    private var last = 0L

    fun filter(v: Float, now: Long): Float {
        if (x.isNaN() || now - last > 500) {
            x = v; dx = 0f; last = now
            return v
        }
        val dt = max(0.001f, (now - last) / 1000f)
        last = now
        dx += alpha(1f, dt) * ((v - x) / dt - dx)
        x += alpha(minCutoff + beta * abs(dx), dt) * (v - x)
        return x
    }

    private fun alpha(cutoff: Float, dt: Float): Float {
        val r = 2 * Math.PI.toFloat() * cutoff * dt
        return r / (r + 1)
    }
}
