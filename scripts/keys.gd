class_name Keys
## Every control of the game: names, defaults, changing them, saving them and drawing them for the device in use.
## A binding is a short text: k:<physical key>, m:<mouse button>, b:<pad button>, a:<pad axis>:<-1|1>

const GROUPS := ["حرکت", "نبرد", "نمایش و بازی"]
const LIST := [ # id, name, group, [first key, second key, controller]
	["forward", "جلو", 0, ["k:87", "k:4194320", "a:1:-1"]], ["backward", "عقب", 0, ["k:83", "k:4194322", "a:1:1"]], ["left", "چپ", 0, ["k:65", "k:4194319", "a:0:-1"]], ["right", "راست", 0, ["k:68", "k:4194321", "a:0:1"]],
	["sprint", "دویدن", 0, ["k:4194325", "", "b:7"]], ["jump", "پرش", 0, ["k:32", "", "b:0"]], ["crouch", "نشستن", 0, ["k:67", "k:4194326", "b:1"]], ["lean_left", "خم شدن به چپ", 0, ["k:81", "", "b:9"]], ["lean_right", "خم شدن به راست", 0, ["k:69", "", "b:10"]],
	["fire", "شلیک", 1, ["m:1", "", "a:5:1"]], ["aim", "هدف‌گیری", 1, ["m:2", "", "a:4:1"]], ["reload", "تعویض خشاب", 1, ["k:82", "", "b:2"]], ["swap", "سلاح بعدی", 1, ["m:5", "k:4194306", "b:3"]], ["swap_back", "سلاح قبلی", 1, ["m:4", "", ""]], ["weapon1", "سلاح اصلی", 1, ["k:49", "", ""]], ["weapon2", "سلاح کمری", 1, ["k:50", "", ""]],
	["suppressor", "بستن و باز کردن صداخفه‌کن", 1, ["k:84", "", "b:12"]], ["inspect", "وارسی سلاح", 1, ["k:86", "", "b:14"]], ["light", "چراغ‌قوه", 1, ["k:76", "", "b:13"]],
	["use", "برداشتن و استفاده", 2, ["k:70", "", "b:11"]], ["hud", "نمایش یا مخفی‌کردن HUD", 2, ["k:72", "", "b:4"]], ["screen", "تمام‌صفحه یا پنجره", 2, ["k:4194342", "", ""]], ["pause", "توقف", 2, ["k:80", "", "b:6"]],
]
const XBOX := ["A", "B", "X", "Y", "VIEW", "XBOX", "MENU", "L3", "R3", "LB", "RB", "D-UP", "D-DOWN", "D-LEFT", "D-RIGHT"]
const PS := ["CROSS", "CIRCLE", "SQUARE", "TRIANGLE", "SHARE", "PS", "OPTIONS", "L3", "R3", "L1", "R1", "D-UP", "D-DOWN", "D-LEFT", "D-RIGHT"]
const TINT := {"A": Color("7ddc6a"), "B": Color("ff6b5e"), "X": Color("63b0ff"), "Y": Color("ffd257"), "CROSS": Color("8fb4ff"), "CIRCLE": Color("ff7a75"), "SQUARE": Color("ec9ae0"), "TRIANGLE": Color("63dcb8")}

static var map := {} ## id -> [first, second, controller]
static var pad := false ## the controller was used last
static var pad_id := 0

static func defaults() -> void:
	for a in LIST: map[a[0]] = a[3].duplicate()

static func event(c: String) -> InputEvent:
	var p := c.split(":")
	match p[0]:
		"k": var e := InputEventKey.new(); e.physical_keycode = int(p[1]) as Key; return e
		"m": var e := InputEventMouseButton.new(); e.button_index = int(p[1]) as MouseButton; return e
		"b": var e := InputEventJoypadButton.new(); e.button_index = int(p[1]) as JoyButton; e.device = -1; return e
		"a": var e := InputEventJoypadMotion.new(); e.axis = int(p[1]) as JoyAxis; e.axis_value = int(p[2]); e.device = -1; return e
	return null

static func code(e: InputEvent, slot: int) -> String: # what a pressed key or button is called here, empty when it does not fit the column
	if slot < 2:
		if e is InputEventKey and e.pressed and not e.echo: return "k:%d" % (e.physical_keycode if e.physical_keycode else e.keycode)
		if e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION: return "m:%d" % e.button_index
	elif e is InputEventJoypadButton and e.pressed: return "b:%d" % e.button_index
	elif e is InputEventJoypadMotion and absf(e.axis_value) > .65: return "a:%d:%d" % [e.axis, int(signf(e.axis_value))]
	return ""

static func apply() -> void:
	if map.is_empty(): defaults()
	for a in LIST:
		if InputMap.has_action(a[0]): InputMap.action_erase_events(a[0])
		else: InputMap.add_action(a[0], .12)
		for c: String in map[a[0]]: if c: InputMap.action_add_event(a[0], event(c))
	for q in [["ui_accept", "b:0"], ["ui_cancel", "b:1"]]: if not InputMap.action_has_event(q[0], event(q[1])): InputMap.action_add_event(q[0], event(q[1]))

static func bind(id: String, slot: int, c: String) -> void: # one key does one thing: it is taken away from the old place
	if c: for k in map: for i in 3: if map[k][i] == c: map[k][i] = ""
	map[id][slot] = c; apply()

static func restore(c: ConfigFile) -> void:
	defaults()
	for a in LIST:
		var v = c.get_value("keys", a[0], [])
		if v is Array and v.size() == 3: map[a[0]] = v.map(func(x): return x if x is String and (x == "" or event(x) != null) else "")

static func seen(e: InputEvent) -> void: # remember which device is in the hands
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > .4): pad = true; pad_id = e.device
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.relative.length() > 6): pad = false

static func sony() -> bool:
	if Data.values.pad_style: return Data.values.pad_style == 2
	var n := Input.get_joy_name(pad_id).to_lower(); return ["ps3", "ps4", "ps5", "dualshock", "dualsense", "sony", "playstation"].any(func(w): return n.contains(w)) or n == "wireless controller"

static func title(c: String) -> String:
	var p := c.split(":")
	match p[0]:
		"k": return OS.get_keycode_string(int(p[1]) as Key).to_upper()
		"m": return {1: "MOUSE L", 2: "MOUSE R", 3: "MOUSE M", 4: "WHEEL UP", 5: "WHEEL DOWN"}.get(int(p[1]), "MOUSE " + p[1])
		"b": var l := PS if sony() else XBOX; return l[int(p[1])] if int(p[1]) < l.size() else "B" + p[1]
		"a":
			if int(p[1]) > 3: return ["L2", "R2"][int(p[1]) - 4] if sony() and int(p[1]) < 6 else (["LT", "RT"][int(p[1]) - 4] if int(p[1]) < 6 else "AXIS " + p[1])
			return ("L" if int(p[1]) < 2 else "R") + "-STICK " + (["←", "", "→"] if int(p[1]) % 2 == 0 else ["↑", "", "↓"])[int(p[2]) + 1]
	return "—"

static func now(id: String) -> String: # the binding to show for the device in use
	var m: Array = map[id]; return m[2] if pad and m[2] else (m[0] if m[0] else m[1])

static func wide(font: Font, c: String, h: float) -> float: return h if c.begins_with("b:") and title(c) in TINT else maxf(h, font.get_string_size(title(c), HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * .55)).x + h * .6)

static func draw(ci: CanvasItem, font: Font, at: Vector2, c: String, h := 24.0, a := 1.0) -> float: # one key cap centred at a point; gives its width
	var t := title(c); var w := wide(font, c, h); var r := h / 2
	if c.begins_with("b:") and t in TINT: # the X key is not the X button
		var col := Color(TINT[t], a); ci.draw_circle(at, r, Color(.05, .07, .1, .85 * a)); ci.draw_arc(at, r, 0, TAU, 32, col, 1.6, true); var s := r * .5
		match t:
			"CROSS": ci.draw_line(at - Vector2(s, s), at + Vector2(s, s), col, 2, true); ci.draw_line(at + Vector2(-s, s), at + Vector2(s, -s), col, 2, true)
			"CIRCLE": ci.draw_arc(at, s * 1.1, 0, TAU, 24, col, 2, true)
			"SQUARE": ci.draw_rect(Rect2(at - Vector2(s, s), Vector2(s, s) * 2), col, false, 2)
			"TRIANGLE": ci.draw_polyline(PackedVector2Array([at + Vector2(0, -s * 1.2), at + Vector2(s * 1.1, s * .8), at + Vector2(-s * 1.1, s * .8), at + Vector2(0, -s * 1.2)]), col, 2, true)
			_: _word(ci, font, at, t, h * .6, col)
		return w
	var b := Rect2(at - Vector2(w, h) / 2, Vector2(w, h)); ci.draw_rect(b, Color(.05, .07, .1, .8 * a)); ci.draw_rect(b, Color(1, 1, 1, .55 * a), false, 1.2); _word(ci, font, at, t, h * .55, Color(1, 1, 1, a)); return w

static func _word(ci: CanvasItem, font: Font, at: Vector2, t: String, f: float, col: Color) -> void:
	ci.draw_string(font, at + Vector2(-font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(f)).x / 2, f * .36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(f), col)

static func rumble(weak: float, strong: float, s: float) -> void: if pad and Data.values.vibe: Input.start_joy_vibration(pad_id, weak, strong, s)
