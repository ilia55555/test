class_name Hud
extends Control
## Head-up display, drawn every frame.
const GRN := Color("8dffb8"); const RD := Color("ff4a3a"); const YL := Color("ffd257"); const BLU := Color("7cc8ff"); const WH := Color.WHITE
var b: Battle
var cam: Camera3D
var font: Font
var small := false
var mouse := Vector2.INF
var streaks: Array = []
var dt := .016

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; font = load("res://fonts/Vazirmatn-Bold.ttf")
	for i in 60: streaks.append([randf() * TAU, randf(), randf_range(.6, 1.4)])

func _process(d: float) -> void: dt = d; queue_redraw()
func txt(s: String, p: Vector2, c := GRN, f := 13, al := 0) -> void: # al: 0 centre, 1 left, 2 right
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, f).x; p += Vector2(-w * [.5, 0.0, 1.0][al], f * .36); draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, f, 4, Color(0, .07, .04, .6)); draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, f, c)
func ln(x1: float, y1: float, x2: float, y2: float, c := GRN, w := 1.6) -> void: draw_line(Vector2(x1, y1), Vector2(x2, y2), c, w, true)
func circ(p: Vector2, r: float, c := GRN, w := 1.6, a := 0.0, e := TAU) -> void: draw_arc(p, r, a, e, 40, c, w, true)
func box(p: Vector2, r: float, c: Color, w: float) -> void: draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), c, false, w)
func proj(p: Vector3) -> Vector2: return Vector2.INF if cam.is_position_behind(p) else cam.unproject_position(p)

func _draw() -> void:
	if not b or b.mode != "play" or not b.player.alive: return
	var p := b.player; var W := size.x; var H := size.y; var mid := size / 2; var blink := sin(b.time * 14) > 0; _streaks(mid); var c := proj(p.pos + p.fwd * 1500)
	if not c.is_finite(): c = mid
	circ(c, 9); for s: int in [-1, 1]: ln(c.x + 11 * s, c.y, c.x + 26 * s, c.y)
	ln(c.x, c.y - 18, c.x, c.y - 11)
	if b.hit_mark > 0: for s: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: draw_line(c + s * 8, c + s * 16, WH, 2.5, true)
	_ladder(p, c, H)
	# speed and altitude
	var off := minf(W * .19, 190.0) if small else 250.0; var L := mid - Vector2(off, 0); var R := mid + Vector2(off, 0)
	for q in [L, R]: draw_rect(Rect2(q - Vector2(42, 15), Vector2(84, 30)), GRN, false, 1.5)
	txt(str(int(p.speed * 2.72)), L, GRN, 18); txt("KTS", L - Vector2(0, 26), GRN, 11); txt(str(int(p.pos.y * .328) * 10), R, GRN, 18); txt("ALT FT", R - Vector2(0, 26), GRN, 11); txt("AGL %d" % (int((p.pos.y - World.ground(p.pos.x, p.pos.z)) * .328) * 10), R + Vector2(0, 27), GRN, 11)
	txt("AFTERBURNER" if p.ab else "THR %d%%" % roundi(p.throttle * 100), L + Vector2(0, 27), YL if p.ab else GRN, 11); txt("G %.1f" % p.load, L + Vector2(0, 43), RD if p.gz > .55 else (YL if p.load > p.pilot.tol else GRN), 11)
	if p.gz > .1: draw_rect(Rect2(L + Vector2(-42, 53), Vector2(84 * minf(1, p.gz), 4)), RD if p.gz > .55 else YL); draw_rect(Rect2(L + Vector2(-42, 53), Vector2(84, 4)), GRN, false, 1)
	_tape(p, W)
	for e in b.enemies: if e.alive: _enemy(e, p, mid, W, H)
	if b.tgt and b.tgt.pos.distance_to(p.pos) < 1700:
		var q := proj(b.lead(p, b.tgt))
		if q.is_finite(): var hc := RD if q.distance_to(c) < 26 else YL; circ(q, 15, hc, 2); draw_circle(q, 2, hc); draw_dashed_line(c, q, hc, 1, 5)
	var hd := Vector2(b.home.x - p.pos.x, b.home.z - p.pos.z).length()
	if hd > 1500: var q := proj(b.home); if q.is_finite() and Rect2(10, 10, W - 20, H - 20).has_point(q): circ(q, 9, BLU, 1.5); txt("REARM %.1f" % (hd / 1000), q + Vector2(0, 21), BLU, 13 if p.hp < 45 or b.cm < 3 else 10)
	_warnings(p, mid, H, blink); _radar(p, H, blink); _stores(p, W, H)
	if mouse.is_finite(): circ(mouse, 6, WH, 1.5); draw_line(mid, mouse, Color(1, 1, 1, .2), 1, true)

func _streaks(mid: Vector2) -> void:
	var k := smoothstep(240.0, 440.0, b.player.speed) * (1.0 if b.player.ab else .5)
	if k < .02: return
	var R := mid.length()
	for l in streaks:
		l[1] += dt * l[2] * (1.2 + 2.2 * k)
		if l[1] > 1: l[1] = randf_range(.35, .5); l[0] = randf() * TAU
		if l[1] > .45: var d := Vector2.from_angle(l[0]); draw_line(mid + d * l[1] * R, mid + d * R * (l[1] + (.05 + .1 * k) * l[2]), Color(.92, .96, 1, k * .2 * smoothstep(.45, .65, l[1])), 1 + l[2] * .6, true)

func _ladder(p: Aircraft, c: Vector2, H: float) -> void:
	var bank := atan2(-p.right.y, p.up.y); var pit := rad_to_deg(asin(clampf(p.fwd.y, -1, 1))); var ppd := H / cam.fov; var wl := 50.0 if small else 78.0; draw_set_transform(c, -bank); var col := Color(GRN, .55)
	for d in range(int(ceilf((pit - 14) / 10)) * 10, int(pit + 14) + 1, 10):
		var y := (pit - d) * ppd
		if absi(d) > 90 or (absf(y) < 16 and d != 0): continue
		var w := wl if d else wl * 1.7
		for s: int in [-1, 1]:
			if d < 0: draw_dashed_line(Vector2(34 * s, y), Vector2((w + 34) * s, y), col, 1.2, 7)
			else: ln(34 * s, y, (w + 34) * s, y, col, 1.2)
		if d: txt(str(d), Vector2(w + 52, y), Color(GRN, .75), 11)
	draw_set_transform(Vector2.ZERO)

func _tape(p: Aircraft, W: float) -> void:
	var h := fposmod(rad_to_deg(atan2(p.fwd.x, -p.fwd.z)), 360); var y := 40.0; var tw := minf(170, W * .2)
	for d in range(int(h / 10) * 10 - 50, int(h) + 60, 10):
		var x := W / 2 + (d - h) * tw / 45; var n := posmod(d, 360)
		if absf(x - W / 2) > tw: continue
		var col := Color(GRN, 1 - pow(absf(x - W / 2) / tw, 3)); ln(x, y + 12, x, y + (17 if n % 30 else 21), col, 1.5)
		if n % 30 == 0: txt({0: "N", 90: "E", 180: "S", 270: "W"}.get(n, str(n / 10)), Vector2(x, y), col, 12)
	draw_colored_polygon(PackedVector2Array([Vector2(W / 2, y + 22), Vector2(W / 2 - 5, y + 30), Vector2(W / 2 + 5, y + 30)]), YL)

func _enemy(e: Aircraft, p: Aircraft, mid: Vector2, W: float, H: float) -> void:
	var q := proj(e.pos); var d := e.pos.distance_to(p.pos); var T := e == b.tgt; var lk := T and b.lock >= 1; var c := RD if lk else (YL if T else GRN)
	if q.is_finite() and Rect2(8, 8, W - 16, H - 16).has_point(q):
		var r := clampf(9000 / d, 16 if T else 10, 60); box(q, r, c, 2.0 if T else 1.3); txt(e.label, q + Vector2(r + 6, 4 - r), c, 11, 1); txt("%.1f km" % (d / 1000), q + Vector2(r + 6, 18 - r), c, 11, 1)
		if T: draw_rect(Rect2(q + Vector2(-r, r + 5), Vector2(r * 2, 4)), Color(0, 0, 0, .5)); draw_rect(Rect2(q + Vector2(-r, r + 5), Vector2(r * 2 * clampf(e.hp / 100, 0, 1), 4)), GRN if e.hp > 40 else RD)
		if T and b.lock > 0:
			var m := (r + 5 + (1 - b.lock) * 90) * .8; draw_set_transform(q, PI / 4 + (1 - b.lock) * 2); box(Vector2.ZERO, m, c, 2); draw_set_transform(Vector2.ZERO)
			if lk: txt("LOCK", q - Vector2(0, r + 18), RD, 14)
	elif T:
		var l := p.to_body(e.pos - p.pos); var a := atan2(-l.y, l.x); var v := Vector2.from_angle(a); var o := mid + v * minf(W, H) * .3; var s := v.orthogonal()
		draw_colored_polygon(PackedVector2Array([o + v * 20, o - v * 8 + s * 10, o - v * 3, o - v * 8 - s * 10]), c); txt("%.1f" % (d / 1000), o - v * 26, c, 12)

func _warnings(p: Aircraft, mid: Vector2, H: float, blink: bool) -> void:
	var near := 1e9; var ir := false
	for k in b.missiles:
		if k.mine or not (k.tgt is Aircraft and k.tgt == p): continue
		var d := k.pos.distance_to(p.pos); var l := p.to_body(k.pos - p.pos); var a := atan2(l.z, l.x); circ(mid, minf(size.x, H) * .2, RD, 5, a - .22, a + .22)
		if d < near: near = d; ir = k.w.ir
	var o := Vector2(mid.x, H * .27); var f := 20 if small else 26
	if near < 1e8:
		if blink or near > 1500: txt("◄ MISSILE ►", o, RD, f); txt("HEAT   FLARE + BREAK" if ir else "RADAR   BEAM + FLARE", o + Vector2(0, 26), RD, 13)
	elif p.stalled: if blink: txt("STALL", o, RD, f)
	elif p.gz > .55 and p.loc <= 0: if blink: txt("EASE OFF  G", o, RD, f)
	elif b.pull: if blink: txt("PULL UP", o, RD, f)
	elif blink and b.enemies.any(func(e): return e.alive and e.ai.lock > .8): txt("WARNING", o, YL, 18)
	if b.msg_t > 0: txt(b.msg, Vector2(mid.x, H * .355), RD if b.msg in ["HIT", "DESTROYED"] else WH, 16 if small else 22)

func _radar(p: Aircraft, H: float, blink: bool) -> void:
	var r := 52.0 if small else 78.0; var o := Vector2(r + 16, r + 16) if small else Vector2(r + 24, H - r - 24); draw_circle(o, r, Color(0, .09, .055, .42)); var c := Color(GRN, .7); circ(o, r, c, 1.2); circ(o, r / 2, c, 1.0); ln(o.x, o.y, o.x - r * .5, o.y - r * .86, c, 1); ln(o.x, o.y, o.x + r * .5, o.y - r * .86, c, 1)
	var yaw := atan2(p.fwd.x, -p.fwd.z)
	var blip := func(v: Vector3, col: Color, s: float) -> void: var d := (Vector2(v.x - p.pos.x, v.z - p.pos.z).rotated(-yaw) / 6000).limit_length(1) * r * .95; draw_rect(Rect2(o + d - Vector2(s, s), Vector2(s, s) * 2), col)
	blip.call(b.home, BLU, 3.0)
	for e in b.enemies: if e.alive: blip.call(e.pos, YL if e == b.tgt else RD, 3.0)
	for k in b.missiles: blip.call(k.pos, WH if k.mine else (RD if blink else YL), 1.6)
	draw_colored_polygon(PackedVector2Array([o + Vector2(0, -6), o + Vector2(-4, 5), o + Vector2(4, 5)]), GRN)

func _stores(p: Aircraft, W: float, H: float) -> void:
	var x := 124.0 if small else 26.0; var n := b.left(); var f := 12 if small else 16
	txt("INTERCEPT", Vector2(x, 24), YL, f, 1); txt("TARGETS %d" % n if n else "COMPLETE", Vector2(x, 24 + f * 1.5), RD if n else GRN, f, 1)
	var w := 130.0; var y := 24 + f * 2.6; draw_rect(Rect2(x, y, w, 7), Color(0, 0, 0, .45)); draw_rect(Rect2(x, y, w * clampf(p.hp / 100, 0, 1), 7), Color("5dffa0") if p.hp > 55 else (Color("ffc53d") if p.hp > 28 else RD)); txt("ARMOR %d    %d" % [ceili(p.hp), b.score], Vector2(x, y + 19), WH, 11, 1)
	var al := 1 if small else 2; var wx := 18.0 if small else W - 24; var lh := 18.0 if small else 24.0; var wy := 134.0 if small else H - 32 - lh * (p.stores.size() + 1); f = 12 if small else 16
	txt("GUN %d" % b.ammo, Vector2(wx, wy), RD if b.ammo < 40 else GRN, f, al)
	for i in p.stores.size(): var e: Dictionary = p.stores[i]; var on := i == b.wpn; txt("%s %d%s" % [e.w.n, e.n, " ◂" if on else ""], Vector2(wx, wy + lh * (i + 1)), RD if e.n <= 0 else (YL if on else GRN), f, al)
	txt("FLR %d" % b.cm, Vector2(wx, wy + lh * (p.stores.size() + 1)), RD if b.cm < 3 else GRN, f, al)
