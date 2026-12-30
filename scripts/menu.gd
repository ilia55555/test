class_name GameMenu
extends CanvasLayer
## Start / pause menu with settings and the key list. Pauses the game while open; settings are kept in user://settings.cfg.

signal opened
signal closed
signal new_score

const FILE := "user://settings.cfg"
const ACCENT := Color(0.93, 0.55, 0.20)
const DEFAULTS := {"fullscreen": true, "vsync": true, "fps": 0, "scale": 1.0, "msaa": 2, "shadows": 2, "ssao": true, "fov": 60.0,
	"sens": 1.0, "invert": false, "aim_toggle": false, "volume": 0.8, "cross": true, "hints": true}
const KEYS := [["W A S D", "حرکت"], ["Shift", "دویدن"], ["Space", "پرش"], ["C / Ctrl", "نشستن"], ["کلیک چپ", "شلیک"], ["کلیک راست", "هدف‌گیری"],
	["R", "تعویض خشاب"], ["T", "بستن و باز کردن صداخفه‌کن"], ["V", "وارسی سلاح"], ["1 - 9 / چرخ ماوس", "انتخاب سلاح و وسیله"], ["0", "دست خالی"], ["F", "چرخاندن دست خالی"], ["N", "صفر کردن امتیاز"],
	["F11", "تمام‌صفحه / پنجره"], ["Esc", "منو"]]

var values := DEFAULTS.duplicate()
var _demo: Node3D
var _root := Control.new()
var _pages := {}
var _start: Button
var _began := false
var _refresh: Array[Callable] = []               # put the stored values into the controls

func setup(demo: Node3D) -> void:
	_demo = demo
	var f := ConfigFile.new()
	if f.load(FILE) == OK:
		for k: String in DEFAULTS:
			var v: Variant = f.get_value("settings", k, DEFAULTS[k])
			if typeof(v) == typeof(DEFAULTS[k]): values[k] = v
	_build(); apply()

func is_open() -> bool: return _root.visible

func open() -> void:
	_start.text = "ادامهٔ بازی" if _began else "شروع بازی"
	_show("main"); _root.show(); get_tree().paused = true; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; _start.grab_focus(); opened.emit()

func close() -> void:
	_began = true; _root.hide(); get_tree().paused = false; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; closed.emit()

func _show(page: String) -> void:
	for p: String in _pages: _pages[p].visible = p == page

func _input(e: InputEvent) -> void:
	if _demo == null or not (e is InputEventKey and e.pressed and not e.echo): return
	if e.physical_keycode == KEY_ESCAPE:
		if not is_open(): open()
		elif not _pages.main.visible: _show("main")
		elif _began: close()
	elif e.physical_keycode == KEY_F11: _set_value("fullscreen", not values.fullscreen); _fill()
	else: return
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _demo and _began and not is_open(): open()

func _set_value(k: String, v: Variant) -> void:
	values[k] = v; apply(k)
	var f := ConfigFile.new()
	for n: String in values: f.set_value("settings", n, values[n])
	f.save(FILE)

func _fill() -> void:
	for c in _refresh: c.call()

## Applies all settings, or only the one that changed.
func apply(only := "") -> void:
	var v := values; var vp := get_viewport(); var player: Player = _demo.player; var hud: Hud = _demo.hud
	if only in ["", "fullscreen"]:
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if v.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode: DisplayServer.window_set_mode(mode)
	if only in ["", "vsync"]: DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = v.fps; vp.scaling_3d_scale = clampf(v.scale, 0.5, 1.0); vp.msaa_3d = clampi(v.msaa, 0, 3) as Viewport.MSAA
	if only in ["", "shadows"]:
		var q := clampi(v.shadows, 0, 3)
		RenderingServer.directional_shadow_atlas_set_size([2048, 2048, 4096, 8192][q], q < 3)
		RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.SHADOW_QUALITY_SOFT_ULTRA][q])
	(_demo.get_node("Env") as WorldEnvironment).environment.ssao_enabled = v.ssao
	player.hip_fov = clampf(v.fov, 50, 90); player.aim_fov = player.hip_fov * 0.7
	player.sensitivity = clampf(v.sens, 0.1, 4.0); player.invert_y = v.invert; player.aim_toggle = v.aim_toggle; player.aim = false
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(v.volume, 0.0001, 1.0))); AudioServer.set_bus_mute(0, v.volume <= 0.001)
	hud.cross = v.cross; hud.hints = v.hints

# ---------------------------------------------------------------- building

func _box(c: Color, line := Color.TRANSPARENT, pad := 14) -> StyleBoxFlat:
	var b := StyleBoxFlat.new(); b.bg_color = c; b.set_corner_radius_all(6); b.set_content_margin_all(pad); b.content_margin_top = pad * 0.6; b.content_margin_bottom = pad * 0.6
	b.border_color = line
	if line.a > 0.0: b.set_border_width_all(2)
	return b

func _theme() -> Theme:
	var t := Theme.new(); t.default_font_size = 22
	for k: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", k, _box(Color(1, 1, 1, 0.07))); t.set_stylebox("hover", k, _box(Color(1, 1, 1, 0.15)))
		t.set_stylebox("pressed", k, _box(Color(ACCENT, 0.55))); t.set_stylebox("focus", k, _box(Color.TRANSPARENT, ACCENT))
		for mirrored: String in ["normal_mirrored", "hover_mirrored", "pressed_mirrored"]: t.set_stylebox(mirrored, k, t.get_stylebox(mirrored.trim_suffix("_mirrored"), k))
	t.set_stylebox("focus", "CheckButton", _box(Color.TRANSPARENT, ACCENT, 6))
	var track := _box(Color(1, 1, 1, 0.16), Color.TRANSPARENT, 3); var done := _box(ACCENT, Color.TRANSPARENT, 3)
	t.set_stylebox("slider", "HSlider", track); t.set_stylebox("grabber_area", "HSlider", done); t.set_stylebox("grabber_area_highlight", "HSlider", done)
	return t

func _build() -> void:
	_root.set_anchors_preset(Control.PRESET_FULL_RECT); _root.layout_direction = Control.LAYOUT_DIRECTION_RTL; _root.theme = _theme(); add_child(_root); _root.hide()
	var dim := ColorRect.new(); dim.color = Color(0.02, 0.025, 0.03, 0.45); dim.set_anchors_preset(Control.PRESET_FULL_RECT); _root.add_child(dim)
	var side := PanelContainer.new(); var bg := _box(Color(0.035, 0.04, 0.05, 0.93), Color.TRANSPARENT, 48); bg.set_corner_radius_all(0); side.add_theme_stylebox_override("panel", bg)
	# full height; right-to-left layout mirrors it to the left edge, away from the gun
	side.layout_direction = Control.LAYOUT_DIRECTION_RTL; side.anchor_left = 1; side.anchor_right = 1; side.anchor_bottom = 1; side.offset_left = -680; _root.add_child(side)
	var main := _page(side, "main", "میدان تیر")
	_start = _button(main, "شروع بازی", close)
	_button(main, "تنظیمات", func() -> void: _fill(); _show("settings"))
	_button(main, "راهنمای کلیدها", func() -> void: _show("keys"))
	_button(main, "صفر کردن امتیاز", func() -> void: new_score.emit(); close())
	_button(main, "خروج", func() -> void: get_tree().quit())
	var set_ := _page(side, "settings", "تنظیمات")
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; set_.add_child(scroll)
	var pad := MarginContainer.new(); pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL; pad.add_theme_constant_override("margin_left", 18); scroll.add_child(pad)
	var l := VBoxContainer.new(); l.add_theme_constant_override("separation", 10); pad.add_child(l)
	_head(l, "تصویر")
	_check(l, "fullscreen", "تمام‌صفحه"); _check(l, "vsync", "هماهنگی با نمایشگر (VSync)")
	_choice(l, "fps", "سقف فریم", [[0, "آزاد"], [60, "۶۰"], [120, "۱۲۰"], [144, "۱۴۴"]])
	_slide(l, "fov", "زاویهٔ دید", 50, 90, 1, func(x: float) -> String: return "%d°" % x)
	_slide(l, "scale", "وضوح سه‌بعدی", 0.5, 1.0, 0.05, func(x: float) -> String: return "%d٪" % roundi(x * 100))
	_choice(l, "shadows", "کیفیت سایه", [[0, "کم"], [1, "متوسط"], [2, "زیاد"], [3, "خیلی زیاد"]])
	_choice(l, "msaa", "نرم کردن لبه‌ها", [[0, "خاموش"], [1, "2x"], [2, "4x"], [3, "8x"]])
	_check(l, "ssao", "سایهٔ گوشه‌ها (SSAO)")
	_head(l, "کنترل")
	_slide(l, "sens", "حساسیت ماوس", 0.1, 3.0, 0.05, func(x: float) -> String: return "%.2f" % x)
	_check(l, "invert", "برعکس کردن بالا و پایین"); _check(l, "aim_toggle", "هدف‌گیری با یک کلیک (بدون نگه‌داشتن)")
	_head(l, "صدا و نمایش")
	_slide(l, "volume", "بلندی صدا", 0.0, 1.0, 0.05, func(x: float) -> String: return "%d٪" % roundi(x * 100))
	_check(l, "cross", "نشانهٔ وسط صفحه"); _check(l, "hints", "راهنمای کلیدها روی صفحه")
	_button(set_, "برگرداندن پیش‌فرض‌ها", func() -> void:
		for k: String in DEFAULTS: values[k] = DEFAULTS[k]
		_set_value("fullscreen", true); apply(); _fill())
	_button(set_, "بازگشت", func() -> void: _show("main"))
	var keys := _page(side, "keys", "راهنمای کلیدها")
	for k: Array in KEYS:
		var r := _row(keys, k[1]); var t := Label.new(); t.text = k[0]; t.add_theme_color_override("font_color", ACCENT); r.add_child(t)
	var gap := Control.new(); gap.size_flags_vertical = Control.SIZE_EXPAND_FILL; keys.add_child(gap)
	_button(keys, "بازگشت", func() -> void: _show("main"))
	_fill()

func _page(side: Control, id: String, title: String) -> VBoxContainer:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); side.add_child(v); _pages[id] = v
	var t := Label.new(); t.text = title; t.add_theme_font_size_override("font_size", 46); v.add_child(t)
	var line := ColorRect.new(); line.color = ACCENT; line.custom_minimum_size = Vector2(90, 4); line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; v.add_child(line)
	return v

func _button(on: Control, text: String, act: Callable) -> Button:
	var b := Button.new(); b.text = text; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size.y = 52; b.pressed.connect(act); on.add_child(b); return b

func _head(on: Control, text: String) -> void:
	var l := Label.new(); l.text = text; l.add_theme_color_override("font_color", ACCENT); l.add_theme_font_size_override("font_size", 25); on.add_child(l)

func _row(on: Control, text: String) -> HBoxContainer:
	var h := HBoxContainer.new(); h.custom_minimum_size.y = 40; h.add_theme_constant_override("separation", 14); on.add_child(h)
	var l := Label.new(); l.text = text; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l); return h

func _check(on: Control, k: String, text: String) -> void:
	var c := CheckButton.new(); _row(on, text).add_child(c)
	c.toggled.connect(func(x: bool) -> void: _set_value(k, x)); _refresh.append(func() -> void: c.set_pressed_no_signal(values[k]))

func _choice(on: Control, k: String, text: String, list: Array) -> void:
	var o := OptionButton.new(); o.custom_minimum_size.x = 170; _row(on, text).add_child(o)
	for i: Array in list: o.add_item(i[1])
	o.item_selected.connect(func(i: int) -> void: _set_value(k, list[i][0]))
	_refresh.append(func() -> void:
		for i in list.size():
			if list[i][0] == values[k]: o.select(i))

func _slide(on: Control, k: String, text: String, lo: float, hi: float, by: float, show_: Callable) -> void:
	var r := _row(on, text); var s := HSlider.new(); s.min_value = lo; s.max_value = hi; s.step = by; s.custom_minimum_size.x = 220; s.size_flags_vertical = Control.SIZE_SHRINK_CENTER; r.add_child(s)
	var n := Label.new(); n.custom_minimum_size.x = 62; r.add_child(n)
	s.value_changed.connect(func(x: float) -> void: n.text = Hud.fa(show_.call(x)); _set_value(k, x))
	_refresh.append(func() -> void: s.set_value_no_signal(values[k]); n.text = Hud.fa(show_.call(values[k])))
