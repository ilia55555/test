class_name Menu
extends Control
## Main menu, hangar, settings, pause and result pages.
signal action(what: String)
var page := "main"
var state := "menu" ## menu, pause, over, win
var b: Battle
var col: VBoxContainer
var scroll: ScrollContainer
const GOLD := Color("ffcf7a")

static func fa(n) -> String:
	var s := str(n)
	for i in 10: s = s.replace(str(i), "۰۱۲۳۴۵۶۷۸۹"[i])
	return s

static func box(bg: Color, line := Color.TRANSPARENT, r := 10, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = bg; s.set_corner_radius_all(r); s.set_content_margin_all(pad); s.border_color = line; s.set_border_width_all(1 if line.a > 0 else 0); return s

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT); layout_direction = LAYOUT_DIRECTION_LTR; var t := Theme.new(); t.default_font = load("res://fonts/Vazirmatn-Medium.ttf"); t.default_font_size = 18
	for q in [["normal", Color(1, 1, 1, .08), .16], ["hover", Color(1, 1, 1, .17), .4], ["pressed", Color(1, .81, .48, .28), .8], ["focus", Color(0, 0, 0, 0), 0.0]]: t.set_stylebox(q[0], "Button", box(q[1], Color(1, 1, 1, q[2])))
	t.set_color("font_color", "Label", Color(.93, .95, .97)); theme = t
	var g := TextureRect.new(); var gt := GradientTexture2D.new(); var gr := Gradient.new(); gr.set_color(0, Color(.02, .05, .09, 0)); gr.set_color(1, Color(.02, .05, .09, .88)); gt.gradient = gr; g.texture = gt; g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; g.set_anchors_and_offsets_preset(PRESET_FULL_RECT); g.anchor_left = .35; g.offset_left = 0; g.mouse_filter = MOUSE_FILTER_IGNORE; add_child(g)
	scroll = ScrollContainer.new(); scroll.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE); scroll.anchor_top = 0; scroll.anchor_bottom = 1; scroll.offset_left = -560; scroll.offset_right = -36; scroll.offset_top = 24; scroll.offset_bottom = -24; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; add_child(scroll)
	col = VBoxContainer.new(); col.layout_direction = LAYOUT_DIRECTION_RTL; col.size_flags_horizontal = SIZE_EXPAND_FILL; col.size_flags_vertical = SIZE_EXPAND_FILL; col.alignment = BoxContainer.ALIGNMENT_CENTER; col.add_theme_constant_override("separation", 12); scroll.add_child(col)

func open(s: String, p := "main") -> void: state = s; page = p; show(); build()
func back() -> void: if page != "main": page = "main"; build()

func label(t: String, f := 18, c := Color(.93, .95, .97), bold := false, to: Control = null) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", f); l.add_theme_color_override("font_color", c); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = SIZE_EXPAND_FILL
	if bold: l.add_theme_font_override("font", load("res://fonts/Vazirmatn-Bold.ttf"))
	(to if to else col).add_child(l); return l

func button(t: String, f: Callable, main := false, to: Control = null) -> Button:
	var n := Button.new(); n.text = t; n.custom_minimum_size = Vector2(0, 54); n.size_flags_horizontal = SIZE_EXPAND_FILL; n.focus_mode = FOCUS_NONE; n.pressed.connect(f)
	if main: for k in ["normal", "hover", "pressed"]: n.add_theme_stylebox_override(k, box(GOLD if k == "normal" else GOLD.lightened(.3))); n.add_theme_color_override("font_%scolor" % ("" if k == "normal" else k + "_"), Color(.08, .07, .05)); n.add_theme_font_override("font", load("res://fonts/Vazirmatn-Bold.ttf"))
	(to if to else col).add_child(n); return n

func choice(items: Array, now: int, f: Callable) -> void: # one row, the chosen item in gold
	var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 8); col.add_child(r)
	for i in items.size():
		var n := button(items[i], func(): f.call(i); Data.save(); _again(), false, r); n.custom_minimum_size.y = 46
		if i == now: n.add_theme_stylebox_override("normal", box(Color(GOLD, .24), GOLD))

func _again() -> void: var y := scroll.scroll_vertical; build(); await get_tree().process_frame; scroll.scroll_vertical = y
func bar(n: String, v: float, unit: String, to: Control) -> void:
	var r := HBoxContainer.new(); to.add_child(r); var l := label(n, 14, Color(.72, .78, .84), false, r); l.size_flags_stretch_ratio = .8
	var p := ProgressBar.new(); p.show_percentage = false; p.max_value = 1; p.step = .001; p.value = v; p.size_flags_horizontal = SIZE_EXPAND_FILL; p.size_flags_vertical = SIZE_SHRINK_CENTER; p.custom_minimum_size.y = 7; p.add_theme_stylebox_override("background", box(Color(1, 1, 1, .12), Color.TRANSPARENT, 3, 0)); p.add_theme_stylebox_override("fill", box(GOLD, Color.TRANSPARENT, 3, 0)); r.add_child(p)
	var u := label(unit, 13, Color.WHITE, false, r); u.size_flags_stretch_ratio = .55; u.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

func go(p: String) -> void: page = p; build(); scroll.scroll_vertical = 0
func build() -> void:
	for c in col.get_children(): col.remove_child(c); c.queue_free()
	match page:
		"main": _main()
		"hangar": _hangar()
		"set": _settings()

func _main() -> void:
	label({menu = "ACE COMBAT", pause = "توقف", over = "سقوط کردی", win = "مأموریت انجام شد"}[state], 44, Color.WHITE, true)
	match state:
		"menu": label("رهگیری", 24, GOLD, true); label("سه میگ ۲۹ به ساحل نزدیک می‌شوند. همه را بزن.")
		"win", "over": label("امتیاز %s، سرنگونی %s" % [fa(b.score), fa(b.kills)], 22, GOLD); label("بهترین امتیاز %s" % fa(Data.best), 16)
	button({menu = "پرواز", pause = "ادامه", over = "دوباره", win = "پرواز دوباره"}[state], func(): action.emit("resume" if state == "pause" else "start"), true)
	if state == "pause": button("شروع دوباره", func(): action.emit("start"))
	if state == "menu": button("جنگنده و خلبان", go.bind("hangar"))
	button("تنظیمات", go.bind("set"))
	if state != "menu": button("منوی اصلی", func(): action.emit("menu"))
	elif not OS.has_feature("mobile"): button("خروج از بازی", func(): get_tree().quit())
	if not OS.has_feature("mobile"): label("هدایت: ماوس یا WASD    گاز و پس‌سوز: Shift    ترمز: X\nتیربار: کلیک چپ یا Space    موشک: کلیک راست یا F\nفلر: G    تعویض سلاح: R    هدف: T    دوربین: C    توقف: Esc", 14, Color(.75, .8, .86))

func _hangar() -> void:
	label("جنگنده", 28, GOLD, true); var keys := Data.JETS.keys(); choice(keys.map(func(k): return Data.JETS[k].t), keys.find(Data.jet), func(i): Data.jet = keys[i]; action.emit("jet"))
	var J: Dictionary = Data.JETS[Data.jet]; var P: Dictionary = Data.PERF[Data.jet]; label(J.d, 15); label("سلاح", 20, GOLD, true)
	choice(J.loads.map(func(l): return l.t), Data.load_of[Data.jet], func(i): Data.load_of[Data.jet] = i; action.emit("jet"))
	label("\u200e" + "    ".join(J.loads[Data.load_of[Data.jet]].s.map(func(s): return "%d x %s" % [s[1], Data.WEAPONS[s[0]].n])) + "    GUN %d" % J.gun, 14)
	bar("چرخش پایدار", (P.g - 1) / P.corner * 22, "%s درجه" % fa(roundi(rad_to_deg((P.g - 1) * Data.GK / P.corner))), col); bar("غلت", P.roll / 3.4, "", col); bar("سرعت", P.v_ab / 480, "", col); bar("پنهان‌کاری", 1.2 - b.player.sig, "", col)
	label("خلبان", 28, GOLD, true); choice(Data.PILOTS.map(func(p): return p.t), Data.pilot, func(i): Data.pilot = i)
	var p: Dictionary = Data.PILOTS[Data.pilot]; label("\u200f%s  «%s»" % [p.t, p.c], 20, Color.WHITE, true); label(p.d, 15)
	bar("تحمل G", (p.tol - 5.5) / 3, "\u200e%.1f G" % p.tol, col); bar("دوام در ۹G", Data.enduro(p) / 12, fa("%.1f" % Data.enduro(p)) + " ثانیه", col); bar("هوشیاری", 1.15 - p.loc / 5.5, "بیهوشی %s ث" % fa(p.loc), col); bar("سرعت دست", p.hand - .3, "", col); bar("تیربار", p.aim / 1.6, "", col); bar("قفل موشک", p.lock / 1.7, "", col); bar("فلر", .3 + p.cm * 3, "", col)
	button("بازگشت", go.bind("main"), true)

func _settings() -> void:
	label("درجه سختی", 20, GOLD, true); choice(Data.LEVELS.map(func(l): return l.t), Data.level, func(i): Data.level = i)
	label("گرافیک", 20, GOLD, true); choice(["کم", "متوسط", "زیاد"], Data.gfx, func(i): Data.gfx = i; action.emit("gfx"))
	label("حساسیت فرمان", 20, GOLD, true); _slider(.5, 1.6, Data.sens, func(v): Data.sens = v)
	label("صدا", 20, GOLD, true); _slider(0, 1, Data.vol, func(v): Data.vol = v)
	label("کشیدن فرمان", 20, GOLD, true); choice(["عادی", "برعکس"], int(Data.invert), func(i): Data.invert = i == 1)
	button("بازگشت", go.bind("main"), true)

func _slider(lo: float, hi: float, v: float, f: Callable) -> void:
	var s := HSlider.new(); s.min_value = lo; s.max_value = hi; s.step = .05; s.value = v; s.custom_minimum_size.y = 40; s.value_changed.connect(f); s.drag_ended.connect(func(_c): Data.save()); col.add_child(s)
