class_name GameMenu
extends CanvasLayer
## Main menu, stage choice, preparation, settings, pause and result pages. Mouse, keyboard and controller all work.

signal action(what: String)

const GOLD := Color("ffcf7a")
const TABS := ["بازی", "گرافیک", "صدا", "کنترل‌ها", "تیتراژ پایانی"]
const CREDITS := [["ساخته‌شده با", ["Godot Engine 4.6"]], ["مدل سلاح‌ها", ["Free M4 Modular Kit Gun — Karnaval — CC BY 4.0", "Pistol 43 Tactical + FPS Animations — Vlasov Daniil — CC BY 4.0", "Pistol 9mm — DJMaesen — CC BY 4.0", "Silencers and Muzzle Accessories — LQC — CC BY 4.0", "Sig Sauer Romeo7 Red Dot — xylvnking — Sketchfab Standard"]],
	["دست و بدن", ["Generic Hand — WebXR Input Profiles — MIT", "MakeHuman — CC0"]], ["بافت دیوار و زمین", ["Poly Haven — CC0"]], ["فونت", ["Vazirmatn — Saber Rastikerdar — OFL"]]]

var page := "main"
var state := "menu"                              ## menu, pause, over, win, load
var game: Game
var tab := 0
var wait: Array = []                             ## [action, column] while a new key is awaited
var root := Control.new()
var col: VBoxContainer
var scroll: ScrollContainer
var dark: ColorRect
var side: TextureRect
var _quiet := 0
var _bold: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
var _thin: Font = preload("res://assets/fonts/Vazirmatn-Medium.ttf")

static func fa(n: Variant) -> String: return Hud.fa(str(n))

static func box(bg: Color, line := Color.TRANSPARENT, r := 10, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = bg; s.set_corner_radius_all(r); s.set_content_margin_all(pad); s.border_color = line; s.set_border_width_all(1 if line.a > 0 else 0); return s

func _ready() -> void:
	add_child(root); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.layout_direction = Control.LAYOUT_DIRECTION_LTR; var t := Theme.new(); t.default_font = _thin; t.default_font_size = 18
	for q: Array in [["normal", Color(1, 1, 1, 0.08), 0.16], ["hover", Color(1, 1, 1, 0.17), 0.4], ["pressed", Color(1, 0.81, 0.48, 0.28), 0.8], ["disabled", Color(1, 1, 1, 0.035), 0.08]]: t.set_stylebox(q[0], "Button", box(q[1], Color(1, 1, 1, q[2])))
	var fo := box(Color(0, 0, 0, 0), GOLD); fo.set_border_width_all(2); fo.set_expand_margin_all(3); t.set_stylebox("focus", "Button", fo); t.set_stylebox("focus", "HSlider", fo); t.set_color("font_color", "Label", Color(0.93, 0.95, 0.97)); root.theme = t
	dark = ColorRect.new(); dark.color = Color(0.02, 0.03, 0.04, 0.82); dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); dark.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(dark)
	side = TextureRect.new(); var gt := GradientTexture2D.new(); var gr := Gradient.new(); gr.set_color(0, Color(0.02, 0.03, 0.04, 0)); gr.set_color(1, Color(0.02, 0.03, 0.04, 0.92)); gt.gradient = gr; side.texture = gt; side.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; side.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); side.anchor_left = 0.35; side.offset_left = 0; side.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(side)
	scroll = ScrollContainer.new(); scroll.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE); scroll.anchor_top = 0; scroll.anchor_bottom = 1; scroll.offset_top = 24; scroll.offset_bottom = -24; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.follow_focus = true; root.add_child(scroll)
	col = VBoxContainer.new(); col.layout_direction = Control.LAYOUT_DIRECTION_RTL; col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; col.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_theme_constant_override("separation", 12); var edge := MarginContainer.new(); edge.size_flags_horizontal = Control.SIZE_EXPAND_FILL; edge.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edge.add_theme_constant_override("margin_right", 16); edge.add_theme_constant_override("margin_left", 6); edge.add_theme_constant_override("margin_top", 6); edge.add_theme_constant_override("margin_bottom", 6); scroll.add_child(edge); edge.add_child(col); root.resized.connect(_place)

func open(s: String, p := "main") -> void: state = s; page = p; show(); build(); scroll.scroll_vertical = 0

func back() -> void:
	if page != "main": Data.save(); go({"ready": "stage", "sure": "main"}.get(page, "main")); Snd.once("tick")
	elif state == "pause": action.emit("resume")

func _input(ev: InputEvent) -> void:
	if not visible: return
	if wait: # the next key or button becomes the new control
		if ev is InputEventMouseMotion: return
		if ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE: _bound("", false)
		elif ev is InputEventKey and ev.pressed and ev.physical_keycode in [KEY_BACKSPACE, KEY_DELETE]: _bound("", true)
		else:
			var c := Keys.code(ev, wait[1])
			if c: _bound(c, true)
		get_viewport().set_input_as_handled(); return
	if ev is InputEventJoypadMotion and Time.get_ticks_msec() < _quiet: get_viewport().set_input_as_handled(); return
	if page == "set" and ev is InputEventJoypadButton and ev.pressed and ev.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]: tab = posmod(tab + (1 if ev.button_index == JOY_BUTTON_LEFT_SHOULDER else -1), TABS.size()); build(); get_viewport().set_input_as_handled(); return
	if ev.is_action_pressed("ui_cancel") or state == "pause" and ev.is_action_pressed("pause"): back(); get_viewport().set_input_as_handled()

func _bound(c: String, change: bool) -> void:
	if change: Keys.bind(wait[0], wait[1], c); Data.save()
	wait = []; _quiet = Time.get_ticks_msec() + 400; _again()

# ---- parts
func label(t: String, f := 18, c := Color(0.93, 0.95, 0.97), bold := false, to: Control = null) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", f); l.add_theme_color_override("font_color", c); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bold: l.add_theme_font_override("font", _bold)
	(to if to else col).add_child(l); return l

func button(t: String, f: Callable, main := false, to: Control = null) -> Button:
	var n := Button.new(); n.text = t; n.custom_minimum_size = Vector2(0, 54); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; n.pressed.connect(func() -> void: Snd.once("tick"); f.call())
	n.mouse_entered.connect(func() -> void: if not n.disabled and not wait: n.grab_focus())
	if main:
		var ink := Color(0.08, 0.07, 0.05); n.add_theme_font_override("font", _bold)
		for k: String in ["normal", "hover", "pressed"]: n.add_theme_stylebox_override(k, box(GOLD if k == "normal" else GOLD.lightened(0.3)))
		for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]: n.add_theme_color_override(k, ink)
	(to if to else col).add_child(n); return n

## One row of items, the chosen one in gold.
func choice(items: Array, now: int, f: Callable, to: Control = null, cols := 99) -> void:
	var r := GridContainer.new(); r.columns = mini(cols, items.size()); r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k: String in ["h_separation", "v_separation"]: r.add_theme_constant_override(k, 8)
	(to if to else col).add_child(r)
	for i in items.size():
		var n := button(items[i], func() -> void: f.call(i); Data.save(); _again(), false, r); n.custom_minimum_size.y = 46
		if i == now: n.add_theme_stylebox_override("normal", box(Color(GOLD, 0.24), GOLD))

func _marks() -> Array: return col.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled))

func _again() -> void: # rebuild without losing the place
	var y := scroll.scroll_vertical; var l := _marks(); var i := l.find(get_viewport().gui_get_focus_owner()); build(); await get_tree().process_frame; scroll.scroll_vertical = y; l = _marks()
	if i >= 0 and i < l.size(): (l[i] as Control).grab_focus()

func go(p: String) -> void: page = p; build(); scroll.scroll_vertical = 0

func _place() -> void:
	var full := page in ["stage", "set", "ready"]; var w := root.size.x; var m := maxf(36, (w - 1060) / 2); scroll.offset_right = -m if full else -40.0; scroll.offset_left = m - w if full else -470.0

func build() -> void:
	for c in col.get_children(): col.remove_child(c); c.queue_free()
	var full := page in ["stage", "set", "ready"]; dark.visible = full; side.visible = not full; col.alignment = BoxContainer.ALIGNMENT_BEGIN if page == "set" else BoxContainer.ALIGNMENT_CENTER; _place()
	match page:
		"main": _main()
		"stage": _stages()
		"ready": _ready_up()
		"sure": _sure()
		"set": _settings()
	if not wait:
		for c: Control in _marks(): if c.has_meta("first") or page in ["main", "sure"]: c.grab_focus(); break

# ---- pages
func _main() -> void:
	if state == "load": label("مرحلهٔ %s   %s" % [fa(Data.stage + 1), Data.STAGES[Data.stage].t] if Data.stage >= 0 else "میدان آزاد", 34, Color.WHITE, true); label("در حال آماده‌سازی نقشه…"); return
	label({"menu": "BLACK GLOVE", "pause": "توقف", "over": "شکست خوردید", "win": "مرحله تمام شد"}[state], 46, Color.WHITE, true)
	match state:
		"menu":
			if Data.done > 0 and Data.done < Data.STAGES.size(): button("ادامه", choose.bind(Data.done), true)
			button("بازی جدید", func() -> void: if Data.done > 0: go("sure") else: choose(0), Data.done == 0); button("انتخاب مرحله", go.bind("stage")); button("میدان آزاد", func() -> void: Data.stage = -1; action.emit("start"))
		"pause": button("ادامه", func() -> void: action.emit("resume"), true); button("شروع دوباره", func() -> void: action.emit("start"))
		"over":
			if game.reason: label(game.reason)
			_result(); button("دوباره", func() -> void: action.emit("start"), true)
		"win":
			_result(); var up := Data.stage + 1
			if up < Data.STAGES.size(): button("مرحلهٔ بعد", choose.bind(up), true)
			else: label("همهٔ مأموریت‌ها انجام شد. دستمریزاد!", 18, Color("7dffc0"))
			button("دوباره", func() -> void: action.emit("start"), up >= Data.STAGES.size()); button("انتخاب مرحله", go.bind("stage"))
	button("تنظیمات", go.bind("set"))
	if state != "menu": button("منوی اصلی", func() -> void: action.emit("menu"))
	else: button("خروج از بازی", func() -> void: get_tree().quit())

func _result() -> void:
	for l: Array in game.report:
		var r := HBoxContainer.new(); col.add_child(r); label(l[0], 17, Color(0.78, 0.84, 0.9), false, r); var n := label(fa(l[1]), 17, GOLD if l.size() > 2 else Color.WHITE, l.size() > 2, r); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; n.size_flags_stretch_ratio = 0.7

func _sure() -> void: label("بازی جدید", 34, Color.WHITE, true); label("پیشرفت مرحله‌ها از اول شروع می‌شود. رکوردها می‌مانند."); button("بازگشت", go.bind("main"), true); button("شروع از اول", func() -> void: Data.done = 0; Data.save(); choose(0))

func choose(i: int) -> void: Data.stage = i; go("ready")

func _stages() -> void:
	label("انتخاب مرحله", 34, Color.WHITE, true); var g := GridContainer.new(); g.columns = 3
	for k: String in ["h_separation", "v_separation"]: g.add_theme_constant_override(k, 14)
	col.add_child(g)
	for i in Data.STAGES.size() + 1:
		var free := i == Data.STAGES.size(); var on := free or i <= Data.done; var n := button("", (func() -> void: Data.stage = -1; action.emit("start")) if free else choose.bind(i), false, g); n.custom_minimum_size.y = 150; n.disabled = not on
		if i == clampi(Data.stage, 0, 9): n.set_meta("first", 1)
		var v := VBoxContainer.new(); v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.alignment = BoxContainer.ALIGNMENT_CENTER; n.add_child(v); var dim := Color(1, 1, 1, 0.35)
		label("∞" if free else fa(i + 1), 34, GOLD if on else dim, true, v); label("میدان آزاد" if free else Data.STAGES[i].t, 18, Color.WHITE if on else dim, false, v)
		if on: n.add_theme_stylebox_override("normal", box(Color(GOLD, 0.12), Color(GOLD, 0.6)))
		else: label("مرحلهٔ قبل را تمام کنید", 13, dim, false, v)
		if not free and Data.best.has(i): label("رکورد %s" % fa(Data.best[i]), 14, Color("7dffc0"), false, v)
	button("بازگشت", go.bind("main"))

func _ready_up() -> void:
	var head := HBoxContainer.new(); head.add_theme_constant_override("separation", 14); col.add_child(head); label("مرحلهٔ %s   %s" % [fa(Data.stage + 1), Data.STAGES[Data.stage].t], 30, Color.WHITE, true, head)
	for q: Array in [["بازگشت", back, false], ["شروع مأموریت", func() -> void: action.emit("start"), true]]:
		var n := button(q[0], q[1], q[2], head); n.size_flags_horizontal = Control.SIZE_SHRINK_END; n.custom_minimum_size.x = 170
		if q[2]: n.set_meta("first", 1)
	label(Data.STAGES[Data.stage].d, 18, Color(0.80, 0.85, 0.9)); label("درجهٔ سختی", 20, GOLD, true); choice(Data.LEVELS.map(func(l: Dictionary) -> String: return l.t), Data.level, func(i: int) -> void: Data.level = i)
	var a := Data.guns(true); label("سلاح اصلی", 20, GOLD, true)
	if a.is_empty(): label("مدل M4 در پوشهٔ assets نیست.", 16, Color(1, 0.7, 0.5))
	else: var l: Array = a + ["-"]; choice(l.map(Data.gun_name), maxi(l.find(Data.primary), 0), func(i: int) -> void: Data.primary = l[i])
	var b := Data.guns(false); label("سلاح کمری", 20, GOLD, true); choice(b.map(Data.gun_name), maxi(b.find(Data.secondary), 0), func(i: int) -> void: Data.secondary = b[i])
	if Models.has("silencers"): label("صداخفه‌کن در شروع", 20, GOLD, true); choice(["بسته", "باز"], int(not Data.quiet), func(i: int) -> void: Data.quiet = i == 0)

# ---- settings
func _settings() -> void:
	var head := HBoxContainer.new(); head.add_theme_constant_override("separation", 14); col.add_child(head); label("تنظیمات", 34, Color.WHITE, true, head); var bk := button("بازگشت", back, false, head); bk.size_flags_horizontal = Control.SIZE_SHRINK_END; bk.custom_minimum_size.x = 150
	var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 4); col.add_child(r)
	for i in TABS.size():
		var n := button(TABS[i], func() -> void: tab = i; build(), false, r); var on := i == tab; var st := box(Color(GOLD, 0.16) if on else Color(1, 1, 1, 0.05), Color.TRANSPARENT, 0); st.border_color = GOLD if on else Color(1, 1, 1, 0.15); st.border_width_bottom = 3 if on else 1; n.add_theme_stylebox_override("normal", st)
		if on: n.add_theme_color_override("font_color", GOLD); n.set_meta("first", 1)
	[_set_game, _set_gfx, _set_sound, _set_keys, _set_credits][tab].call()

func _row(t: String) -> HBoxContainer:
	var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", box(Color(1, 1, 1, 0.04), Color.TRANSPARENT, 8, 8)); col.add_child(p); var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 18); p.add_child(r); var l := label(t, 18, Color(0.93, 0.95, 0.97), false, r); l.size_flags_stretch_ratio = 0.55; l.size_flags_vertical = Control.SIZE_SHRINK_CENTER; return r

func _store(k: String, v: Variant) -> void: Data.values[k] = v; game.apply(k)

func _pick(k: String, t: String, items: Array) -> void: # items: [[value, text]]
	var now := items.map(func(q: Array) -> bool: return is_equal_approx(q[0], Data.values[k]) if q[0] is float else q[0] == Data.values[k]).find(true); choice(items.map(func(q: Array) -> String: return q[1]), now, func(i: int) -> void: _store(k, items[i][0]), _row(t))

func _flag(k: String, t: String) -> void: _pick(k, t, [[true, "روشن"], [false, "خاموش"]])

func _slide(k: String, t: String, lo: float, hi: float, step := 0.05, unit := "٪", scale := 100.0) -> void:
	var r := _row(t); var s := HSlider.new(); s.layout_direction = Control.LAYOUT_DIRECTION_LTR; s.min_value = lo; s.max_value = hi; s.step = step; s.value = Data.values[k]; s.custom_minimum_size.y = 40; s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(s)
	var n := label(fa(roundi(s.value * scale)) + unit, 15, GOLD, false, r); n.size_flags_horizontal = Control.SIZE_SHRINK_END; n.custom_minimum_size.x = 64; n.autowrap_mode = TextServer.AUTOWRAP_OFF; n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(x: float) -> void: _store(k, x); n.text = fa(roundi(x * scale)) + unit); s.drag_ended.connect(func(_c: bool) -> void: Data.save())

func _set_game() -> void:
	choice(Data.LEVELS.map(func(l: Dictionary) -> String: return l.t), Data.level, func(i: int) -> void: Data.level = i, _row("درجهٔ سختی")); _slide("fov", "زاویهٔ دید", 50, 90, 1, "°", 1.0)
	_flag("subs", "زیرنویس بی‌سیم"); _flag("hints", "راهنمای کلیدها"); _flag("cross", "نشانهٔ وسط صفحه"); _flag("blood", "خون")

func _set_gfx() -> void:
	_pick("fullscreen", "حالت صفحه", [[true, "تمام‌صفحه"], [false, "پنجره"]]); _flag("vsync", "هماهنگی عمودی (V-Sync)"); _pick("fps", "سقف فریم", [[30, "۳۰"], [60, "۶۰"], [120, "۱۲۰"], [0, "آزاد"]])
	_slide("scale", "وضوح تصویر", 0.5, 1.0); _pick("shadows", "کیفیت سایه", [[0, "کم"], [1, "متوسط"], [2, "زیاد"], [3, "خیلی زیاد"]]); _pick("msaa", "نرم کردن لبه‌ها", [[0, "خاموش"], [1, "2x"], [2, "4x"], [3, "8x"]]); _flag("ssao", "سایهٔ گوشه‌ها (SSAO)")

func _set_sound() -> void:
	_slide("volume", "صدای کلی", 0, 1)
	for g: String in Snd.GROUPS: _slide(g, Snd.GROUPS[g], 0, 1)

func _set_keys() -> void:
	_slide("sens", "حساسیت ماوس", 0.2, 3.0); _slide("pad_sens", "حساسیت دسته", 0.4, 2.0); _pick("invert", "محور عمودی", [[false, "عادی"], [true, "برعکس"]]); _pick("aim_toggle", "هدف‌گیری", [[false, "نگه داشتن"], [true, "یک بار زدن"]]); _pick("crouch_toggle", "نشستن", [[false, "نگه داشتن"], [true, "یک بار زدن"]]); _flag("vibe", "لرزش دسته"); _pick("pad_style", "نام دکمه‌های دسته", [[0, "خودکار"], [1, "Xbox"], [2, "PS4 / PS5"]])
	for g in Keys.GROUPS.size():
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); col.add_child(h); label(Keys.GROUPS[g], 20, GOLD, true, h).size_flags_stretch_ratio = 1.2
		for t: String in ["کیبورد و ماوس", "کلید دوم", "دسته"]: label(t, 14, Color(0.7, 0.76, 0.82), false, h).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for a: Array in Keys.LIST: if a[2] == g: _key_row(a)
	button("بازگشت به پیش‌فرض", func() -> void: Keys.defaults(); Keys.apply(); Data.save(); _again())

func _key_row(a: Array) -> void:
	var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 10); col.add_child(r); var l := label(a[1], 16, Color(0.93, 0.95, 0.97), false, r); l.size_flags_stretch_ratio = 1.2; l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in 3:
		var on: bool = wait == [a[0], i]; var n := button("دکمه را بزنید…" if on else "", func() -> void: wait = [a[0], i]; _again(), false, r); n.custom_minimum_size = Vector2(0, 42); n.add_theme_font_size_override("font_size", 14)
		if on: n.add_theme_stylebox_override("normal", box(Color(GOLD, 0.24), GOLD))
		else: n.draw.connect(func() -> void:
			var c: String = Keys.map[a[0]][i]
			if c: Keys.draw(n, _bold, n.size / 2, c, 24.0)
			else: n.draw_line(n.size / 2 - Vector2(6, 0), n.size / 2 + Vector2(6, 0), Color(1, 1, 1, 0.3), 2))

func _set_credits() -> void:
	for q: Array in CREDITS:
		label(q[0], 18, GOLD, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for t: String in q[1]: label(t, 16).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
