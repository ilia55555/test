extends Stage
## Stage 5: get into the store at night, copy the data and leave. Quiet work is rewarded; the alarm brings more men.

var _data: Dictionary
var _g: Dictionary
var _back: Dictionary
var _fight := 0.0
var _late := 0.0
var _bodies := 0

func build() -> void:
	lights("night", -30.0, 50.0); ground(Surfaces.mat("asphalt")); var c := Surfaces.mat("concrete"); var s := Surfaces.mat("stucco"); limits = Rect2(-29, -53, 58, 66); start = Transform3D(Basis.from_euler(Vector3(0, 0.3, 0)), Vector3(18, 0.05, 11))
	patch(Vector2(-30, 3), Vector2(30, 14), Surfaces.mat("grass")); fence(Vector2(-30, 3), Vector2(30, 3), 2.8, [[28.0, 4.0, 0, 2.8], [50.5, 1.2, 0, 2.0]]); fence(Vector2(-30, -54), Vector2(30, -54)); fence(Vector2(-30, -54), Vector2(-30, 14)); fence(Vector2(30, -54), Vector2(30, 14)); fence(Vector2(-30, 14), Vector2(30, 14))
	# the store: x -14..14, z -44..-20, office in the north-west corner
	house(Rect2(-14, -44, 28, 24), 4.6, c, {"s": [[11.5, 5.0, 0, 3.6], [23.5, 1.1, 0, 2.1]], "e": [[3.0, 1.1, 0, 2.1], [12, 3.0, 2.4, 3.6]], "w": [[14.0, 1.1, 0, 2.1], [4.0, 1.8, 1.1, 2.2]], "n": [[18.0, 1.2, 0, 2.1]]})
	wall(Vector2(-14, -36), Vector2(-5, -36), 2.8, s, [[6.6, 1.05, 0, 2.1], [1.6, 2.4, 1.0, 2.1]], 0.16); wall(Vector2(-5, -44), Vector2(-5, -36), 2.8, s, [[4.6, 1.05, 0, 2.1]], 0.16); solid(Vector3(9.2, 0.14, 8.2), Vector3(-9.5, 2.87, -40), s)
	table(Vector3(-11.8, 0, -42.6)); computer(Vector3(-11.8, 0.79, -42.7)); shelf(Vector3(-13.3, 0, -39.0), 90, 2.4)
	for i in 3: solid(Vector3(0.62, 2.0, 0.8), Vector3(-7.6 + i * 0.68, 1.0, -43.3), Surfaces.plain("black", Color(0.02, 0.02, 0.022), 0.5), 0, "metal"); trim(Vector3(0.04, 0.02, 0.01), Vector3(-7.6 + i * 0.68, 1.5, -42.89), Surfaces.plain("led", Color(0.1, 0.9, 0.3), 0.5, 0, 5))
	for z: float in [-26.0, -30.0]:
		for x: float in [-8.0, 0.0, 8.0]: shelf(Vector3(x, 0, z), 0, 5.0)
	shelf(Vector3(3.0, 0, -38.5), 0, 5.0); shelf(Vector3(10.0, 0, -38.5), 0, 5.0); crate(Vector3(12.5, 0, -42.4), 1.2); crate(Vector3(11.2, 0, -42.6), 1.0, 12); crate(Vector3(-12.6, 0, -22), 1.2, 6); barrel(Vector3(13.2, 0, -22)); barrel(Vector3(-3.6, 0, -43))
	lamp(Vector3(-9.5, 2.7, -40), 6.5, 1.8, Color(0.80, 0.90, 1.0)); lamp(Vector3(0, 4.4, -23), 9, 3.0, Color(1.0, 0.85, 0.62), true, true); lamp(Vector3(6, 4.4, -34.5), 8.5, 2.6, Color(1.0, 0.85, 0.62), true, true); lamp(Vector3(-9, 4.4, -33), 8, 2.2, Color(1.0, 0.85, 0.62), true, true)
	pole(Vector3(-2.4, 0, 1.5)); pole(Vector3(-20, 0, -12)); pole(Vector3(6.0, 0, -14.5)); pole(Vector3(20.5, 0, -30)); pole(Vector3(-22, 0, -38))
	house(Rect2(4.0, -3.5, 4, 3.5), 2.6, s, {"w": [[1.2, 1.0, 0, 2.1]], "s": [[1.0, 1.8, 0.95, 2.0]], "n": [[1.0, 1.8, 0.95, 2.0]]}); lamp(Vector3(6, 2.45, -1.8), 5, 1.2, Color(1, 0.8, 0.55))
	for q: Array in [[22.5, -5, 88, 0], [16, -9.5, 0, 1], [24, -17.5, 90, 2], [-12, -4, 5, 1], [-24, -4, 90, 3], [-25, -22, 85, 0], [-12, -13.5, 0, 2], [23, -42, 90, 1], [18, -49.5, 0, 3], [-6, -49.5, 0, 0]]: container(Vector3(q[0], 0, q[1]), q[2], [Color(0.30, 0.12, 0.08), Color(0.12, 0.22, 0.30), Color(0.20, 0.25, 0.16), Color(0.32, 0.25, 0.10)][q[3]], q[3] == 2)
	for q: Array in [[11, -5.5, 1.1], [12.2, -6, 0.9], [-4.5, -9, 1.2], [-3.1, -9.4, 0.9], [19, -22, 1.2], [18.6, -36, 1.0], [-18, -30, 1.1], [-19.4, -44, 1.2], [6, -49, 1.1]]: crate(Vector3(q[0], 0, q[1]), q[2], q[0] * 11)
	for q: Array in [[17.8, -20.5], [9.4, -17.6], [-17, -16.0], [-1.6, -17.8], [16.2, -44.6]]: barrel(Vector3(q[0], 0, q[1]))
	barrier(Vector3(1.5, 0, -11.5), 0, 2); barrier(Vector3(-20, 0, -48), 90); ammo_box(Vector3(12.9, 0, -34), 90, false)
	enemy([Vector3(0.5, 0, 0)], 180); enemy([Vector3(8.5, 0, -12), Vector3(20, 0, -13.2), Vector3(19, 0, -2.5), Vector3(10, 0, -2.0)]); enemy([Vector3(-8, 0, -9), Vector3(-19, 0, -9), Vector3(-19, 0, -26), Vector3(-17, 0, -12)]); enemy([Vector3(3, 0, -17)], 180)
	enemy([Vector3(-4, 0, -23), Vector3(4.2, 0, -28), Vector3(4, 0, -34.5), Vector3(-10, 0, -34)]); enemy([Vector3(11.5, 0, -23), Vector3(12.4, 0, -35.5), Vector3(6, 0, -41.5)]); enemy([Vector3(-9, 0, -39.5)], 0); enemy([Vector3(19.5, 0, -26), Vector3(20, 0, -46), Vector3(5, 0, -47)]); enemy([Vector3(-18, 0, -34), Vector3(-17, 0, -50), Vector3(-17, 0, -38)])

func begin() -> void:
	timed = true; say("night_start"); Snd.loop("wind", 0.10); _g = goal("اطلاعات را از رایانهٔ دفتر انبار کپی کنید", Vector3(-11.8, 1.2, -42.6)); goal("اختیاری: شناسایی نشوید")
	_data = use(Vector3(-11.8, 0.95, -42.4), "کپی اطلاعات", 5.0, _copy, 1.9)

func _copy() -> void: _data.on = false; done(_g); say("night_data"); _back = goal("از دروازهٔ جنوبی خارج شوید", Vector3(0, 1.5, 6))

func tick(delta: float) -> void:
	var fighting := get_tree().get_nodes_in_group("enemy").any(func(e: Enemy) -> bool: return e.state == Enemy.FIGHT)
	_fight = _fight + delta if fighting else 0.0
	if _fight > 4.0: alarm()                                                      # long enough to reach for the radio
	if _late > 0.0:
		_late -= delta
		if _late <= 0.0:
			for q: Array in [[-1, 0], [1, -3], [-27, -50], [27, -52], [-26, -10]]:
				if Vector3(q[0], 0, q[1]).distance_to(player().position) > 14.0: enemy([walkable(Vector3(q[0], 0, q[1]))], 0, true)
	if alarmed and fmod(clock, 5.0) < delta:
		for e: Enemy in get_tree().get_nodes_in_group("enemy"):
			if e.state != Enemy.FIGHT: e.hear(player().position + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10)), true)
	if _back and player().position.z > 5.0:
		done(_back); timed = false
		if seen == 0 and not alarmed: done(goals[1]); bonus.append(["بدون شناسایی", 1500]); say("night_ghost")
		else: say("end")
		finish(true)

func found_body() -> void:
	_bodies += 1
	if _bodies >= 2: alarm()

func alarm() -> void:
	if alarmed: return
	alarmed = true; say("alarm"); Snd.loop("siren", 0.22); _late = 9.0; bonus.append(["آژیر روشن شد", -300]); get_tree().create_timer(16.0, false).timeout.connect(func() -> void: Snd.loop("siren", 0.0))
