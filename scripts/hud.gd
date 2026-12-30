class_name Hud
extends Control
## Crosshair, health, ammunition, objectives, compass, detection and damage arrows, prompts and key hints.

const GOLD := Color("ffcf7a")
const EDGE := 38.0

var game: Game
var stage: Stage
var player: Player
var full := true                                 ## H hides all but the crosshair
var gap := 10.0                                  ## crosshair opening in pixels
var score := ""
var notice: Array = []
var _mark := 0.0
var _text := ""
var _red := false
var _hurts: Array = []                           # [where from, age]
var _news: Array = []                            # [text, age, bad]
var _blood := 0.0
var _use := ""
var _use_w := 0.0
var _beat := 0.0
var _bold: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
var _thin: Font = preload("res://assets/fonts/Vazirmatn-Medium.ttf")
var _shade := GradientTexture2D.new()

static func fa(s: String) -> String:
	for i in 10: s = s.replace(str(i), String.chr(0x06F0 + i))
	return s

static func time(s: float) -> String: return fa("%d:%02d" % [int(s) / 60, int(s) % 60])

func _ready() -> void:
	var g := Gradient.new(); g.set_color(0, Color(0.35, 0, 0, 0)); g.set_color(1, Color(0.30, 0.0, 0.0, 0.95)); g.add_point(0.45, Color(0.35, 0, 0, 0)); _shade.gradient = g; _shade.fill = GradientTexture2D.FILL_RADIAL; _shade.fill_from = Vector2(0.5, 0.5); _shade.fill_to = Vector2(1.08, 0.95); _shade.width = 256; _shade.height = 256

func reset() -> void: _hurts.clear(); _news.clear(); _mark = 0.0; _blood = 0.0; score = ""

func hit(text: String, red := false) -> void: _mark = 1.0; _text = fa(text); _red = red

func flash(t: String, bad := false) -> void:
	_news = _news.filter(func(n: Array) -> bool: return n[0] != t); _news.append([t, 0.0, bad])
	if _news.size() > 3: _news.pop_front()

func pain(from: Vector3) -> void: _hurts.append([from, 0.0]); _blood = minf(_blood + 0.35, 1.0)

func prompt(t: String, w: float) -> void: _use = t; _use_w = w

func _process(delta: float) -> void:
	_mark = move_toward(_mark, 0.0, delta * 1.8); _blood = move_toward(_blood, 0.0, delta * 0.8)
	for h: Array in _hurts: h[1] += delta
	for n: Array in _news: n[1] += delta
	_hurts = _hurts.filter(func(h: Array) -> bool: return h[1] < 1.6); _news = _news.filter(func(n: Array) -> bool: return n[1] < 3.0)
	if player:
		gap = lerpf(gap, 10.0 + player.speed() * 4.0, 1.0 - exp(-12.0 * delta))
		if player.alive() and player.health < 35.0:
			_beat -= delta
			if _beat <= 0.0: _beat = 0.9; Snd.once("heart", "Effects", -4.0)
	queue_redraw()

func _say(at: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, wide := -1.0, f: Font = null) -> void:
	if f == null: f = _thin
	draw_string_outline(f, at, s, align, wide, px, 5, Color(0, 0, 0, 0.5 * col.a)); draw_string(f, at, s, align, wide, px, col)

func _wide(s: String, px: int, f: Font = null) -> float: return (f if f else _thin).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

func _draw() -> void:
	if player == null or stage == null: return
	var c := size / 2.0; var arms := player.arms; var it := arms.item; var v := Data.values
	var low := clampf(1.0 - player.health / 60.0, 0.0, 1.0); var red := maxf(low * (0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.007)), _blood * 0.7)
	if red > 0.01: draw_texture_rect(_shade, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, red))
	if not player.alive(): return
	if v.cross and it and it.shoots and not arms.running and arms.aim_amount() < 0.5:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * gap, c + d * (gap + 9.0), Color(0, 0, 0, 0.5), 4.0); draw_line(c + d * gap, c + d * (gap + 9.0), Color(1, 1, 1, 0.85), 2.0)
	if _mark > 0.0:
		var m := Color(1, 0.30, 0.22, _mark) if _red else Color(1, 1, 1, _mark); var k := 8.0 + 4.0 * _mark * float(_red)
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: draw_line(c + d * k, c + d * (k + 9), m, 2.5, true)
		if _text != "": _say(c + Vector2(28, -20 - 20 * (1.0 - _mark)), _text, 24, Color(GOLD, _mark), HORIZONTAL_ALIGNMENT_LEFT, -1, _bold)
	for h: Array in _hurts: # where the shots come from
		var a := _bearing(h[0]); var col := Color(1, 0.2, 0.15, 1.0 - h[1] / 1.6); draw_arc(c, 150, a - PI / 2 - 0.22, a - PI / 2 + 0.22, 18, col, 7.0, true)
	for e: Enemy in get_tree().get_nodes_in_group("enemy"): # who is about to notice
		if e.aware > 0.05 and e.state != Enemy.FIGHT and e.sees:
			var a := _bearing(e.global_position); var col := GOLD.lerp(Color(1, 0.25, 0.15), e.aware); var p := c + Vector2.UP.rotated(a) * 120; var t := Vector2.UP.rotated(a); var s := t.orthogonal()
			draw_colored_polygon(PackedVector2Array([p + t * 16, p + s * 11 - t * 4, p - s * 11 - t * 4]), Color(0, 0, 0, 0.45)); var w := e.aware; draw_colored_polygon(PackedVector2Array([p + t * (16 * w - 4 * (1 - w)), p + s * 11 * w - t * 4, p - s * 11 * w - t * 4]), col)
	for i in _news.size():
		var n: Array = _news[i]; _say(Vector2(0, c.y + 130 + i * 30), n[0], 21, Color(Color(1, 0.45, 0.35) if n[2] else Color.WHITE, clampf(3.0 - n[1], 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x, _bold)
	if _use != "":
		var key := Keys.now("use"); var w := _wide(_use, 21, _bold); var kw := Keys.wide(_bold, key, 32); var x := c.x + (w + kw + 14) / 2
		Keys.draw(self, _bold, Vector2(x - kw / 2, c.y + 84), key, 32); _say(Vector2(x - kw - 14 - w, c.y + 92), _use, 21, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, _bold)
		if _use_w > 0.0: draw_rect(Rect2(c.x - 90, c.y + 110, 180, 5), Color(0, 0, 0, 0.5)); draw_rect(Rect2(c.x + 90 - 180 * _use_w, c.y + 110, 180 * _use_w, 5), GOLD)
	if not full: return
	_compass(c.x); _goals(); _weapon(it); _health()
	for i in notice.size(): _say(Vector2(EDGE, 150 + 26 * i), notice[i], 17, Color(1, 0.8, 0.45, 0.8))

func _bearing(at: Vector3) -> float:
	var d := player.global_basis.inverse() * (at - player.global_position); return atan2(d.x, -d.z)

func _compass(x: float) -> void:
	var yaw := -player.global_rotation.y; var w := 250.0
	for i in range(0, 360, 15):
		var d := wrapf(deg_to_rad(i) - yaw, -PI, PI)
		if absf(d) > 1.0: continue
		var px := x + d * w; var a := 1.0 - absf(d); var name_: String = {0: "N", 90: "E", 180: "S", 270: "W"}.get(i, "")
		if name_: _say(Vector2(px - 20, 40), name_, 19, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, 40, _bold)
		else: draw_line(Vector2(px, 28), Vector2(px, 38 if i % 45 else 42), Color(1, 1, 1, a * 0.6), 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(x, 50), Vector2(x - 6, 58), Vector2(x + 6, 58)]), GOLD)
	for g: Dictionary in stage.goals:
		if g.at == null or g.done: continue
		var d := clampf(_bearing(g.at), -1.0, 1.0); draw_circle(Vector2(x + d * w, 20), 5, GOLD)
		var cam := player.cam; var far := cam.global_position.distance_to(g.at)
		if cam.is_position_behind(g.at) or far < 2.5: continue
		var p := get_viewport().get_canvas_transform().affine_inverse() * cam.unproject_position(g.at); p = p.clamp(Vector2(40, 80), size - Vector2(40, 120)); var r := 8.0
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), Color(GOLD, 0.8)); _say(p + Vector2(-60, 28), fa("%d m" % roundi(far)), 15, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 120)
	if stage.timed: _say(Vector2(x - 60, 84), time(stage.clock), 20, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 120, _bold)

func _goals() -> void:
	var y := 54.0; var x := size.x - EDGE
	if Data.stage >= 0: _say(Vector2(x - 600, y), "مرحلهٔ %s   %s" % [fa(str(Data.stage + 1)), Data.STAGES[Data.stage].t], 17, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 600, _bold); y += 34
	if score != "": _say(Vector2(x - 600, y), score, 22, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 600); y += 34
	for g: Dictionary in stage.goals:
		var col := Color(1, 1, 1, 0.45) if g.done else Color.WHITE; var b := Rect2(x - 15, y - 14, 14, 14); draw_rect(b, Color(0, 0, 0, 0.4)); draw_rect(b, Color(col, 0.8), false, 1.5)
		if g.done: draw_polyline(PackedVector2Array([b.position + Vector2(3, 7), b.position + Vector2(6, 11), b.position + Vector2(12, 3)]), Color("7dffc0"), 2.5, true)
		_say(Vector2(x - 28 - 640, y), fa(g.t), 19, col, HORIZONTAL_ALIGNMENT_RIGHT, 640); y += 30

func _health() -> void:
	var w := 230.0; var p := Vector2(size.x - EDGE - w, size.y - 48); var h := player.health / 100.0; draw_rect(Rect2(p, Vector2(w, 9)), Color(0, 0, 0, 0.5)); draw_rect(Rect2(p + Vector2(w * (1 - h), 0), Vector2(w * h, 9)), Color.WHITE if h > 0.35 else Color(1, 0.3, 0.22))
	_say(p + Vector2(0, -10), "سلامت", 15, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_RIGHT, w)
	var tags: Array = []
	if player.crouch: tags.append("نشسته")
	if player.light.visible: tags.append("چراغ روشن")
	if stage.dark < 1.0: tags.append("در نور" if stage.light_on(player) > 0.45 else "در تاریکی")
	if tags: _say(p + Vector2(-20, 36), "   ".join(tags), 15, Color(GOLD, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, w + 20)

func _weapon(it: Grippable) -> void:
	var y := size.y - 40.0
	if it and it.capacity > 0:
		var few := it.rounds <= it.capacity / 5; var n := fa(str(it.rounds)); _say(Vector2(EDGE, y), n, 52, Color(1, 0.4, 0.3) if few else Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, _bold); var x := EDGE + _wide(n, 52, _bold) + 12
		_say(Vector2(x, y), "/ " + (fa(str(it.stock)) if it.stock >= 0 else fa(str(it.capacity))), 25, Color(1, 1, 1, 0.75)); _say(Vector2(EDGE, y - 56), Data.gun_name(it.name.to_lower() if it.name.to_lower() in ["m4", "glock", "pistol"] else "") + ("   صداخفه‌کن" if it.is_suppressed() else ""), 16, Color(1, 1, 1, 0.75))
	if not Data.values.hints or it == null: return
	var list: Array = []
	if it.capacity > 0 and it.rounds <= it.capacity / 3: list.append(["reload", "در حال تعویض خشاب" if it.reloading() else "تعویض خشاب" if it.stock != 0 else "مهمات تمام شد"])
	if it.can_suppress() and (stage.clock < 25.0 or Data.stage < 1): list.append(["suppressor", "باز کردن صداخفه‌کن" if it.get("fitted") else "بستن صداخفه‌کن"])
	if stage.dark < 1.0 and stage.clock < 25.0: list.append(["light", "چراغ‌قوه"])
	var yy := y - 96.0
	for h: Array in list: var k := Keys.now(h[0]); var w := Keys.wide(_bold, k, 26); Keys.draw(self, _bold, Vector2(EDGE + w / 2, yy), k, 26); _say(Vector2(EDGE + w + 12, yy + 7), h[1], 17, Color(1, 1, 1, 0.85)); yy -= 36
