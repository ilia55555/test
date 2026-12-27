package com.motioncontrol.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

class Profile(val id: String, var name: String, val controls: MutableList<Control>)

/** Everything the user configures, kept in one JSON preference. Main thread only. */
object Store {
    val gestures = mutableListOf<Gesture>()
    val profiles = mutableListOf<Profile>()
    var activeId = ""
    var swapHands = false
    var useGpu = true
    var showControls = true
    private var loaded = false

    val active get() = profiles.first { it.id == activeId }

    fun newId() = UUID.randomUUID().toString()

    fun gestureTitle(id: String?): String = when {
        id == null -> "انتخاب نشده"
        else -> BuiltIn.title(id) ?: gestures.find { it.id == id }?.let { "${it.name} - ${it.side.title}" } ?: "حذف شده"
    }

    private fun prefs(c: Context) = c.applicationContext.getSharedPreferences("store", Context.MODE_PRIVATE)

    fun load(c: Context) {
        if (loaded) return
        loaded = true
        gestures.clear()
        profiles.clear()
        prefs(c).getString("data", null)?.let { fromJson(JSONObject(it)) }
        if (profiles.isEmpty()) {
            profiles += shooterPreset()
            profiles += Profile(newId(), "خالی", mutableListOf())
        }
        if (profiles.none { it.id == activeId }) activeId = profiles[0].id
    }

    fun save(c: Context) = prefs(c).edit().putString("data", toJson().toString()).apply()

    fun deleteGesture(g: Gesture) {
        gestures.remove(g)
        profiles.flatMap { it.controls }.filter { it.gestureId == g.id }.forEach { it.gestureId = null }
    }

    /** Starting point for landscape shooters such as COD Mobile; positions are meant to be dragged into place. */
    fun shooterPreset(): Profile {
        fun button(label: String, x: Float, y: Float, g: String, mode: PressMode = PressMode.HOLD) =
            Control(newId(), label, ControlType.BUTTON, x, y, 0.08f, g, mode)
        return Profile(
            newId(), "بازی تیراندازی", mutableListOf(
                Control(newId(), "حرکت", ControlType.JOYSTICK, 0.16f, 0.70f, 0.16f, pointer = Pointer.LEFT_PALM),
                Control(newId(), "دید", ControlType.LOOK, 0.62f, 0.45f, 0.22f, pointer = Pointer.RIGHT_PALM),
                button("شلیک", 0.86f, 0.66f, BuiltIn.FIST.id(Side.RIGHT)),
                button("نشانه", 0.93f, 0.45f, BuiltIn.VICTORY.id(Side.RIGHT), PressMode.TAP),
                button("پرش", 0.94f, 0.72f, BuiltIn.THUMB.id(Side.RIGHT), PressMode.TAP),
                button("نشستن", 0.86f, 0.90f, BuiltIn.FIST.id(Side.LEFT), PressMode.TAP),
                button("خشاب", 0.74f, 0.90f, BuiltIn.VICTORY.id(Side.LEFT), PressMode.TAP),
            )
        )
    }

    fun toJson(): JSONObject = JSONObject()
        .put("activeId", activeId).put("swapHands", swapHands).put("useGpu", useGpu).put("showControls", showControls)
        .put("gestures", JSONArray(gestures.map { g ->
            JSONObject().put("id", g.id).put("name", g.name).put("side", g.side.name).put("motion", g.isMotion)
                .put("data", JSONArray(g.data.map { it.toDouble() })).put("visible", JSONArray(g.visible.toList()))
                .put("duration", g.durationMs).put("tolerance", g.tolerance.toDouble())
        }))
        .put("profiles", JSONArray(profiles.map { p ->
            JSONObject().put("id", p.id).put("name", p.name).put("controls", JSONArray(p.controls.map { c ->
                JSONObject().put("id", c.id).put("label", c.label).put("type", c.type.name)
                    .put("x", c.x.toDouble()).put("y", c.y.toDouble()).put("size", c.size.toDouble())
                    .putOpt("gesture", c.gestureId).put("mode", c.mode.name).put("direction", c.direction.name)
                    .put("pointer", c.pointer.name).put("sensitivity", c.sensitivity.toDouble())
                    .put("deadZone", c.deadZone.toDouble()).put("continuous", c.continuous)
            }))
        }))

    fun fromJson(o: JSONObject) {
        activeId = o.getString("activeId")
        swapHands = o.getBoolean("swapHands")
        useGpu = o.getBoolean("useGpu")
        showControls = o.getBoolean("showControls")
        gestures.clear()
        profiles.clear()
        o.getJSONArray("gestures").objects().mapTo(gestures) { g ->
            val d = g.getJSONArray("data")
            val v = g.getJSONArray("visible")
            Gesture(
                g.getString("id"), g.getString("name"), Side.valueOf(g.getString("side")), g.getBoolean("motion"),
                FloatArray(d.length()) { d.getDouble(it).toFloat() }, BooleanArray(v.length()) { v.getBoolean(it) },
                g.getLong("duration"), g.getDouble("tolerance").toFloat(),
            )
        }
        o.getJSONArray("profiles").objects().mapTo(profiles) { p ->
            Profile(p.getString("id"), p.getString("name"), p.getJSONArray("controls").objects().map { c ->
                fun f(k: String) = c.getDouble(k).toFloat()
                Control(
                    c.getString("id"), c.getString("label"), ControlType.valueOf(c.getString("type")), f("x"), f("y"), f("size"),
                    if (c.has("gesture")) c.getString("gesture") else null, PressMode.valueOf(c.getString("mode")),
                    Direction.valueOf(c.getString("direction")), Pointer.valueOf(c.getString("pointer")),
                    f("sensitivity"), f("deadZone"), c.getBoolean("continuous"),
                )
            }.toMutableList())
        }
    }

    private fun JSONArray.objects() = (0 until length()).map { getJSONObject(it) }
}
