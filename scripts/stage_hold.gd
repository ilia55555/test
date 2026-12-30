extends Stage
## Stage 4: hold the outpost against four waves.

const WAVES := [[["n", 4]], [["n", 4], ["e", 3]], [["n", 3], ["w", 4], ["e", 1]], [["n", 5], ["e", 4], ["w", 4]]]
const GATES := {"n": [Vector3(-8, 0, -52), Vector3(8, 0, -52), Vector3(0, 0, -54)], "e": [Vector3(50, 0, -8), Vector3(50, 0, 6), Vector3(48, 0, -18)], "w": [Vector3(-50, 0, -8), Vector3(-50, 0, 6), Vector3(-48, 0, -18)]}
var wave := 0
var _pause := 14.0
var _queue: Array = []
var _gap := 0.0
var _g: Dictionary
var _far := 0.0

func build() -> void:
	lights("dusk", -52.0, 75.0); ground(Surfaces.mat("sand"), 200); var c := Surfaces.mat("concrete"); limits = Rect2(-16, -15, 32, 30); start = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 3))
	patch(Vector2(-3.5, -70), Vector2(3.5, -8), Surfaces.mat("asphalt")); patch(Vector2(-9, -8), Vector2(9, 9), Surfaces.mat("gravel"))
	house(Rect2(-4.5, 1.0, 9, 6.5), 2.8, Surfaces.mat("stucco"), {"n": [[1.4, 1.8, 0.95, 2.1], [3.95, 1.1, 0, 2.1], [6.1, 1.8, 0.95, 2.1]], "e": [[2.2, 1.8, 0.95, 2.1]], "w": [[2.2, 1.8, 0.95, 2.1]], "s": [[4.0, 1.1, 0, 2.1]]}); lamp(Vector3(0, 2.66, 4.2), 8, 1.8); table(Vector3(-3.2, 0, 6.6)); computer(Vector3(-3.2, 0.79, 6.5)); start.origin = Vector3(0, 0.05, -1.2)
	sandbags(Vector3(-4.6, 0, -7.6), 5.0); sandbags(Vector3(4.6, 0, -7.6), 5.0); sandbags(Vector3(9.4, 0, -4.2), 5.0, 90); sandbags(Vector3(-9.4, 0, -4.2), 5.0, 90); sandbags(Vector3(9.4, 0, 4.0), 4.0, 90); sandbags(Vector3(-9.4, 0, 4.0), 4.0, 90); barrier(Vector3(0, 0, -11.5), 0, 2)
	ammo_box(Vector3(-2.4, 0, 0.2), 0); ammo_box(Vector3(6.4, 0, 5.2), 90)
	for q: Array in [[-12, -26, 20, 0], [13, -24, -15, 1], [-24, -14, 80, 2], [25, -12, 95, 3], [2, -39, 5, 2], [-27, 4, 90, 1], [28, 6, 80, 0]]: container(Vector3(q[0], 0, q[1]), q[2], [Color(0.30, 0.12, 0.08), Color(0.12, 0.22, 0.30), Color(0.20, 0.25, 0.16), Color(0.32, 0.25, 0.10)][q[3]])
	for q: Array in [[-5, -20, 0], [6, -30, 0], [-6, -32, 0], [5, -18, 0], [-18, -20, 40], [19, -20, -40], [-18, -3, 90], [18, -2, 90], [-19, 9, 90], [19, 10, 90], [-36, -6, 90], [37, -4, 90], [-14, -40, 10], [14, -41, -10]]: barrier(Vector3(q[0], 0, q[1]), q[2], 2)
	for q: Array in [[-9, -16, 1.1], [10, -15, 1.2], [-21, -26, 1.2], [22, -28, 1.1], [-33, -14, 1.2], [32, -16, 1.0], [-30, 12, 1.1], [31, 14, 1.2], [0, -26, 1.0]]: crate(Vector3(q[0], 0, q[1]), q[2], q[0] * 9)
	for q: Array in [[-13.5, -22.6], [15.8, -21.6], [-23, -9.4], [26.5, -7.5]]: barrel(Vector3(q[0], 0, q[1]))
	fence(Vector2(-60, -62), Vector2(60, -62)); fence(Vector2(-60, 34), Vector2(60, 34)); fence(Vector2(-60, -62), Vector2(-60, 34)); fence(Vector2(60, -62), Vector2(60, 34))
	for q: Array in [[-14, 16, 0], [14, 16, 0], [0, 17, 0]]: container(Vector3(q[0], 0, q[1]), q[2], Color(0.20, 0.25, 0.16))

func begin() -> void: timed = true; say("hold_start"); _g = goal("آماده شوید: موج اول در راه است")

func tick(delta: float) -> void:
	_far += delta
	if _far > 4.0: # those who attack know roughly where the player is
		_far = 0.0
		for e: Enemy in get_tree().get_nodes_in_group("enemy"): if not e.sees: e.known = player().position
	if _queue:
		_gap -= delta
		if _gap <= 0.0: var side: String = _queue.pop_front(); var at: Vector3 = (GATES[side] as Array).pick_random(); enemy([at + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))], 0, true); _gap = 1.1
		return
	if _pause > 0.0:
		_pause -= delta; _g.t = ("موج %d از %d تا %d ثانیهٔ دیگر" % [wave + 1, WAVES.size(), ceili(_pause)])
		if _pause <= 0.0: _start()
	elif alive() == 0:
		wave += 1
		if wave >= WAVES.size(): done(_g); say("hold_end"); timed = false; bonus.append(["پاسگاه حفظ شد", 800]); await get_tree().create_timer(3.0, false).timeout; finish(true); return
		_pause = 18.0; say("wave_end"); Snd.once("good", "Interface", -6.0)
	else: _g.t = "موج %d از %d   دشمن: %d" % [wave + 1, WAVES.size(), alive()]

func _start() -> void:
	say("wave%d" % (wave + 1)); Snd.once("siren", "Effects", -14.0)
	for q: Array in WAVES[wave]: for i in q[1]: _queue.append(q[0])
	_queue.shuffle(); _gap = 0.2
