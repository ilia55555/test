class_name Shooter
extends Node3D
## Fires the held item: ray from the camera, bullet holes, flash, casings, recoil and sound.

signal fired(points: int)                        ## -1 when no target was hit
signal shot_at(from: Vector3, at: Vector3, loud: float)  ## for whoever can hear it
signal struck(part: String, down: bool)           ## an enemy was hit

const MAX_HOLES := 120
const RANGE := 200.0

@export var player: Player
var _cool := 0.0
var _was := false
var shots := 0
var hits := 0
var _holes: Array[MeshInstance3D] = []
var _casings: Array = []                         # [node, velocity, spin, age, landed]
var _flash: MeshInstance3D
var _light: OmniLight3D
var _flash_t := 0.0
var _mats := {}
var _brass := StandardMaterial3D.new()
var _snd := {}

func _ready() -> void:
	top_level = true; global_transform = Transform3D.IDENTITY
	for n: String in ["shot", "shot_suppressed", "hit_paper", "hit_wall", "casing", "dry", "mag_out", "mag_in", "bolt", "thread", "hit_body", "whiz", "hit_metal", "popup"]: _snd[n] = load("res://assets/sounds/%s.wav" % n)
	for n: String in ["hole_paper", "hole_wall", "flash"]:
		var m := StandardMaterial3D.new(); m.albedo_texture = load("res://assets/range/%s.png" % n); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.95; _mats[n] = m
	var fm: StandardMaterial3D = _mats.flash
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.billboard_keep_scale = true; fm.albedo_color = Color(3, 3, 3); fm.disable_fog = true
	_flash = MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.26, 0.26); q.material = fm; _flash.mesh = q
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _flash.hide(); add_child(_flash)
	_light = OmniLight3D.new(); _light.light_color = Color(1, 0.72, 0.4); _light.omni_range = 6; _light.light_cull_mask = 0xFFFFFFFF; _light.light_energy = 0.0; add_child(_light)
	_brass.albedo_color = Color(0.72, 0.52, 0.22); _brass.metallic = 0.9; _brass.roughness = 0.3

func step(delta: float, pressed: bool) -> void:
	_cool = maxf(_cool - delta, 0.0)
	var gun := player.arms.item
	if pressed and gun and gun.shoots and player.arms.is_ready() and _cool <= 0.0 and (gun.automatic or not _was):
		if gun.capacity == 0 or gun.rounds > 0: _fire(gun)
		elif not _was: cue("dry"); gun.reload()
	_was = pressed
	_flash_t -= delta
	if _flash_t <= 0.0: _flash.hide(); _light.light_energy = 0.0
	_step_casings(delta)

func _fire(gun: Grippable) -> void:
	var cam := player.cam; var quiet := gun.is_suppressed()
	_cool = 60.0 / gun.rpm
	if gun.capacity > 0: gun.rounds -= 1
	gun.shot()
	# hip fire spreads, more while moving; aimed fire goes where the sights point
	var a := player.arms.aim_amount()
	var spread := deg_to_rad(lerpf(1.1 + 0.35 * player.speed(), 0.03 + 0.12 * player.speed(), a))
	var r := spread * sqrt(randf()); var w := randf() * TAU
	var dir := cam.global_basis * Vector3(tan(r) * cos(w), tan(r) * sin(w), -1.0).normalized()
	var from := cam.global_position
	var ray := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var points := -1; shots += 1
	var most := from.distance_to(hit.position) if hit else RANGE; var foe: Enemy; var on := {}
	for e: Enemy in get_tree().get_nodes_in_group("enemy"):
		var h := e.body.trace(from, dir, most)
		if h: foe = e; on = h; most = h.t
	if foe:
		hits += 1; struck.emit(on.part, foe.wound(gun.damage * {"head": 4.0, "body": 1.0, "limb": 0.6}[on.part], on, dir))
		_puff(on.at, -dir, "body"); _play("hit_body", on.at, 0.0)
	elif hit:
		if hit.collider.has_method("hit"): points = hit.collider.hit(hit.position); hits += int(points > 0)
		impact(hit)
	shot_at.emit(from, on.at if foe else hit.position if hit else from + dir * RANGE, 9.0 if quiet else 75.0)
	var frame := gun.global_transform
	_flash.global_position = frame * gun.muzzle_point(); _flash.scale = Vector3.ONE * (0.28 if quiet else randf_range(0.8, 1.15)); _flash.show()
	_light.global_position = _flash.global_position; _light.light_energy = 0.12 if quiet else 2.2; _flash_t = 0.035
	_play("shot_suppressed" if quiet else "shot", _flash.global_position, 0.0)
	if gun.ejection != Vector3.ZERO: _eject(frame * gun.ejection, cam.global_basis)
	Keys.rumble(0.25, 0.5 * gun.recoil, 0.09); player.arms.kick(gun.recoil * lerpf(1.0, 0.6, a)); player.add_recoil(gun.recoil)
	fired.emit(points)

## Hole, dust and sound where a bullet meets something solid.
func impact(hit: Dictionary) -> void:
	var kind: String = hit.collider.get_meta("kind", "wall") if not hit.collider is ShootingTarget else "paper"
	if hit.collider.get_meta("holes", true): _hole(hit.position, hit.normal, hit.collider, kind == "paper")
	_puff(hit.position, hit.normal, kind); _play({"paper": "hit_paper", "metal": "hit_metal"}.get(kind, "hit_wall"), hit.position, -4.0)

## A shot of somebody else, from the muzzle at `from` to `to`.
func other_shot(from: Vector3, to: Vector3) -> void:
	_play("shot", from, 2.0, 24.0)
	var f := _flash.duplicate() as MeshInstance3D; add_child(f); f.global_position = from; f.scale = Vector3.ONE * randf_range(1.0, 1.5); f.show()
	var l := OmniLight3D.new(); l.light_color = _light.light_color; l.light_energy = 1.6; l.omni_range = 7; add_child(l); l.global_position = from
	var d := to - from; var streak := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.012, 0.012, minf(d.length() * 0.5, 9.0)); b.material = _tracer(); streak.mesh = b; streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(streak)
	if d.length() > 1.0: streak.global_transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT), from.lerp(to, randf_range(0.3, 0.7)))
	var ear := player.eye(); var near := Geometry3D.get_closest_point_to_segment(ear, from, to)
	if near.distance_to(ear) < 2.2 and near.distance_to(from) > 2.0: _play("whiz", near, 2.0)
	get_tree().create_timer(0.045, false).timeout.connect(func() -> void:
		for n: Node in [f, l, streak]: if is_instance_valid(n): n.queue_free())

func _tracer() -> Material:
	if not _mats.has("tracer"):
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(1.0, 0.72, 0.35, 0.55); _mats.tracer = m
	return _mats.tracer

## Sound of the hands working on the gun.
func cue(what: String) -> void: _play(what, player.arms.global_position - player.cam.global_basis.z * 0.3, -3.0)

func clear_holes() -> void:
	for h in _holes:
		if is_instance_valid(h): h.queue_free()
	_holes.clear()

func _hole(at: Vector3, n: Vector3, on: Node, paper: bool) -> void:
	var q := QuadMesh.new(); q.size = Vector2.ONE * (0.030 if paper else 0.055); q.material = _mats.hole_paper if paper else _mats.hole_wall
	var m := MeshInstance3D.new(); m.mesh = q; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; on.add_child(m)
	var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	# every hole a bit higher than the last one, so overlapping holes do not flicker
	m.global_transform = Transform3D(Basis.looking_at(-n, up) * Basis(Vector3.BACK, randf() * TAU), at + n * (0.002 if not paper else 0.0025 + 0.00001 * (_holes.size() % 60)))
	_holes.append(m)
	if _holes.size() > MAX_HOLES:
		var old: MeshInstance3D = _holes.pop_front()
		if is_instance_valid(old): old.queue_free()

func _puff(at: Vector3, n: Vector3, kind: String) -> void:
	var paper := kind == "paper"; var red := kind == "body"
	if red and not Data.values.blood: return
	var p := CPUParticles3D.new(); var b := BoxMesh.new(); b.size = Vector3.ONE * (0.006 if paper else 0.012)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.78, 0.75, 0.68) if paper else Color(0.20, 0.008, 0.008) if red else Color(0.38, 0.37, 0.35); b.material = m
	p.mesh = b; p.amount = 6 if paper else 16; p.one_shot = true; p.explosiveness = 1.0; p.lifetime = 0.5; p.direction = n; p.spread = 45
	p.initial_velocity_min = 0.6; p.initial_velocity_max = 2.6; p.scale_amount_min = 0.3; add_child(p); p.global_position = at; p.emitting = true
	p.finished.connect(p.queue_free)

func _eject(at: Vector3, view: Basis) -> void:
	var m := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 0.0032; c.bottom_radius = 0.0048; c.height = 0.044; c.radial_segments = 12; c.material = _brass
	m.mesh = c; add_child(m); m.global_transform = Transform3D(view * Basis(Vector3.RIGHT, PI / 2), at)
	var v := view * Vector3(randf_range(1.6, 2.2), randf_range(1.0, 1.6), randf_range(0.1, 0.6)) + player.velocity
	_casings.append([m, v, Vector3(randf_range(-9, 9), randf_range(12, 24), randf_range(-9, 9)), 0.0, false])

func _step_casings(delta: float) -> void:
	for c: Array in _casings.duplicate():
		var m: MeshInstance3D = c[0]; c[3] += delta
		if c[3] > 6.0: m.queue_free(); _casings.erase(c); continue
		if c[4]: continue
		c[1].y -= 9.8 * delta
		var next: Vector3 = m.global_position + c[1] * delta
		if next.y < player.position.y + 0.006:   # the floor is taken as flat around the player
			next.y = player.position.y + 0.006
			if absf(c[1].y) > 1.0:
				if c[1].y < -2.5: _play("casing", next, -8.0)
				c[1] = Vector3(c[1].x * 0.5, -c[1].y * 0.3, c[1].z * 0.5); c[2] *= 0.6
			else:
				c[4] = true; m.global_basis = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, PI / 2)
		m.global_position = next
		if not c[4]: m.global_basis = Basis(c[2].normalized(), c[2].length() * delta) * m.global_basis

func _play(what: String, at: Vector3, db: float, size := 12.0) -> void:
	var p := AudioStreamPlayer3D.new(); p.stream = _snd[what]; p.volume_db = db; p.unit_size = size; p.bus = "Effects"; p.max_db = 3.0; p.pitch_scale = randf_range(0.96, 1.04)
	add_child(p); p.global_position = at; p.play(); p.finished.connect(p.queue_free)
