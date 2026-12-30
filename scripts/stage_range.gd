extends Stage
## Stage 1: the shooting range with a short training. Also the free range (Data.stage < 0).

var target := ShootingTarget.new()
var free := false
var pops: Array[PopUp] = []
var _step := 0
var _n := 0
var _row := 0
var _g: Dictionary
var _t := 0.0
var _was := false

func build() -> void:
	free = Data.stage < 0; lights("day", 24.0, 40.0); ground(Surfaces.mat("gravel")); patch(Vector2(-6, 1), Vector2(6, 6), Surfaces.mat("concrete"))
	var c := Surfaces.mat("concrete"); limits = Rect2(-5.6, -1.5 if not free else -14.0, 11.2, 7.2 if not free else 19.7)
	solid(Vector3(12.6, 3.6, 0.3), Vector3(0, 1.8, -26), c)
	for x: float in [-6.15, 6.15]: solid(Vector3(0.3, 2.4, 32), Vector3(x, 1.2, -10), c)
	solid(Vector3(12.6, 1.2, 0.3), Vector3(0, 0.6, 6), c); var steel := Surfaces.plain("steel", Color(0.09, 0.09, 0.095), 0.5, 0.6)
	for x: float in [-5.9, -2.0, 2.0, 5.9]: solid(Vector3(0.12, 2.9, 0.12), Vector3(x, 1.45, 1.0), steel, 0, "metal"); trim(Vector3(0.10, 0.10, 5.2), Vector3(x, 2.9, 3.5), steel)
	solid(Vector3(12.4, 0.08, 5.4), Vector3(0, 2.99, 3.5), Surfaces.ribs(Color(0.20, 0.21, 0.22)), 0, "metal")
	for x: float in [-4.0, 4.0]:
		solid(Vector3(3.4, 0.06, 0.55), Vector3(x, 0.95, 0.9), Surfaces.plain("desk", Color(0.30, 0.23, 0.16), 0.7))
		for z: float in [-1.5, 1.5]: solid(Vector3(0.06, 0.93, 0.5), Vector3(x + z, 0.46, 0.9), steel, 0, "metal")
	for x: float in [-3, 0, 3]: patch(Vector2(x - 0.06 + 1.5, -25), Vector2(x + 0.06 + 1.5, 0.5), Surfaces.plain("line", Color(0.5, 0.48, 0.42), 0.9))
	target.position = Vector3(0, 0, -12); add_child(target); start = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0.6)); ammo_box(Vector3(5.2, 0, 4.6), 90)
	for q: Array in [[-3.6, -9], [3.4, -10], [-1.6, -15], [4.2, -18], [-4.0, -21]]: var p := PopUp.create(false); p.position = Vector3(q[0], 0, q[1]); add_child(p); pops.append(p); p.down.connect(_popped)
	for q: Array in [[-5.2, -7, 0.8], [5.3, -13, 1.0], [-5.1, -17, 1.0]]: crate(Vector3(q[0], 0, q[1]), q[2], 12)
	barrel(Vector3(5.4, 0, -22)); barrel(Vector3(4.9, 0, -22.6), Color(0.35, 0.10, 0.06)); sandbags(Vector3(-3.5, 0, -24.9), 4.5); sandbags(Vector3(3.5, 0, -24.9), 4.5)

func begin() -> void:
	target.scored.connect(_scored); player().shooter.fired.connect(_fired)
	if free: target.scored.connect(func(_p: int, total: int, shots: int) -> void: game.hud.score = Hud.fa("امتیاز %d    تیر %d    میانگین %.1f" % [total, shots, float(total) / maxi(shots, 1)])); target.reset(); return
	timed = true; say("range_start"); _g = goal("پنج تیر به سیبل بزنید", Vector3(0, 2.1, -12))

func _fired(_p: int) -> void:
	if _step == 2 and player().arms.aim_amount() < 0.6: _n = 0

func _scored(points: int, _total: int, _shots: int) -> void:
	if points > 0: game.hud.hit(str(points))
	if free: return
	if _step == 0 and points > 0:
		_n += 1; _g.t = "پنج تیر به سیبل بزنید  %d/5" % _n
		if _n >= 5: _go("range_reload", "خشاب را عوض کنید", null)
	elif _step == 2:
		_n = _n + 1 if points >= 7 and player().arms.aim_amount() > 0.6 else 0; _g.t = "با هدف‌گیری سه تیر پشت سر هم به دایرهٔ سیاه بزنید  %d/3" % _n
		if _n >= 3:
			if player().arms.item.can_suppress() and not player().arms.item.is_suppressed(): _go("range_quiet", "صداخفه‌کن را ببندید", null)
			else: _step = 3; _pops()

func _go(radio: String, t: String, at: Variant) -> void: done(_g); _step += 1; _n = 0; say(radio); _g = goal(t, at)

func _pops() -> void: _go("range_pop", "پنج هدف ناگهانی را بزنید", null); _t = -2.5; _row = -1

func tick(delta: float) -> void:
	var it := player().arms.item
	if free: _loose(delta); return
	match _step:
		1:
			var now := it != null and it.reloading()
			if _was and not now: _go("range_aim", "با هدف‌گیری سه تیر پشت سر هم به دایرهٔ سیاه بزنید", Vector3(0, 2.1, -12))
			_was = now
			if it and it.rounds == it.capacity and not now and _step == 1: _g.t = "یک تیر بزنید و خشاب را عوض کنید"
		3: if it and it.is_suppressed(): _pops()
		4:
			_t += delta
			if _t > 0.0 and _row < 0: _row = 0; pops[0].rise()
			if _row >= 0 and _row < pops.size() and not pops[_row].gone and not pops[_row].standing: pops[_row].rise()

func _popped(p: PopUp, head: bool) -> void:
	kills += int(not free); heads += int(head and not free); game.hud.hit("سر" if head else "بدن")
	if free: get_tree().create_timer(3.0, false).timeout.connect(func() -> void: p.gone = false); return
	_row += 1; _g.t = "پنج هدف ناگهانی را بزنید  %d/5" % _row
	if _row >= pops.size(): done(_g); say("range_end"); timed = false; await get_tree().create_timer(3.0, false).timeout; finish(true)

## Free range: now and then a target comes up.
func _loose(delta: float) -> void:
	_t += delta
	if _t > 5.0:
		_t = 0.0
		for p in pops: p.lower()
		(pops.pick_random() as PopUp).rise()

func clean() -> void: target.reset(); player().shooter.clear_holes()
