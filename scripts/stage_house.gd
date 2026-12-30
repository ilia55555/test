extends Stage
## Stage 2: the kill house. Pop-up gunmen and civilians in six rooms, against the clock.

const FINE := 5.0                                ## seconds for a civilian
var rooms: Array = []                            ## [Rect2, [targets], visited]
var civils := 0
var left := 0
var _g: Dictionary
var _out: Dictionary

func build() -> void:
	lights("day", 32.0, 45.0); ground(Surfaces.mat("gravel")); var c := Surfaces.mat("concrete"); var s := Surfaces.mat("stucco"); limits = Rect2(-9.5, -26, 19, 35); start = Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 5.5))
	patch(Vector2(-8, -20), Vector2(8, 0), c); fence(Vector2(-10, -27), Vector2(-10, 9)); fence(Vector2(10, -27), Vector2(10, 9)); fence(Vector2(-10, 9), Vector2(10, 9)); fence(Vector2(-10, -27), Vector2(10, -27))
	var H := 2.7; var D := 2.1; var W := 1.05                                     # the house: x -8..8, z -20..0; corridor in the middle
	house(Rect2(-8, -20, 16, 20), H, s, {"s": [[7.5, 1.25, 0.0, D], [2.6, 1.3, 0.95, D], [12.2, 1.3, 0.95, D]], "n": [[3.4, 1.2, 0.0, D], [11.5, 1.6, 0.95, D]], "w": [[2.6, 1.4, 0.95, D], [9.0, 1.4, 0.95, D], [15.5, 1.4, 0.95, D]], "e": [[2.6, 1.4, 0.95, D], [9.0, 1.4, 0.95, D], [15.5, 1.4, 0.95, D]]}, true, false)
	wall(Vector2(-1.5, 0), Vector2(-1.5, -14), H, s, [[3.0, W, 0, D], [9.6, W, 0, D]], 0.16); wall(Vector2(1.5, 0), Vector2(1.5, -14), H, s, [[4.4, W, 0, D], [11.2, W, 0, D]], 0.16)
	wall(Vector2(-8, -7), Vector2(-1.5, -7), H, s, [[1.2, W, 0, D]], 0.16); wall(Vector2(1.5, -7), Vector2(8, -7), H, s, [], 0.16); wall(Vector2(-8, -14), Vector2(8, -14), H, s, [[7.4, 1.25, 0, D]], 0.16); wall(Vector2(2.2, -20), Vector2(2.2, -14), H, s, [[2.0, W, 0, D]], 0.16)
	shade(Rect2(-8, -20, 16, 20), H, 0.42)
	for q: Array in [[-4.8, -3.5], [4.8, -3.5], [-4.8, -10.5], [4.8, -10.5], [-3.0, -17], [5.2, -17], [0, -4], [0, -11]]: lamp(Vector3(q[0], H - 0.14, q[1]), 6.5, 1.5, Color(1.0, 0.93, 0.82), absf(q[0]) > 1.0)
	table(Vector3(-6.6, 0, -2.0), 90); crate(Vector3(-3.0, 0, -6.1), 0.9); table(Vector3(5.6, 0, -5.9)); shelf(Vector3(7.2, 0, -2.6), 90, 2.4); crate(Vector3(2.3, 0, -0.8), 0.7, 8)
	shelf(Vector3(-7.3, 0, -10.6), 90); table(Vector3(-4.0, 0, -13.2)); barrel(Vector3(-2.2, 0, -7.6)); crate(Vector3(6.8, 0, -8.0), 1.0, 5); crate(Vector3(6.9, 1.0, -8.0), 0.6, 20); table(Vector3(4.6, 0, -12.9)); crate(Vector3(-7.2, 0, -19.0), 1.1); barrel(Vector3(1.5, 0, -19.3)); table(Vector3(6.6, 0, -18.8), 0)
	sandbags(Vector3(-5.5, 0, 4.0), 3.0); barrier(Vector3(6.0, 0, 3.5), 15); ammo_box(Vector3(-2.4, 0, 6.6), 20)
	# rooms with their targets: x, z, yaw, civilian
	for q: Array in [[Rect2(-8, -7, 6.5, 7), [[-6.8, -6.2, 45, false], [-2.4, -1.0, -90, true], [-7.3, -3.6, 90, false]]], [Rect2(1.5, -7, 6.5, 7), [[6.9, -1.0, -135, false], [3.0, -6.3, 20, false]]], [Rect2(-8, -14, 6.5, 7), [[-6.6, -13.2, 40, false], [-2.6, -13.1, 0, true], [-5.8, -8.0, 150, false]]],
			[Rect2(1.5, -14, 6.5, 7), [[7.2, -13.0, -40, false], [2.3, -7.7, 160, true], [7.0, -9.4, -80, false]]], [Rect2(-8, -20, 10.2, 6), [[-6.4, -17.4, 60, false], [0.8, -18.9, -20, false], [-2.4, -19.2, 10, true]]], [Rect2(2.2, -20, 5.8, 6), [[7.2, -15.2, -100, false], [4.4, -19.0, 0, false]]]]:
		var list := []
		for t: Array in q[1]: var p := PopUp.create(t[3]); p.position = Vector3(t[0], 0, t[1]); p.rotation_degrees.y = t[2]; add_child(p); p.down.connect(_down); list.append(p); left += int(not t[3])
		rooms.append([q[0], list, false])
	var last := PopUp.create(false); last.position = Vector3(0, 0, -13.4); add_child(last); last.down.connect(_down); rooms.append([Rect2(-1.5, -7, 3, 5.5), [last], false]); left += 1

func begin() -> void: say("house_start"); _g = goal("همهٔ هدف‌های مسلح را بزنید", Vector3(0, 1.6, 0)); _count()

func _count() -> void: _g.t = "هدف‌های مسلح باقی‌مانده: %d" % left

func tick(_d: float) -> void:
	var p := player().position
	if not timed and left > 0 and p.z < -0.1: timed = true; _g.at = null
	for r: Array in rooms:
		if not r[2] and (r[0] as Rect2).grow(0.45 if (r[0] as Rect2).size.x > 4 else 0.0).has_point(Vector2(p.x, p.z)):
			r[2] = true
			for t: PopUp in r[1]: get_tree().create_timer(randf_range(0.05, 0.45), false).timeout.connect(t.rise)
	if left == 0 and _out and p.z < -20.4: done(_out); timed = false; _end()

func _down(t: PopUp, head: bool) -> void:
	if t.civil:
		civils += 1; clock += FINE; game.hud.flash("غیرنظامی!  +۵ ثانیه", true); say("house_civil")
		if civils >= 3: say("house_fail"); finish(false, "سه غیرنظامی زده شد")
		return
	left -= 1; kills += 1; heads += int(head); game.hud.hit("سر" if head else "بدن"); _count()
	if left == 0: done(_g); say("house_end"); _out = goal("از در پشتی خارج شوید", Vector3(-4.0, 1.4, -20))

func _end() -> void:
	if civils == 0: bonus.append(["بدون تلفات غیرنظامی", 500])
	else: bonus.append(["تلفات غیرنظامی", -300 * civils])
	await get_tree().create_timer(1.2, false).timeout; finish(true)
