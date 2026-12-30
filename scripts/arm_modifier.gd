class_name ArmModifier
extends SkeletonModifier3D
## Two-bone arm IK, forearm twist and finger pose for one arm.

var solver: HandSolver
var target := Transform3D.IDENTITY               ## global hand frame (-Z fingers, +Y thumb)
var pose := HandSolver.relaxed()
var elbow_hint := Vector3(0.55, -1.0, 0.15)      ## for the right arm; mirrored on the left
var shoulder_shift := Vector3.ZERO               ## moves the shoulder, for the right arm; mirrored on the left
var _b := {}
var _roll := 0.0

func setup(s: HandSolver, skeleton: Skeleton3D) -> void:
	solver = s
	for n: String in ["UpperArm", "LowerArm", "LowerArmTwist", "Hand"]: _b[n] = skeleton.find_bone(s.side + n)

func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if solver == null or sk == null: return
	var s := solver.sgn
	var t := sk.global_transform.affine_inverse() * target
	var hand := Transform3D(t.basis.orthonormalized() * solver.hand_to_bone, t.origin)
	var shoulder: Vector3 = sk.get_bone_global_rest(_b.UpperArm).origin + shoulder_shift * Vector3(s, 1, 1)
	var la: float = sk.get_bone_rest(_b.LowerArm).origin.length()
	var lb: float = sk.get_bone_rest(_b.Hand).origin.length()
	var to := hand.origin - shoulder
	var d := clampf(to.length(), 0.08, la + lb - 0.0005)
	# out of reach: slide the shoulder instead of stretching the arm
	shoulder = hand.origin - to.normalized() * d
	var dir := to.normalized()
	var hint := Vector3(elbow_hint.x * s, elbow_hint.y, elbow_hint.z)
	var side_dir := (hint - hint.dot(dir) * dir).normalized()
	var ca := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var elbow := shoulder + dir * (ca * la) + side_dir * (sqrt(1.0 - ca * ca) * la)
	var n := (elbow - shoulder).cross(hand.origin - elbow).normalized()
	var upper := _frame(shoulder, elbow, n * -s)
	var lower := _frame(elbow, hand.origin, n * -s)
	# the hand roll is spread over the whole arm, so the sleeve never wrings at the wrist
	var y := lower.basis.y
	var pz := (hand.basis.z - hand.basis.z.dot(y) * y).normalized()
	var ang := lower.basis.z.signed_angle_to(pz, y)
	# stay on the same side of the half turn from frame to frame
	if absf(ang - _roll) > PI and absf(ang) > 2.4: ang += TAU * signf(_roll - ang)
	_roll = ang
	upper.basis = upper.basis * Basis(Vector3.UP, ang * 0.25)
	lower.basis = lower.basis * Basis(Vector3.UP, ang * 0.62)
	sk.set_bone_global_pose(_b.UpperArm, upper)
	sk.set_bone_global_pose(_b.LowerArm, lower)
	var tr: Transform3D = sk.get_bone_rest(_b.LowerArmTwist)
	sk.set_bone_pose_rotation(_b.LowerArmTwist, (tr.basis * Basis(Vector3.UP, ang * 0.38)).get_rotation_quaternion())
	sk.set_bone_global_pose(_b.Hand, hand)
	for f in 5:
		for j in 3: sk.set_bone_pose_rotation(solver.bones[f][j], solver.joint_basis(pose, f, j).get_rotation_quaternion())

static func _frame(a: Vector3, b: Vector3, z: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	z = (z - z.dot(y) * y).normalized()
	return Transform3D(Basis(y.cross(z), y, z), a)
