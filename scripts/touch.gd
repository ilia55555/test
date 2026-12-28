class_name Touch
extends Control
## On-screen stick and buttons, true multi-touch.
signal tap(what: String)
var used := false
var stick := Vector2.ZERO
var stick_id := -1; var base := Vector2.ZERO
var held := {} ## finger -> button
var font: Font

func buttons() -> Dictionary: # name: [centre, radius, label]
	var w := size.x; var h := size.y
	return {gun = [Vector2(w - 92, h - 100), 58, "GUN"], msl = [Vector2(w - 218, h - 76), 46, "MSL"], flr = [Vector2(w - 196, h - 184), 40, "FLR"], tgt = [Vector2(w - 84, h - 216), 36, "TGT"], wpn = [Vector2(w - 312, h - 58), 34, "WPN"],
		up = [Vector2(w - 60, h * .40), 40, "▲ AB"], dn = [Vector2(w - 152, h * .44), 34, "▼"], pause = [Vector2(w - 44, 44), 28, "II"], view = [Vector2(w - 112, 44), 26, "CAM"]}

func _ready() -> void: set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; used = OS.has_feature("mobile"); font = load("res://fonts/Vazirmatn-Bold.ttf")
func down(n: String) -> bool: return held.values().has(n)
func reset() -> void: held.clear(); stick = Vector2.ZERO; stick_id = -1; queue_redraw()

func _input(ev: InputEvent) -> void:
	if not visible and not (ev is InputEventScreenTouch and not used): return
	if ev is InputEventScreenTouch:
		used = true; var p: Vector2 = ev.position
		if not is_visible_in_tree(): return
		if ev.pressed:
			var b := buttons()
			for k in b: if p.distance_to(b[k][0]) < b[k][1] * 1.15: held[ev.index] = k; tap.emit(k); queue_redraw(); return
			if p.x < size.x * .5 and stick_id < 0: stick_id = ev.index; base = p; stick = Vector2.ZERO
		else:
			held.erase(ev.index)
			if ev.index == stick_id: stick_id = -1; stick = Vector2.ZERO
		queue_redraw()
	elif ev is InputEventScreenDrag and ev.index == stick_id: stick = ((ev.position - base) / 74.0).limit_length(1); queue_redraw()

func _draw() -> void:
	var b := buttons(); var c := base if stick_id >= 0 else Vector2(150, size.y - 140)
	draw_circle(c, 74, Color(.8, 1, .9, .08)); draw_arc(c, 74, 0, TAU, 48, Color(.8, 1, .9, .4), 2, true); draw_circle(c + stick * 74, 30, Color(.85, 1, .92, .38))
	for k in b:
		var on := down(k); var col := Color(1, .45, .35) if k in ["gun", "msl"] else Color(.7, 1, .85); draw_circle(b[k][0], b[k][1], Color(col, .35 if on else .12)); draw_arc(b[k][0], b[k][1], 0, TAU, 40, Color(col, .7), 2, true)
		var f := 15; var tw := font.get_string_size(b[k][2], HORIZONTAL_ALIGNMENT_LEFT, -1, f).x; draw_string(font, b[k][0] + Vector2(-tw / 2, 5), b[k][2], HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color(1, 1, 1, .9))
