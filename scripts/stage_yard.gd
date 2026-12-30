extends Stage
## Stage 3: a guarded compound. Take the papers from the main building and get back to the gate.

var _docs: Dictionary
var _g: Dictionary
var _back: Dictionary
var _more := false

func build() -> void:
	lights("day", 38.0, 75.0); ground(Surfaces.mat("gravel")); var c := Surfaces.mat("concrete"); var s := Surfaces.mat("stucco"); limits = Rect2(-31, -61, 62, 75); start = Transform3D(Basis.IDENTITY, Vector3(1.5, 0.05, 12))
	patch(Vector2(-4, -44), Vector2(4, 16), Surfaces.mat("asphalt")); patch(Vector2(-24, -30), Vector2(24, -23), Surfaces.mat("asphalt"), 0.004)
	fence(Vector2(-32, 2), Vector2(32, 2), 3.0, [[28.5, 7.0, 0, 3.0]]); fence(Vector2(-32, -62), Vector2(32, -62)); fence(Vector2(-32, -62), Vector2(-32, 15)); fence(Vector2(32, -62), Vector2(32, 15)); fence(Vector2(-32, 15), Vector2(32, 15))
	for x: float in [-3.8, 3.8]: solid(Vector3(0.7, 3.5, 0.7), Vector3(x, 1.75, 2), c)
	# guard house, two halls, the main building
	house(Rect2(5.5, -4.5, 5, 4), 2.7, s, {"w": [[1.4, 1.0, 0, 2.1]], "s": [[1.6, 1.8, 0.95, 2.1]], "n": [[1.6, 1.8, 0.95, 2.1]]}); table(Vector3(9.4, 0, -2.5), 90)
	house(Rect2(-25, -21, 14, 13), 3.8, c, {"e": [[4.5, 3.6, 0, 3.0]], "s": [[2.0, 1.1, 0, 2.1], [6.5, 2.2, 1.1, 2.3]], "n": [[5.5, 1.1, 0, 2.1]]}); shelf(Vector3(-22, 0, -14.5), 0, 4.0); shelf(Vector3(-22, 0, -17.5), 0, 4.0); crate(Vector3(-14.5, 0, -10.2), 1.2, 10); crate(Vector3(-16.2, 0, -10.0), 1.0); barrel(Vector3(-13, 0, -19.8)); lamp(Vector3(-18, 3.5, -14.5), 11, 2.2)
	house(Rect2(13, -50, 13, 17), 3.8, c, {"w": [[5.5, 3.6, 0, 3.0]], "s": [[8.5, 1.1, 0, 2.1]], "n": [[4.0, 2.4, 1.1, 2.3]]}); shelf(Vector3(22.5, 0, -38), 90, 4.0); shelf(Vector3(22.5, 0, -45), 90, 4.0); crate(Vector3(15.0, 0, -35.2), 1.2); crate(Vector3(17, 0, -48), 1.0, 20); lamp(Vector3(19, 3.5, -41), 12, 2.2)
	house(Rect2(-12, -58, 18, 13), 3.0, s, {"s": [[8.4, 1.4, 0, 2.2], [2.4, 1.8, 0.95, 2.2], [13.4, 1.8, 0.95, 2.2]], "e": [[4.2, 1.1, 0, 2.1]], "w": [[3.0, 1.6, 0.95, 2.2], [8.5, 1.6, 0.95, 2.2]], "n": [[2.0, 1.6, 0.95, 2.2], [13.5, 1.6, 0.95, 2.2]]})
	wall(Vector2(-12, -51.5), Vector2(6, -51.5), 3.0, s, [[2.0, 1.05, 0, 2.1], [14.2, 1.05, 0, 2.1]], 0.16); wall(Vector2(-4.5, -58), Vector2(-4.5, -51.5), 3.0, s, [[3.0, 1.05, 0, 2.1]], 0.16); wall(Vector2(-6, -51.5), Vector2(-6, -45), 3.0, s, [[3.4, 1.05, 0, 2.1]], 0.16)
	for q: Array in [[-9, -48], [0, -48], [-8, -55], [1, -55]]: lamp(Vector3(q[0], 2.86, q[1]), 8, 1.7, Color(1.0, 0.92, 0.80))
	table(Vector3(-9.5, 0, -56.4)); computer(Vector3(-9.9, 0.79, -56.5)); trim(Vector3(0.24, 0.03, 0.32), Vector3(-9.0, 0.80, -56.3), Surfaces.plain("paper", Color(0.75, 0.70, 0.52), 0.9), 12); shelf(Vector3(-5.2, 0, -54.6), 90, 2.4); table(Vector3(3.5, 0, -47), 90); crate(Vector3(-10.8, 0, -46.2), 1.0, 5); table(Vector3(2.5, 0, -56.8))
	# the yard
	container(Vector3(-9.5, 0, -4.5), 12, Color(0.30, 0.12, 0.08)); container(Vector3(9.5, 0, -13), 90, Color(0.12, 0.22, 0.30)); container(Vector3(13.2, 0, -16.5), 0, Color(0.20, 0.25, 0.16), true); container(Vector3(19.5, 0, -8), 75, Color(0.32, 0.25, 0.10)); container(Vector3(-9, 0, -36), 90, Color(0.12, 0.22, 0.30)); container(Vector3(-15.5, 0, -38.5), 0, Color(0.30, 0.12, 0.08), true); container(Vector3(-23, 0, -47), 82, Color(0.20, 0.25, 0.16)); container(Vector3(-22.5, 0, -29), 0, Color(0.32, 0.25, 0.10))
	barrier(Vector3(-1.4, 0, -9), 0, 2); barrier(Vector3(2.4, 0, -18), 0, 2); barrier(Vector3(-2.0, 0, -32), 8, 2); barrier(Vector3(6.5, 0, -29), 90); sandbags(Vector3(-4.8, 0, -42.2), 3.2); sandbags(Vector3(3.6, 0, -42.2), 3.2); sandbags(Vector3(-6.0, 0, -23.5), 3.0, 90); sandbags(Vector3(7.5, 0, -36), 3.0, 0)
	for q: Array in [[4.8, -7.0, 1.0], [5.9, -7.3, 0.8], [-6.2, -14, 1.2], [-6.0, -15.4, 0.9], [9, -24, 1.0], [-14, -26, 1.2], [18, -24, 1.0], [19.1, -24.3, 1.2], [10, -40.5, 1.1], [27, -30, 1.2], [-28, -10, 1.1]]: crate(Vector3(q[0], 0, q[1]), q[2], q[0] * 7)
	for q: Array in [[11.4, -19.6], [12.1, -19.9], [-12.3, -24.0], [8.2, -44.0], [-27, -33], [26, -20]]: barrel(Vector3(q[0], 0, q[1]), Color(0.12, 0.17, 0.13) if q[0] > 0 else Color(0.35, 0.10, 0.06))
	ammo_box(Vector3(7.4, 0, -1.2), 0, false); ammo_box(Vector3(-24, 0, -9.2), 0, false); ammo_box(Vector3(5.0, 0, -46.0), 0, false)
	enemy([Vector3(3, 0, -5), Vector3(-5, 0, -11), Vector3(-1, 0, -21)]); enemy([Vector3(8, 0, -8.5), Vector3(15, 0, -11.5), Vector3(16, 0, -20), Vector3(5, 0, -21)]); enemy([Vector3(-18, 0, -12)], -90); enemy([Vector3(-9.0, 0, -27), Vector3(-20, 0, -24), Vector3(-28, 0, -20)]); enemy([Vector3(11, 0, -27), Vector3(24, 0, -27), Vector3(11, 0, -31.5)])
	enemy([Vector3(17, 0, -40)], 90); enemy([Vector3(-1.5, 0, -40)], 180); enemy([Vector3(-16, 0, -33), Vector3(-16, 0, -44), Vector3(-7, 0, -41)]); enemy([Vector3(-2, 0, -48.5), Vector3(3, 0, -54), Vector3(-1, 0, -56)]); enemy([Vector3(-8.5, 0, -53.5)], 180)

func begin() -> void:
	timed = true; say("yard_start"); _g = goal("مدارک را از ساختمان اصلی بردارید", Vector3(-9.0, 1.1, -56.3)); goal("اختیاری: همهٔ نگهبان‌ها را از کار بیندازید")
	_docs = use(Vector3(-9.0, 0.9, -56.3), "برداشتن مدارک", 1.2, _take)

func _take() -> void:
	_docs.on = false; done(_g); Snd.once("good"); say("yard_docs"); _back = goal("به دروازه برگردید", Vector3(0, 1.5, 6)); _more = true
	for q: Array in [[19, -42], [21, -36], [-16, -12], [-20, -10]]:
		if Vector2(q[0], q[1]).distance_to(Vector2(player().position.x, player().position.z)) > 18.0: enemy([Vector3(q[0], 0, q[1])], 0, true)
	get_tree().create_timer(4.0, false).timeout.connect(func() -> void: say("yard_more", false))

func killed(e: Enemy, head: bool) -> void:
	super.killed(e, head)
	if alive() == 0:
		if not goals[1].done: done(goals[1]); bonus.append(["محوطه پاک شد", 700])
		if not _more: say("yard_clear")

func tick(_d: float) -> void:
	if _back and player().position.z > 5.0: done(_back); say("end"); timed = false; finish(true)
