class_name Soldier
extends Node3D
## The enemy soldier: model, gun, procedural poses (standing, walking, crouching, aiming) and a ragdoll for the end. Faces -Z.
## All poses are worked out in skeleton space, where he faces +Z and his right is -X.

const COLORS := {"cloth": [Color(0.085, 0.09, 0.10), 0.92], "sleeve": [Color(0.075, 0.08, 0.09), 0.92], "glove": [Color(0.03, 0.03, 0.033), 0.8], "mask": [Color(0.028, 0.028, 0.032), 0.95],
	"boot": [Color(0.55, 0.52, 0.5), 0.7], "gear": [Color(0.085, 0.09, 0.075), 0.85], "vest": [Color(0.07, 0.075, 0.062), 0.9], "plastic": [Color(0.022, 0.022, 0.024), 0.55], "lens": [Color(0.01, 0.012, 0.016), 0.06]}
## [bone at the start, bone at the end or extra length, radius, part]
const HITS := [["Head", 0.20, 0.115, "head"], ["Hips", "Chest", 0.17, "body"], ["Chest", "Neck", 0.19, "body"], ["UpperArmL", "ForearmL", 0.065, "limb"], ["UpperArmR", "ForearmR", 0.065, "limb"],
	["ForearmL", "HandL", 0.055, "limb"], ["ForearmR", "HandR", 0.055, "limb"], ["ThighL", "ShinL", 0.095, "limb"], ["ThighR", "ShinR", 0.095, "limb"], ["ShinL", "FootL", 0.075, "limb"], ["ShinR", "FootR", 0.075, "limb"]]
const LIMBS := [["Hips", "Spine", 0.13, 14.0, 0], ["Spine", "Chest", 0.13, 12.0, 25], ["Chest", "Neck", 0.14, 16.0, 20], ["Head", 0.2, 0.11, 5.0, 35], ["UpperArmL", "ForearmL", 0.05, 2.5, 80], ["ForearmL", "HandL", 0.04, 1.8, 60],
	["UpperArmR", "ForearmR", 0.05, 2.5, 80], ["ForearmR", "HandR", 0.04, 1.8, 60], ["ThighL", "ShinL", 0.075, 8.0, 50], ["ShinL", "FootL", 0.055, 4.0, 45], ["ThighR", "ShinR", 0.075, 8.0, 50], ["ShinR", "FootR", 0.055, 4.0, 45]]

var move := Vector3.ZERO                         ## velocity in this node's space
var crouch := 0.0                                ## 0..1
var ready_w := 0.0                               ## 0 gun lowered, 1 shouldered
var look_pitch := 0.0                            ## radians, up is positive; the gun follows while shouldered
var look_yaw := 0.0                              ## head only
var gun: Node3D
var muzzle := Vector3.ZERO                       ## in gun space
var steps := 0
var dead := false
var legs := 0.86                                 ## longest reach from hip to ankle
## left hand at rest: direction of the fingers, direction of the thumb side, centre of a closed fist from the wrist
var fingers := Vector3(0.0315, -0.0601, 0.0767)
var thumb_side := Vector3(-0.393, 0.419, 0.818)
var fist := Vector3(0.016, -0.0793, 0.0549)
var _sk: Skeleton3D
var _rest := {}                                  # bone -> global rest
var _id := {}
var _pose := {}                                  # bone -> global pose of this frame
var _phase := randf() * TAU
var _pace := 0.0
var _dir := Vector3.BACK
var _flinch := 0.0
var _kick := 0.0
var _time := randf() * 10.0
var _sim: PhysicalBoneSimulator3D
var _grip_r := Vector3(0, -0.028, 0.006)
var _grip_l := Vector3(0, 0.045, -0.28)
var _right := [Vector3(0, -0.20, -1), Vector3.UP]            # directions of fingers and thumb on the gun
var _left := [Vector3(0.55, 0.35, -0.75), Vector3(-0.75, 0.25, -0.65)]
var _low := Vector3(-0.15, -0.14, 0.25)          # the lowered gun from the chest
var _low_turn := Vector2(0.75, 0.62)
static var _mats := {}

func _ready() -> void:
	_load()
	for i in _sk.get_bone_count(): _id[_sk.get_bone_name(i)] = i; _rest[_sk.get_bone_name(i)] = _sk.get_bone_global_rest(i)
	_arm(); pose(0.0)

func _load() -> void:
	var model: Node3D = preload("res://assets/soldier/soldier.glb").instantiate(); model.rotation.y = PI; add_child(model)
	_sk = model.find_children("*", "Skeleton3D", true, false)[0]
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.extra_cull_margin = 1.0
		for i in m.mesh.get_surface_count(): m.set_surface_override_material(i, _mat(m.mesh.surface_get_material(i).resource_name))

static func _mat(n: String) -> Material:
	if _mats.has(n): return _mats[n]
	var m := StandardMaterial3D.new(); m.albedo_color = COLORS[n][0]; m.roughness = COLORS[n][1]; _mats[n] = m
	if n in ["cloth"]: m.normal_enabled = true; m.normal_texture = load("res://assets/soldier/cloth_normal.jpg"); m.albedo_color = Color(0.13, 0.135, 0.15); m.albedo_texture = load("res://assets/soldier/cloth.jpg")
	elif n == "boot": m.albedo_texture = load("res://assets/soldier/boot.jpg")
	elif n in ["sleeve", "mask", "vest", "gear", "glove"]:
		# woven cloth over the whole part
		m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * (9.0 if n != "mask" else 14.0); m.normal_enabled = true; m.normal_scale = 0.7; m.normal_texture = load("res://assets/arms/sleeve_normal.jpg"); m.albedo_texture = null
	elif n == "lens": m.metallic = 0.6
	return m

func _arm() -> void:
	if Models.has("m4"):
		var g := M4.new(); muzzle = g.muzzle
		for c in g.find_children("*", "CollisionShape3D", true, false): c.free()
		gun = g; g.set_process(false)
	else: gun = plain_rifle(); muzzle = Vector3(0, 0.075, -0.47)
	_sk.add_child(gun)
	for m: GeometryInstance3D in gun.find_children("*", "GeometryInstance3D", true, false): m.visibility_range_end = 90.0

static func plain_rifle() -> Node3D:
	var r := Node3D.new(); var steel := StandardMaterial3D.new(); steel.albedo_color = Color(0.05, 0.05, 0.055); steel.roughness = 0.45; steel.metallic = 0.6
	for p: Array in [[Vector3(0.030, 0.100, 0.042), Vector3(0, -0.026, 0.004), -23], [Vector3(0.034, 0.065, 0.22), Vector3(0, 0.055, -0.07), 0], [Vector3(0.026, 0.16, 0.058), Vector3(0, -0.045, -0.135), 10],
			[Vector3(0.042, 0.048, 0.24), Vector3(0, 0.075, -0.29), 0], [Vector3(0.016, 0.016, 0.10), Vector3(0, 0.075, -0.45), 0], [Vector3(0.03, 0.09, 0.17), Vector3(0, 0.045, 0.20), 0], [Vector3(0.026, 0.028, 0.09), Vector3(0, 0.075, 0.08), 0], [Vector3(0.028, 0.04, 0.06), Vector3(0, 0.12, -0.06), 0]]:
		var b := BoxMesh.new(); b.size = p[0]; b.material = steel; var m := MeshInstance3D.new(); m.mesh = b; m.position = p[1]; m.rotation_degrees.x = p[2]; r.add_child(m)
	return r

func muzzle_at() -> Vector3: return gun.global_transform * muzzle

func eye_at() -> Vector3: return _sk.global_transform * ((_pose.Head as Transform3D).origin + Vector3(0, 0.07, 0.08))

func chest_at() -> Vector3: return _sk.global_transform * (_pose.Chest as Transform3D).origin

func flinch() -> void: _flinch = 1.0

func kick() -> void: _kick = 1.0

func _process(delta: float) -> void:
	if not dead: pose(delta)

func pose(delta: float) -> void:
	_time += delta; _flinch = move_toward(_flinch, 0.0, delta * 3.5); _kick = move_toward(_kick, 0.0, delta * 9.0)
	var v := Vector3(-move.x, 0, -move.z); var sp := v.length()                                  # to skeleton space
	_pace = lerpf(_pace, clampf(sp / 1.7, 0.0, 2.6), 1.0 - exp(-9.0 * delta) if delta > 0.0 else 1.0)
	if sp > 0.15: _dir = _dir.lerp(v / sp, 1.0 - exp(-10.0 * delta)).normalized() if _dir.dot(v) > -0.9 * sp else v / sp; _phase += delta * (3.0 + sp * 2.0)
	steps = int(_phase / PI)
	var c := smoothstep(0.0, 1.0, crouch); var w := smoothstep(0.0, 1.0, ready_w); var run := clampf(_pace - 1.4, 0.0, 1.0); var fl := sin(_flinch * PI)
	# hips and spine
	var bob := absf(sin(_phase)) * 0.028 * minf(_pace, 1.5) * (1.0 - 0.5 * c)
	var hip_y: float = (_rest.Hips as Transform3D).origin.y - 0.045 - 0.36 * c - bob - 0.03 * w - 0.03 * run
	var yaw := lerpf(0.10, 0.52, w) * (1.0 - 0.6 * run)                                              # bladed: the left side comes forward
	var lean := 0.05 + 0.10 * w + 0.20 * c + 0.22 * run - 0.22 * fl + 0.03 * _kick * -1.0
	var hips := Basis(Vector3.UP, -yaw * 0.45) * Basis(Vector3.RIGHT, lean * 0.35)
	_put("Hips", hips, Vector3(0, hip_y, -0.03 - 0.12 * c))
	_put("Spine", Basis(Vector3.UP, -yaw * 0.7) * Basis(Vector3.RIGHT, lean * 0.8))
	var chest := Basis(Vector3.UP, -yaw) * Basis(Vector3.RIGHT, lean - look_pitch * 0.45 * w + sin(_time * 1.6) * 0.008)
	_put("Chest", chest); for n: String in ["Neck", "ClavicleL", "ClavicleR"]: _put(n, chest)
	var head := Basis(Vector3.UP, -look_yaw * (1.0 - w)) * Basis(Vector3.RIGHT, -look_pitch + 0.10 * w - 0.3 * fl) * Basis(Vector3.BACK, 0.16 * w)
	_put("Neck", chest.slerp(head, 0.5)); _put("Head", head)
	# gun: stock in the right shoulder, or held low across the body
	var sh: Vector3 = (_pose.UpperArmR as Transform3D).origin
	var aim_b := Basis(Vector3.RIGHT, -look_pitch) * Basis(Vector3.UP, PI); var up := Transform3D(aim_b, Vector3(sh.x * 0.62, sh.y - 0.005, sh.z) + aim_b * Vector3(0, -0.045, -0.255 + 0.03 * _kick))
	var sway := sin(_phase) * 0.05 * minf(_pace, 1.5)
	var low := Transform3D(Basis(Vector3.UP, _low_turn.x + sway) * Basis(Vector3.RIGHT, _low_turn.y - 0.3 * run) * Basis(Vector3.UP, PI), (_pose.Chest as Transform3D).origin + _low + Vector3(0, -bob, 0))
	var g := low.interpolate_with(up, w); gun.transform = g
	_arm_to("R", g * _grip_r, g.basis * _right[0], g.basis * _right[1], Vector3(-0.75, -1, -0.25))
	_arm_to("L", g * _grip_l, g.basis * _left[0], g.basis * _left[1], Vector3(0.55, -1, 0.0))
	# legs
	var hc := (_pose.Hips as Transform3D).origin
	for s: String in ["L", "R"]:
		var o := 1.0 if s == "L" else -1.0; var ph := _phase + (0.0 if s == "L" else PI); var stride := (0.27 + 0.10 * run) * minf(_pace, 1.7) * (1.0 - 0.35 * c)
		var foot := Vector3(0.13 * o, 0.108, -0.02 + (0.13 * w + 0.17 * c) * o) + _dir * stride * cos(ph)
		var lift := maxf(-sin(ph), 0.0); foot.y += lift * (0.10 + 0.13 * run) * minf(_pace, 1.5)
		var hip: Vector3 = (_pose["Thigh" + s] as Transform3D).origin
		var knee := BodyShadow._joint(hip, foot, _long("Thigh" + s, "Shin" + s), _long("Shin" + s, "Foot" + s), Vector3(0.22 * o + 0.25 * c * o, 0.0, 1)); foot = BodyShadow._reach(hip, foot, legs)
		_aim_bone("Thigh" + s, "Shin" + s, knee, Vector3.BACK); _aim_bone("Shin" + s, "Foot" + s, foot, Vector3.BACK)
		var tip := (lift * 0.5 - maxf(cos(ph), 0.0) * 0.25) * minf(_pace, 1.4)
		_put("Foot" + s, Basis(Vector3.UP, 0.22 * o - 0.36 * w * float(s == "R")) * Basis(Vector3.RIGHT, tip) * Basis(Vector3.UP, -0.30 * o))
	hc = hc
	for n: String in _pose: _sk.set_bone_global_pose(_id[n], _pose[n])

func _long(a: String, b: String) -> float: return (_rest[a] as Transform3D).origin.distance_to((_rest[b] as Transform3D).origin)

## Turns the bone by `turn` from its rest; placed by its parent unless `at` is given.
func _put(n: String, turn: Basis, at := Vector3.INF) -> void:
	var r: Transform3D = _rest[n]
	if at == Vector3.INF: at = _joint_of(n)
	_pose[n] = Transform3D(turn * r.basis, at)
	for k in ["ThighL", "ThighR", "UpperArmL", "UpperArmR"]:
		if _sk.get_bone_name(_sk.get_bone_parent(_id[k])) == n: _pose[k] = Transform3D((_pose[n] as Transform3D).basis, _joint_of(k))

func _joint_of(n: String) -> Vector3:
	var p := _sk.get_bone_name(_sk.get_bone_parent(_id[n])); return _placed(p) * ((_rest[p] as Transform3D).affine_inverse() * (_rest[n] as Transform3D).origin)

## Pose of a bone; one that is not posed itself follows its parent.
func _placed(n: String) -> Transform3D:
	if _pose.has(n): return _pose[n]
	var p := _sk.get_bone_name(_sk.get_bone_parent(_id[n])); return _placed(p) * (_rest[p] as Transform3D).affine_inverse() * (_rest[n] as Transform3D)

static func _fr(d: Vector3, pole: Vector3) -> Basis:
	var y := d.normalized(); var x := y.cross(pole).normalized(); return Basis(x, y, x.cross(y))

## Points the bone at `to`; `front` is where its front should look.
func _aim_bone(n: String, child: String, to: Vector3, front: Vector3) -> void:
	var r: Transform3D = _rest[n]; var d0: Vector3 = (_rest[child] as Transform3D).origin - r.origin; var at := _joint_of(n)
	_pose[n] = Transform3D(_fr(to - at, front) * _fr(d0, Vector3.BACK).inverse() * r.basis, at)

func _arm_to(s: String, grip: Vector3, fingers_to: Vector3, thumb: Vector3, hint: Vector3) -> void:
	var o := 1.0 if s == "L" else -1.0
	var m := Vector3(o, 1, 1); var hand := _fr(fingers_to, thumb) * _fr(fingers * m, thumb_side * m).inverse(); _hand_to(s, Transform3D(hand, grip - hand * (fist * m)), hint)

## `hand`: turn from the rest pose and place of the wrist.
func _hand_to(s: String, x: Transform3D, hint: Vector3) -> void:
	var hand := x.basis; var wrist := x.origin
	var sh: Vector3 = _joint_of("UpperArm" + s); var la := _long("UpperArm" + s, "Forearm" + s); var lb := _long("Forearm" + s, "Hand" + s)
	wrist = BodyShadow._reach(sh, wrist, la + lb); var elbow := BodyShadow._joint(sh, wrist, la, lb, hint)
	_aim_bone("UpperArm" + s, "Forearm" + s, elbow, Vector3.BACK); _aim_bone("Forearm" + s, "Hand" + s, wrist, Vector3.UP)
	_pose["Hand" + s] = Transform3D(hand * (_rest["Hand" + s] as Transform3D).basis, wrist)

## Ray against the body: {} or {"t": distance, "part", "at"}.
func trace(from: Vector3, dir: Vector3, most: float) -> Dictionary:
	var best := {}
	if (chest_at() - from).cross(dir).length() > 1.4: return best
	for h: Array in HITS:
		var a: Vector3 = _sk.global_transform * _sk.get_bone_global_pose(_id[h[0]]).origin
		var b: Vector3 = _sk.global_transform * _sk.get_bone_global_pose(_id[h[1]]).origin if h[1] is String else a + global_basis.y * h[1]
		var q := Geometry3D.get_closest_points_between_segments(from, from + dir * most, a, b)
		var gap := q[0].distance_to(q[1])
		if gap > h[2]: continue
		var t := from.distance_to(q[0]) - sqrt(h[2] * h[2] - gap * gap)
		if best.is_empty() or t < best.t or (h[3] == "head" and t < best.t + 0.1): best = {"t": maxf(t, 0.0), "part": h[3], "at": from + dir * maxf(t, 0.0), "bone": h[0]}
	return best

## Falls as a ragdoll, pushed at the bone that was hit.
func fall(push: Vector3, bone := "Chest") -> void:
	if dead: return
	dead = true
	_sim = PhysicalBoneSimulator3D.new(); _sk.add_child(_sim); var by := {}
	for l: Array in LIMBS:
		var p := PhysicalBone3D.new(); p.name = "Phys" + l[0]; p.bone_name = l[0]; p.mass = l[3]; p.friction = 0.95; p.collision_layer = 8; p.collision_mask = 1; p.linear_damp = 0.15; p.angular_damp = 2.5
		var r: Transform3D = _rest[l[0]]; var end: Vector3 = (_rest[l[1]] as Transform3D).origin if l[1] is String else r.origin + Vector3(0, l[1], 0)
		var d := end - r.origin; var mid := Transform3D(_fr(d, Vector3.BACK if absf(d.normalized().z) < 0.9 else Vector3.UP), (r.origin + end) / 2.0)
		p.body_offset = Transform3D(r.basis.inverse() * mid.basis, r.basis.inverse() * (mid.origin - r.origin))
		var c := CapsuleShape3D.new(); c.radius = l[2]; c.height = maxf(d.length() + l[2] * 0.6, l[2] * 2.05); var cs := CollisionShape3D.new(); cs.shape = c; p.add_child(cs)
		if l[4] > 0:
			p.joint_type = PhysicalBone3D.JOINT_TYPE_CONE; p.joint_offset = p.body_offset.affine_inverse() * Transform3D(r.basis.inverse() * mid.basis * Basis(Vector3.BACK, PI / 2), Vector3.ZERO)
			p.set("joint_constraints/swing_span", float(l[4])); p.set("joint_constraints/twist_span", 25.0)
		_sim.add_child(p); by[l[0]] = p
	_sim.active = true; _sim.physical_bones_start_simulation()
	for n: String in by: (by[n] as PhysicalBone3D).linear_velocity = global_basis * move * 0.7 + push * 0.012
	var k: PhysicalBone3D = by.get(bone, by.Chest); k.apply_central_impulse(push * minf(k.mass / 14.0, 1.0))
	# the gun drops on its own
	var x := gun.global_transform; var body := RigidBody3D.new(); body.collision_layer = 8; body.collision_mask = 1; body.mass = 3.2; var bs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(0.05, 0.16, 0.75); bs.shape = bx; bs.position = Vector3(0, 0.04, -0.12); body.add_child(bs)
	add_child(body); body.top_level = true; body.global_transform = x.orthonormalized(); gun.reparent(body); body.linear_velocity = global_basis * move * 0.6 + Vector3(0, 0.4, 0); body.angular_velocity = Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))
	await get_tree().create_timer(7.0, false).timeout
	if is_instance_valid(_sim): # the body rests: keep the pose, stop the physics
		# get_bone_global_pose() would give the pose from before the fall, so the lying one is read from the physics bodies
		var lie := {}; var inv := _sk.global_transform.affine_inverse()
		for n: String in by: var p: PhysicalBone3D = by[n]; lie[n] = (inv * p.global_transform * p.body_offset.affine_inverse()).orthonormalized()
		_sim.physical_bones_stop_simulation(); _sim.active = false; _sim.queue_free(); body.freeze = true; body.collision_layer = 0
		for i in _sk.get_bone_count(): # parents come first; the others keep their place on them
			if lie.has(_sk.get_bone_name(i)): _sk.set_bone_global_pose(i, lie[_sk.get_bone_name(i)])
