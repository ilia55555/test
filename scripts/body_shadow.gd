class_name BodyShadow
extends Node3D
## A whole person with headphones that is never seen, only its shadow. The visible arms and the gun cast their own.

const LAYER := 4                                 ## render layer that ViewSun ignores
const THIGH := 0.44
const SHIN := 0.43
const UPPER := 0.27
const FORE := 0.255
const TORSO := 0.56
const ANKLE := 0.085

@export var player: Player
var _p := {}
var _air := 0.0

func _ready() -> void:
	if Models.has("hero"): # his own body, seen when looking down
		var h := Hero.new(); h.player = player; add_child(h); set_process(false); return
	var model: Node3D = preload("res://assets/body/body.glb").instantiate()
	for n: String in ["Head", "Chest", "ThighR", "ThighL", "ShinR", "ShinL", "FootR", "FootL", "UpperArmR", "UpperArmL", "ForearmR", "ForearmL"]:
		var m := MeshInstance3D.new(); m.name = n
		m.mesh = (model.find_child(n.trim_suffix("R").trim_suffix("L"), true, false) as MeshInstance3D).mesh
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; m.layers = LAYER; add_child(m); _p[n] = m
	model.free()

func _process(delta: float) -> void:
	var cam := player.cam; var arms := player.arms
	var eye := cam.position; var low := inverse_lerp(Player.STAND_EYE, Player.CROUCH_EYE, eye.y)
	_air = move_toward(_air, 0.0 if player.is_on_floor() else 1.0, delta * 6.0)
	var move := player.global_basis.inverse() * Vector3(player.velocity.x, 0, player.velocity.z); var pace := clampf(arms.walk_amount(), 0.0, 1.6)
	var dir := move.normalized() if move.length() > 0.2 else Vector3.FORWARD

	(_p.Head as Node3D).transform = Transform3D(cam.basis, eye - cam.basis * Vector3(0, 0.17, -0.085))
	var neck := Vector3(0, eye.y - 0.17, 0.085)
	var back := lerpf(0.0, 0.30, clampf(low, 0.0, 1.0)) + 0.10 * maxf(pace - 1.0, 0.0)      # hips behind: crouched or running
	var hip := neck + Vector3(0, -sqrt(TORSO * TORSO - back * back), back)
	(_p.Chest as Node3D).transform = _frame(neck, hip, hip, Vector3.FORWARD)
	for s: String in ["R", "L"]:
		var g := 1.0 if s == "R" else -1.0
		# legs: each foot swings around its place under the body, lifted on the way forward
		var ph := arms.walk_phase() + (0.0 if s == "R" else PI); var stride := 0.30 * pace * (1.0 - _air)
		var foot := Vector3(0.105 * g, ANKLE, lerpf(neck.z, hip.z, 0.55) - 0.10 * g * (0.4 + low)) + dir * stride * cos(ph)
		foot.y += maxf(-sin(ph), 0.0) * 0.13 * minf(pace, 1.3) + 0.16 * _air
		var h := hip + Vector3(0.095 * g, -0.02, 0)
		var knee := _joint(h, foot, THIGH, SHIN, Vector3(0.12 * g, 0, -1)); foot = _reach(h, foot, THIGH + SHIN)
		(_p["Thigh" + s] as Node3D).transform = _frame(h, knee, h, Vector3.FORWARD)
		(_p["Shin" + s] as Node3D).transform = _frame(knee, foot, knee, Vector3.FORWARD)
		var pitch := (maxf(-sin(ph), 0.0) - 0.5 * maxf(cos(ph), 0.0)) * -0.45 * minf(pace, 1.3) - 0.5 * _air
		(_p["Foot" + s] as Node3D).transform = Transform3D(Basis.from_euler(Vector3(pitch, -0.12 * g, 0)), foot)
		# arms: from these shoulders to the visible hands
		var sh := (_p.Chest as Node3D).transform * Vector3(0.175 * g, 0.500, 0)
		var wrist := _reach(sh, to_local(arms.wrist("Right" if g > 0 else "Left")), UPPER + FORE)
		var elbow := _joint(sh, wrist, UPPER, FORE, Vector3(0.55 * g, -1, 0.15))
		(_p["UpperArm" + s] as Node3D).transform = _frame(sh, elbow, sh, Vector3.FORWARD)
		(_p["Forearm" + s] as Node3D).transform = _frame(elbow, wrist, elbow, Vector3.FORWARD)

static func _reach(a: Vector3, b: Vector3, most: float) -> Vector3: return a + (b - a).limit_length(most * 0.998)

static func _joint(a: Vector3, b: Vector3, la: float, lb: float, hint: Vector3) -> Vector3:
	b = _reach(a, b, la + lb)
	var to := b - a; var d := maxf(to.length(), 0.05); var dir := to / d
	var ca := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	return a + dir * ca * la + (hint - hint.dot(dir) * dir).normalized() * sqrt(1.0 - ca * ca) * la

## Part hanging from `a` (its +Y end) to `b`, front towards `fwd`.
static func _frame(a: Vector3, b: Vector3, at: Vector3, fwd: Vector3) -> Transform3D:
	var y := (a - b).normalized()
	if absf(y.dot(fwd)) > 0.98: fwd = Vector3.UP
	var z := -(fwd - fwd.dot(y) * y).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)
