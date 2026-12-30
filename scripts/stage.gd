class_name Stage
extends Node3D
## Base of all stages: building blocks for the map, light, paths, objectives, noise and score.

signal ended(win: bool, reason: String)

var game: Game
var land := NavigationRegion3D.new()             ## everything solid goes under it
var goals: Array = []                            ## [{t, done, at (or null)}]
var uses: Array = []                             ## [{at, t, hold, f, r, on}] things for the use key
var lamps: Array = []                            ## [position, radius] for how well the player is seen at night
var start := Transform3D(Basis.IDENTITY, Vector3(0, 0, 4))
var clock := 0.0
var timed := false                               ## the clock runs and is shown
var kills := 0
var heads := 0
var bonus: Array = []                            ## [[text, points]] for the result page
var alarmed := false
var seen := 0                                    ## how often the player was spotted
var over := false
var dark := 1.0                                  ## how visible a man is without lamps
var limits := Rect2(-60, -60, 120, 120)          ## the player stays in here
var map_ready := false

func build() -> void: pass                       ## map, enemies, first goals
func begin() -> void: pass                       ## the player is in
func tick(_delta: float) -> void: pass

func player() -> Player: return game.player

func setup(g: Game) -> void:
	game = g; add_child(land); build()
	var m := NavigationMesh.new(); m.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS; m.geometry_collision_mask = 1; m.agent_radius = 0.4; m.agent_height = 1.8; m.agent_max_climb = 0.3; m.cell_size = 0.2; m.cell_height = 0.1
	NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, 0.2); NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, 0.1)
	land.navigation_mesh = m; land.bake_navigation_mesh(false); map_ready = true

func _physics_process(delta: float) -> void:
	if over: return
	if timed: clock += delta
	tick(delta)
	var p := player().position
	if not limits.has_point(Vector2(p.x, p.z)): player().position = Vector3(clampf(p.x, limits.position.x, limits.end.x), p.y, clampf(p.z, limits.position.y, limits.end.y))
	for e: Enemy in get_tree().get_nodes_in_group("fallen"):
		if not e.has_meta("looted") and e.global_position.distance_to(p) < 1.6: e.set_meta("looted", true); game.supply(20, 8, "مهمات برداشتید")

func finish(win: bool, reason := "") -> void:
	if not over: over = true; ended.emit(win, reason)

func say(ev: String, now := true) -> void: game.radio.say(ev, now)

func goal(t: String, at: Variant = null) -> Dictionary: var g := {"t": t, "done": false, "at": at}; goals.append(g); return g

func done(g: Dictionary) -> void:
	if not g.done: g.done = true; Snd.once("good", "Interface", -6.0)

func use(at: Vector3, t: String, hold: float, f: Callable, r := 1.7) -> Dictionary: var u := {"at": at, "t": t, "hold": hold, "f": f, "r": r, "on": true}; uses.append(u); return u

# ---- what enemies ask
func ray(a: Vector3, b: Vector3) -> Dictionary: return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))

func clear(a: Vector3, b: Vector3) -> bool: return ray(a, b).is_empty()

func way(a: Vector3, b: Vector3) -> PackedVector3Array: return NavigationServer3D.map_get_path(get_world_3d().navigation_map, a, b, true)

func walkable(at: Vector3) -> Vector3:
	var p := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, Vector3(at.x, 0.1, at.z)); return p if p.y < 0.6 and Vector2(p.x - at.x, p.z - at.z).length() < 3.0 else Vector3.INF

## 0..1 how well the player can be seen where he stands.
func light_on(p: Player) -> float:
	if dark >= 1.0: return 1.0
	var v := dark
	if p.light.visible: v = 0.9
	for l: Array in lamps:
		var d := p.eye().distance_to(l[0])
		if d < l[1] and clear(p.eye(), l[0]): v = maxf(v, 1.0 - pow(d / l[1], 2.0))
	return v

func noise(at: Vector3, far: float) -> void:
	for e: Enemy in get_tree().get_nodes_in_group("enemy"):
		var d := e.global_position.distance_to(at)
		if d < far * (1.0 if far > 20.0 or clear(e.eye(), at + Vector3(0, 1, 0)) else 0.55): e.hear(at, far > 20.0)

func spotted(_e: Enemy) -> void: seen += 1; say("spotted", false)
func found_body() -> void: pass
func killed(_e: Enemy, head: bool) -> void:
	kills += 1; heads += int(head)
	if randf() < 0.35: say("kill", false)

## Enemy at the first point; more points = he walks between them. `look` = yaw in degrees of a man standing guard.
func enemy(points: Array, look := 0.0, hunter := false) -> Enemy:
	var e := Enemy.new(); e.stage = self; e.round_ = points if not hunter else []; e.position = points[0]; e.facing = deg_to_rad(look); e.rotation.y = e.facing; e.hunter = hunter; add_child(e); return e

func alive() -> int: return get_tree().get_nodes_in_group("enemy").size()

# ---- light: "day", "dusk", "night", "indoor"
func lights(kind: String, yaw := 24.0, reach := 60.0) -> void:
	var g := game; var q: Dictionary = {
		"day": {"sun": 2.6, "col": Color(1, 0.97, 0.93), "pitch": -34.0, "amb": 1.35, "top": Color(0.21, 0.34, 0.54), "low": Color(0.66, 0.71, 0.76), "fog": 0.004, "dark": 1.0, "exp": 1.0},
		"dusk": {"sun": 2.3, "col": Color(1.0, 0.70, 0.45), "pitch": -15.0, "amb": 1.4, "top": Color(0.20, 0.23, 0.36), "low": Color(0.74, 0.47, 0.32), "fog": 0.007, "dark": 1.0, "exp": 1.05},
		"night": {"sun": 0.10, "col": Color(0.55, 0.68, 1.0), "pitch": -48.0, "amb": 1.0, "top": Color(0.010, 0.014, 0.026), "low": Color(0.032, 0.040, 0.062), "fog": 0.010, "dark": 0.14, "exp": 1.35}}[kind]
	dark = q.dark; g.sun.light_energy = q.sun; g.sun.light_color = q.col; g.sun.rotation_degrees = Vector3(q.pitch, yaw, 0); g.sun.directional_shadow_max_distance = reach
	g.view_sun.light_energy = q.sun * 0.92; g.view_sun.light_color = q.col; g.view_sun.rotation_degrees = Vector3(minf(q.pitch - 13.0, -30.0), yaw, 0); g.rim_energy = 1.3 if q.dark >= 1.0 else 0.05
	var e := g.env.environment; var sky: ProceduralSkyMaterial = e.sky.sky_material; sky.sky_top_color = q.top; sky.sky_horizon_color = q.low; sky.ground_horizon_color = q.low; sky.ground_bottom_color = (q.low as Color) * 0.25
	e.ambient_light_energy = q.amb; e.fog_light_color = q.low; e.fog_density = q.fog; e.tonemap_exposure = q.exp; e.glow_enabled = true; e.glow_intensity = 0.35; e.glow_bloom = 0.0

func lamp(at: Vector3, far := 9.0, power := 3.0, col := Color(1.0, 0.82, 0.58), shadow := true, down := false) -> Light3D:
	var l: Light3D
	if down:
		var s := SpotLight3D.new(); s.spot_range = far; s.spot_angle = 62.0; s.spot_angle_attenuation = 0.8; s.rotation.x = -PI / 2; l = s
	else: var o := OmniLight3D.new(); o.omni_range = far; o.omni_attenuation = 1.2; l = o
	l.light_energy = power; l.light_color = col; l.shadow_enabled = shadow; l.shadow_bias = 0.05; l.position = at; l.distance_fade_enabled = true; l.distance_fade_begin = 45.0; l.distance_fade_length = 10.0; land.add_child(l)
	var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.30, 0.06, 0.16); b.material = Surfaces.plain("bulb", col, 0.5, 0.0, 6.0); m.mesh = b; m.position = at + Vector3(0, 0.05, 0); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; land.add_child(m)
	lamps.append([at, far]); return l

func pole(at: Vector3, h := 5.0, far := 14.0) -> void:
	solid(Vector3(0.12, h, 0.12), at + Vector3(0, h / 2, 0), Surfaces.plain("steel", Color(0.09, 0.09, 0.095), 0.5, 0.6), 0.0, "metal"); lamp(at + Vector3(0, h - 0.15, 0.35), far, 9.0, Color(1.0, 0.78, 0.5), true, true)

# ---- building blocks
func solid(size: Vector3, at: Vector3, mat: Material, yaw := 0.0, kind := "wall", pitch := 0.0) -> StaticBody3D:
	var b := StaticBody3D.new(); b.collision_layer = 1; b.collision_mask = 0; b.set_meta("kind", kind)
	var m := MeshInstance3D.new(); var x := BoxMesh.new(); x.size = size; x.material = mat; m.mesh = x; b.add_child(m)
	var c := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = size; c.shape = s; b.add_child(c)
	b.position = at; b.rotation_degrees = Vector3(pitch, yaw, 0); land.add_child(b); return b

func ground(mat: Material, size := 160.0) -> void: solid(Vector3(size, 1, size), Vector3(0, -0.5, 0), mat, 0.0, "ground")

## Flat patch of another surface on the ground, for looks only.
func patch(from: Vector2, to: Vector2, mat: Material, y := 0.006) -> void:
	var m := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = Vector3(absf(to.x - from.x), 0.012, absf(to.y - from.y)); q.material = mat; m.mesh = q; m.position = Vector3((from.x + to.x) / 2, y - 0.004, (from.y + to.y) / 2); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(m)

## Straight wall from a to b with openings [[distance from a, width, bottom, top]].
func wall(a: Vector2, b: Vector2, h: float, mat: Material, holes: Array = [], thick := 0.25) -> void:
	var d := b - a; var long := d.length(); var u := d / long; var yaw := rad_to_deg(atan2(-u.y, u.x)); var x := 0.0; holes = holes.duplicate(); holes.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var piece := func(from: float, to: float, low: float, high: float) -> void:
		if to - from > 0.01 and high - low > 0.01: var c := a + u * (from + to) / 2; solid(Vector3(to - from, high - low, thick), Vector3(c.x, (low + high) / 2, c.y), mat, yaw)
	for o: Array in holes:
		piece.call(x, o[0], 0.0, h); piece.call(o[0], o[0] + o[1], 0.0, o[2]); piece.call(o[0], o[0] + o[1], o[3], h); x = o[0] + o[1]
	piece.call(x, long, 0.0, h)

## Four walls and a roof. `open`: {"n","s","e","w": holes}, distances from the west or north end.
func house(r: Rect2, h: float, mat: Material, open := {}, roof := true, inside := true) -> void:
	var p := r.position; var q := r.end; var t := 0.125
	wall(Vector2(p.x - t, p.y), Vector2(q.x + t, p.y), h, mat, open.get("n", [])); wall(Vector2(p.x - t, q.y), Vector2(q.x + t, q.y), h, mat, open.get("s", []))
	wall(Vector2(p.x, p.y + t), Vector2(p.x, q.y - t), h, mat, open.get("w", [])); wall(Vector2(q.x, p.y + t), Vector2(q.x, q.y - t), h, mat, open.get("e", []))
	if roof: solid(Vector3(r.size.x + 0.7, 0.22, r.size.y + 0.7), Vector3(r.get_center().x, h + 0.11, r.get_center().y), Surfaces.mat("concrete", Color(0.8, 0.8, 0.8)))
	if inside and roof: shade(r, h)

## Rooms get less light from the sky.
func shade(r: Rect2, h: float, power := 0.30) -> void:
	var v := ReflectionProbe.new(); v.size = Vector3(r.size.x, h + 0.2, r.size.y); v.position = Vector3(r.get_center().x, h / 2, r.get_center().y); v.interior = true; v.box_projection = true; v.ambient_mode = ReflectionProbe.AMBIENT_COLOR; v.ambient_color = Color(0.62, 0.66, 0.72) if dark >= 1.0 else Color(0.30, 0.36, 0.5); v.ambient_color_energy = power if dark >= 1.0 else 0.05; v.intensity = 0.6; v.blend_distance = 0.0; v.max_distance = 30.0; land.add_child(v)

func container(at: Vector3, yaw := 0.0, c := Color(0.16, 0.24, 0.30), open := false) -> void:
	var m := Surfaces.ribs(c); var edge := Surfaces.plain("edge" + c.to_html(), c * 0.7, 0.6, 0.2)
	if not open: solid(Vector3(6.06, 2.5, 2.4), at + Vector3(0, 1.30, 0), m, yaw, "metal")
	else:
		var b := Basis(Vector3.UP, deg_to_rad(yaw))
		for z: float in [-1.17, 1.17]: solid(Vector3(6.06, 2.5, 0.06), at + b * Vector3(0, 1.30, z), m, yaw, "metal")
		solid(Vector3(6.06, 0.06, 2.4), at + b * Vector3(0, 2.52, 0), m, yaw, "metal"); solid(Vector3(6.06, 0.08, 2.4), at + b * Vector3(0, 0.05, 0), edge, yaw, "metal")
	var bb := Basis(Vector3.UP, deg_to_rad(yaw))
	for q: Array in [[Vector3(6.12, 0.13, 0.10), Vector3(0, 2.55, 1.18)], [Vector3(6.12, 0.13, 0.10), Vector3(0, 2.55, -1.18)], [Vector3(6.12, 0.13, 0.10), Vector3(0, 0.08, 1.18)], [Vector3(6.12, 0.13, 0.10), Vector3(0, 0.08, -1.18)],
			[Vector3(0.12, 2.5, 0.12), Vector3(3.0, 1.3, 1.17)], [Vector3(0.12, 2.5, 0.12), Vector3(-3.0, 1.3, 1.17)], [Vector3(0.12, 2.5, 0.12), Vector3(3.0, 1.3, -1.17)], [Vector3(0.12, 2.5, 0.12), Vector3(-3.0, 1.3, -1.17)]]: trim(q[0], at + bb * (q[1] as Vector3), edge, yaw)

## Mesh without collision.
func trim(size: Vector3, at: Vector3, mat: Material, yaw := 0.0, pitch := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new(); var x := BoxMesh.new(); x.size = size; x.material = mat; m.mesh = x; m.position = at; m.rotation_degrees = Vector3(pitch, yaw, 0); land.add_child(m); return m

func crate(at: Vector3, s := 1.0, yaw := 0.0) -> void:
	var m := Surfaces.plain("wood", Color(0.27, 0.19, 0.115), 0.9); var e := Surfaces.plain("wood2", Color(0.20, 0.135, 0.08), 0.9); solid(Vector3.ONE * s, at + Vector3(0, s / 2, 0), m, yaw)
	var b := Basis(Vector3.UP, deg_to_rad(yaw)); var k := s * 0.5 + 0.008
	for y: float in [0.06, 0.94]:
		for q in 4: var c := b * Basis(Vector3.UP, q * PI / 2); trim(Vector3(s + 0.03, s * 0.11, 0.03), at + c * Vector3(0, s * y, k), e, yaw + q * 90)
	for q in 4: for x: float in [-0.44, 0.44]: trim(Vector3(s * 0.11, s * 0.78, 0.03), at + b * Basis(Vector3.UP, q * PI / 2) * Vector3(x * s, s * 0.5, k), e, yaw + q * 90)

func barrel(at: Vector3, c := Color(0.12, 0.17, 0.13)) -> void:
	var b := StaticBody3D.new(); b.collision_mask = 0; b.set_meta("kind", "metal"); b.set_meta("holes", false); var m := Surfaces.plain("barrel" + c.to_html(), c, 0.5, 0.35); var s := CylinderShape3D.new(); s.radius = 0.29; s.height = 0.88; var cs := CollisionShape3D.new(); cs.shape = s; b.add_child(cs)
	for q: Array in [[0.285, 0.86, 0.0], [0.30, 0.03, 0.43], [0.30, 0.03, -0.43], [0.295, 0.03, 0.15], [0.295, 0.03, -0.15]]: var x := CylinderMesh.new(); x.top_radius = q[0]; x.bottom_radius = q[0]; x.height = q[1]; x.radial_segments = 24; x.rings = 1; x.material = m; var mi := MeshInstance3D.new(); mi.mesh = x; mi.position.y = q[2]; b.add_child(mi)
	b.position = at + Vector3(0, 0.44, 0); land.add_child(b)

## Row of concrete traffic barriers.
func barrier(at: Vector3, yaw := 0.0, n := 1) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw)); var m := Surfaces.mat("concrete")
	for i in n: var c := at + b * Vector3((i - (n - 1) / 2.0) * 2.04, 0, 0); solid(Vector3(2.0, 0.28, 0.56), c + Vector3(0, 0.14, 0), m, yaw); solid(Vector3(2.0, 0.62, 0.26), c + Vector3(0, 0.59, 0), m, yaw)

## Sandbag wall: one collision box, many bags.
func sandbags(at: Vector3, long := 3.0, yaw := 0.0, h := 1.0) -> void:
	var b := StaticBody3D.new(); b.collision_mask = 0; b.set_meta("holes", false); var s := BoxShape3D.new(); s.size = Vector3(long, h, 0.42); var cs := CollisionShape3D.new(); cs.shape = s; cs.position.y = h / 2; b.add_child(cs)
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; var bag := CapsuleMesh.new(); bag.radius = 0.12; bag.height = 0.62; bag.radial_segments = 14; bag.rings = 4
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.33, 0.28, 0.20); m.roughness = 1.0; m.normal_enabled = true; m.normal_texture = load("res://assets/arms/sleeve_normal.jpg"); m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 5.0; bag.material = m; mm.mesh = bag
	var rows := int(h / 0.165); var per := int(long / 0.56); var list: Array[Transform3D] = []; var r := RandomNumberGenerator.new(); r.seed = 7
	for y in rows:
		for x in per + 1:
			var px := (x + (0.5 if y % 2 else 0.0)) * 0.56 - long / 2 + 0.05
			if px < long / 2: for z: float in [-0.10, 0.10]: list.append(Transform3D(Basis.from_euler(Vector3(0, r.randf_range(-0.08, 0.08), PI / 2 + r.randf_range(-0.05, 0.05))) * Basis.from_scale(Vector3(0.85, 1, 1.15)), Vector3(px, 0.085 + y * 0.165, z + r.randf_range(-0.02, 0.02))))
	mm.instance_count = list.size()
	for i in list.size(): mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; b.add_child(mi); b.position = at; b.rotation_degrees.y = yaw; land.add_child(b)

func table(at: Vector3, yaw := 0.0, size := Vector3(1.6, 0.76, 0.75)) -> void:
	var m := Surfaces.plain("desk", Color(0.30, 0.23, 0.16), 0.7); var steel := Surfaces.plain("steel", Color(0.09, 0.09, 0.095), 0.5, 0.6); solid(Vector3(size.x, 0.05, size.z), at + Vector3(0, size.y, 0), m, yaw); var b := Basis(Vector3.UP, deg_to_rad(yaw))
	for x: float in [-1, 1]: solid(Vector3(0.05, size.y, size.z * 0.9), at + b * Vector3(x * (size.x / 2 - 0.08), size.y / 2, 0), steel, yaw, "metal")

func shelf(at: Vector3, yaw := 0.0, long := 3.0) -> void:
	var steel := Surfaces.plain("rack", Color(0.10, 0.16, 0.26), 0.55, 0.4); var b := Basis(Vector3.UP, deg_to_rad(yaw)); var r := RandomNumberGenerator.new(); r.seed = int(at.x * 13 + at.z * 7)
	for x: float in [-1, 1]: for z: float in [-0.38, 0.38]: solid(Vector3(0.07, 2.6, 0.07), at + b * Vector3(x * (long / 2 - 0.05), 1.3, z), steel, yaw, "metal")
	for y: float in [0.25, 1.15, 2.05]:
		solid(Vector3(long, 0.05, 0.85), at + b * Vector3(0, y, 0), steel, yaw, "metal"); var x := -long / 2 + 0.4
		while x < long / 2 - 0.3:
			var s := Vector3(r.randf_range(0.35, 0.6), r.randf_range(0.3, 0.6), 0.6)
			if r.randf() < 0.75: solid(s, at + b * Vector3(x, y + 0.03 + s.y / 2, 0), Surfaces.plain("box%d" % r.randi_range(0, 2), [Color(0.36, 0.27, 0.17), Color(0.30, 0.22, 0.14), Color(0.24, 0.26, 0.24)][r.randi_range(0, 2)], 0.95), yaw + r.randf_range(-4, 4))
			x += 0.72

## Chain of fence panels along a line, for the edge of the map.
func fence(a: Vector2, b: Vector2, h := 3.0, gap: Array = []) -> void: wall(a, b, h, Surfaces.mat("concrete"), gap, 0.2)

func ammo_box(at: Vector3, yaw := 0.0, full := true) -> void:
	var g := Surfaces.plain("ammo", Color(0.13, 0.16, 0.09), 0.7, 0.2); solid(Vector3(0.95, 0.42, 0.5), at + Vector3(0, 0.21, 0), g, yaw, "metal"); trim(Vector3(1.0, 0.05, 0.55), at + Vector3(0, 0.43, 0), g, yaw)
	trim(Vector3(0.34, 0.12, 0.52), at + Vector3(0, 0.24, 0), Surfaces.plain("label", Color(0.62, 0.52, 0.16), 0.8), yaw)
	use(at + Vector3(0, 0.5, 0), "پر کردن مهمات", 0.8, func() -> void: game.refill() if full else game.supply(60, 20, "مهمات برداشتید"))

## A photo-real enough computer: screen and box.
func computer(at: Vector3, yaw := 0.0) -> void:
	var k := Surfaces.plain("black", Color(0.02, 0.02, 0.022), 0.5); var b := Basis(Vector3.UP, deg_to_rad(yaw)); trim(Vector3(0.56, 0.34, 0.03), at + b * Vector3(0, 0.30, 0), k, yaw); trim(Vector3(0.05, 0.16, 0.05), at + b * Vector3(0, 0.08, -0.03), k, yaw)
	trim(Vector3(0.52, 0.30, 0.004), at + b * Vector3(0, 0.30, 0.017), Surfaces.plain("screen", Color(0.10, 0.45, 0.60), 0.3, 0.0, 1.6), yaw); trim(Vector3(0.44, 0.02, 0.15), at + b * Vector3(0, 0.02, 0.24), k, yaw)
