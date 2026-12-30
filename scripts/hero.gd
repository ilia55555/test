class_name Hero
extends Soldier
## The player's character (assets/hero.glb, made by tools/build_hero.py). Alone he stands like a soldier; with `player` set he is the body
## under the first-person camera: torso and legs are seen, head and arms only cast shadows, the hands are drawn by FpsArms.

const BACK := 0.13                               ## how far the seen body stays behind the eye, so the camera is never inside it
const CURL := {"Thumb": [8.0, 18.0, 22.0], "Index": [52.0, 62.0, 40.0], "Middle": [62.0, 72.0, 45.0], "Ring": [66.0, 74.0, 45.0], "Pinky": [68.0, 74.0, 45.0]}
var player: Player
var _air := 0.0

func _load() -> void:
	var model := Models.create("hero"); model.rotation.y = PI; add_child(model); var used := ["BodyMesh", "HeadMesh", "ArmsMesh", "HandsMesh"]
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if m.name not in used: m.free(); continue
		m.extra_cull_margin = 1.0; _sk = m.get_node(m.skeleton)
		if player:
			m.layers = BodyShadow.LAYER
			if m.name == "HandsMesh": m.hide()
			elif m.name != "BodyMesh": m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var at := func(n: String) -> Vector3: return _sk.get_bone_global_rest(_sk.find_bone(n)).origin
	legs = (at.call("ThighL") as Vector3).distance_to(at.call("ShinL")) + (at.call("ShinL") as Vector3).distance_to(at.call("FootL"))
	fingers = ((at.call("Middle1L") as Vector3) + at.call("Ring1L")) / 2.0 - at.call("HandL"); thumb_side = (at.call("Index1L") as Vector3) - at.call("Pinky1L")
	var palm := fingers.cross(thumb_side).normalized(); palm *= signf(palm.dot(Vector3(-1, 0, 0))); fist = fingers * 0.80 + palm * 0.046      # the palms look at the thighs
	_grip_r = Vector3(-0.010, -0.030, 0.000); _right = [Vector3(0.10, 0.02, -1), Vector3(-0.25, 0.96, 0)]
	_grip_l = Vector3(0, 0.068, -0.235); _left = [Vector3(0.80, 0.35, -0.45), Vector3(-0.35, 0.15, -0.90)]; _low = Vector3(-0.12, -0.16, 0.17); _low_turn = Vector2(1.0, 0.45)
	for s: String in ["L", "R"]: _curl(s, palm * Vector3(1 if s == "L" else -1, 1, 1))

## Closes the fingers around a grip.
func _curl(s: String, palm: Vector3) -> void:
	for f: String in CURL:
		for j in 3:
			var b := _sk.find_bone("%s%d%s" % [f, j + 1, s]); var r := _sk.get_bone_global_rest(b); var hinge := r.basis.y.cross(palm).normalized(); var a: float = CURL[f][j]
			if s == "L" and f == "Index": a = CURL.Middle[j]
			_sk.set_bone_pose_rotation(b, (_sk.get_bone_rest(b).basis * Basis((r.basis.inverse() * hinge).normalized(), deg_to_rad(a))).get_rotation_quaternion())

func _arm() -> void:
	if player == null: super._arm()

func pose(delta: float) -> void:
	if player:
		if player.cam: _follow(delta)
	else: super.pose(delta)

static func _flip(b: Basis) -> Basis: var t := Basis(Vector3.UP, PI); return t * b * t

## From the player's space (front -Z) to the skeleton's (front +Z).
static func _in(v: Vector3) -> Vector3: return Vector3(-v.x, v.y, -v.z)

func _follow(delta: float) -> void:
	var cam := player.cam; var arms := player.arms; visible = player.visible and (player.alive() or cam.position.y > 0.9)
	var eye := _in(cam.position); var low := clampf(inverse_lerp(Player.STAND_EYE, Player.CROUCH_EYE, eye.y), 0.0, 1.0); _air = move_toward(_air, 0.0 if player.is_on_floor() else 1.0, delta * 6.0)
	var v := _in(player.global_basis.inverse() * Vector3(player.velocity.x, 0, player.velocity.z)); var pace := clampf(arms.walk_amount(), 0.0, 1.6); var dir := v.normalized() if v.length() > 0.2 else Vector3.BACK; var run := maxf(pace - 1.0, 0.0)
	# spine: hangs from the neck, which stays under the eye
	var pitch := -cam.rotation.x; var lean := 0.06 + 0.42 * low + 0.18 * run + 0.10 * clampf(pitch, 0.0, 1.0); var side := cam.rotation.z
	var chest := Basis(Vector3.BACK, -side * 0.9) * Basis(Vector3.RIGHT, lean); var hips := Basis(Vector3.BACK, -side * 0.35) * Basis(Vector3.RIGHT, lean * 0.45)
	_put("Hips", hips, Vector3.ZERO); _put("Waist", hips.slerp(chest, 0.3)); _put("Spine", hips.slerp(chest, 0.65)); _put("Chest", chest); _put("Neck", chest); _put("Head", chest)
	var want := eye + Vector3(0, -0.10, -0.07 - BACK); var move_by := want - (_pose.Head as Transform3D).origin
	if low < 0.5 and _air < 0.5: move_by.y = minf(move_by.y, (_rest.Hips as Transform3D).origin.y + 0.01)
	for n: String in ["Hips", "Waist", "Spine", "Chest", "Neck", "Head", "ThighL", "ThighR"]:
		if _pose.has(n): _pose[n] = Transform3D((_pose[n] as Transform3D).basis, (_pose[n] as Transform3D).origin + move_by)
	for n: String in ["ClavicleL", "ClavicleR"]: _put(n, chest)
	_put("Head", _flip(cam.basis)); var hip := (_pose.Hips as Transform3D).origin
	for s: String in ["L", "R"]:
		var o := 1.0 if s == "L" else -1.0; var ph := arms.walk_phase() + (PI if s == "L" else 0.0); var stride := 0.30 * pace * (1.0 - _air); var lift := maxf(-sin(ph), 0.0)
		var foot := Vector3(0.125 * o, (_rest["Foot" + s] as Transform3D).origin.y, hip.z + 0.04 + 0.10 * low + (0.05 + 0.15 * low) * o) + dir * stride * cos(ph); foot.x += hip.x * 0.6
		foot.y += lift * 0.13 * minf(pace, 1.3) + 0.16 * _air; var h := _joint_of("Thigh" + s); var up := _long("Thigh" + s, "Shin" + s); var dn := _long("Shin" + s, "Foot" + s)
		var knee := BodyShadow._joint(h, foot, up, dn, Vector3((0.15 + 0.25 * low) * o, 0, 1)); foot = BodyShadow._reach(h, foot, legs)
		_aim_bone("Thigh" + s, "Shin" + s, knee, Vector3.BACK); _aim_bone("Shin" + s, "Foot" + s, foot, Vector3.BACK)
		_put("Foot" + s, Basis(Vector3.UP, 0.10 * o) * Basis(Vector3.RIGHT, (lift * 0.45 - maxf(cos(ph), 0.0) * 0.22) * minf(pace, 1.3) + 0.5 * _air + 0.25 * low * float(s == "R")))
		# arms: from these shoulders to the hands that are seen
		var name_ := "Left" if s == "L" else "Right"; var wrist := _sk.global_transform.affine_inverse() * arms.wrist(name_)
		_hand_to(s, Transform3D(Basis.IDENTITY, wrist), Vector3(0.55 * o, -1, -0.15))
	for n: String in _pose: _sk.set_bone_global_pose(_id[n], _pose[n])
