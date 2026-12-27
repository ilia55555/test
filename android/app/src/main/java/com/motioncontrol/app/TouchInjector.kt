package com.motioncontrol.app

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.accessibilityservice.GestureDescription.StrokeDescription
import android.graphics.Path
import android.os.Handler
import android.os.Looper
import kotlin.math.roundToInt

/**
 * Keeps several virtual fingers on the screen at once.
 *
 * Android runs one injected gesture at a time, so each dispatch is a short slice that carries
 * every finger, and the next slice continues it. The system rejects a slice unless its first
 * instant holds exactly the fingers left down by the previous one, at exactly the same
 * coordinates. Hence whole-pixel positions, and new fingers landing 1 ms after the start.
 */
class TouchInjector(
    private val service: AccessibilityService,
    private val touches: () -> Map<String, Point>,
) {
    private class Finger(val stroke: StrokeDescription, val x: Int, val y: Int)

    private val handler = Handler(Looper.getMainLooper())
    private val pump = Runnable { pump() }
    private var fingers = LinkedHashMap<String, Finger>()
    private var inFlight = false
    private var running = false

    fun start() {
        if (running) return
        running = true
        schedule(0)
    }

    /** Lifts all fingers. */
    fun stop() {
        running = false
        schedule(0)
    }

    private fun schedule(delay: Long) {
        handler.removeCallbacks(pump)
        handler.postDelayed(pump, delay)
    }

    private fun pump() {
        if (inFlight) return // the callback carries on
        val wanted = if (running) touches() else emptyMap()
        val slice = buildSlice(wanted)
        if (slice == null) {
            if (running) schedule(IDLE_MS)
            return
        }
        inFlight = true
        val accepted = service.dispatchGesture(slice, object : AccessibilityService.GestureResultCallback() {
            override fun onCompleted(g: GestureDescription?) {
                inFlight = false
                schedule(0)
            }

            override fun onCancelled(g: GestureDescription?) = lost()
        }, handler)
        if (!accepted) lost()
    }

    /** A real touch cancels injected ones; the system has lifted our fingers, so put them down afresh. */
    private fun lost() {
        inFlight = false
        fingers.clear()
        if (running) schedule(RETRY_MS)
    }

    private fun buildSlice(wanted: Map<String, Point>): GestureDescription? {
        val target = wanted.mapValues { it.value.x.roundToInt() to it.value.y.roundToInt() }
        val changed = target.keys != fingers.keys || fingers.any { (k, f) -> target[k] != (f.x to f.y) }
        if (!changed) return null

        val builder = GestureDescription.Builder()
        val next = LinkedHashMap<String, Finger>()
        for ((key, f) in fingers) {
            val to = target[key]
            val path = Path().apply { moveTo(f.x.toFloat(), f.y.toFloat()) }
            if (to == null) {
                builder.addStroke(f.stroke.continueStroke(path, 0, 1, false))
            } else {
                if (to != (f.x to f.y)) path.lineTo(to.first.toFloat(), to.second.toFloat())
                val stroke = f.stroke.continueStroke(path, 0, SLICE_MS, true)
                builder.addStroke(stroke)
                next[key] = Finger(stroke, to.first, to.second)
            }
        }
        val start = if (fingers.isEmpty()) 0L else 1L
        for ((key, to) in target) {
            if (key in fingers || next.size >= MAX_FINGERS) continue
            val path = Path().apply { moveTo(to.first.toFloat(), to.second.toFloat()) }
            val stroke = StrokeDescription(path, start, SLICE_MS - start, true)
            builder.addStroke(stroke)
            next[key] = Finger(stroke, to.first, to.second)
        }
        fingers = next
        return builder.build()
    }

    private companion object {
        const val SLICE_MS = 20L
        const val IDLE_MS = 10L
        const val RETRY_MS = 60L
        const val MAX_FINGERS = 9
    }
}
