class_name HandSolver
extends RefCounted
## Finger kinematics of one hand plus the solver that closes it around ANY collision shape.
##
## Hand frame used by grip markers: -Z = fingers, +Y = thumb side.
## The palm faces -X on the right hand and +X on the left hand.

enum Style { POWER, TRIGGER, PINCH }

const FINGERS: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Pinky"]
## Collision radius of every phalanx (glove radius minus ~1 mm of padding squash).
const RADII := [[0.0130, 0.0100, 0.0078], [0.0078, 0.0080, 0.0068], [0.0076, 0.0079, 0.0068],
	[0.0072, 0.0075, 0.0064], [0.0064, 0.0066, 0.0060]]
const SIZE := 0.93                               ## hand scale, same as in tools/build_rig.py; lengths below are for 1.0
const TIP_EXTRA := 0.004
## Joint angles in degrees: fully open -> fully closed.
const OPEN := [[-6.0, -8.0, -8.0], [-10.0, 0.0, 0.0], [-10.0, 0.0, 0.0], [-10.0, 0.0, 0.0], [-10.0, 0.0, 0.0]]
const CLOSED := [[26.0, 52.0, 68.0], [82.0, 100.0, 62.0], [84.0, 102.0, 62.0], [86.0, 102.0, 62.0], [88.0, 100.0, 62.0]]
const STEPS := 64
const PALM_CENTER := Vector3(0.0, 0.0, -0.078)
const PALM_SURFACE := 0.0215

var side: String
var sgn: float                                   # +1 right, -1 left
var bones: Array = []                            # [finger][joint] -> bone index
var rests: Array = []                            # rest transforms, finger roots relative to the hand
var hand_to_bone: Basis                          # hand frame -> hand bone axes

func _init(skeleton: Skeleton3D, hand_side: String) -> void:
	side = hand_side
	sgn = 1.0 if side == "Right" else -1.0
	# bone axes: X = Y x Z, Y = fingers, Z = palm normal
	hand_to_bone = Basis(Vector3(0, sgn, 0), Vector3(0, 0, -1), Vector3(-sgn, 0, 0))
	for f in FINGERS:
		var ids := []; var rs := []
		var parts: Array = ["Metacarpal", "Proximal", "Distal"] if f == "Thumb" else ["Proximal", "Intermediate", "Distal"]
		for part: String in parts:
			var b := skeleton.find_bone(side + f + part)
			assert(b >= 0, "missing bone " + side + f + part)
			ids.append(b); rs.append(skeleton.get_bone_rest(b))
		bones.append(ids); rests.append(rs)

static func _r(f: int, j: int) -> float: return RADII[f][j] * SIZE

## Pose = {"angles": [5][3] degrees, "oppose": degrees, "splay": [5] degrees}
static func make_pose(t: float, oppose := 10.0, splay := 0.0) -> Dictionary:
	var a := []
	for f in 5:
		var row := []
		for j in 3: row.append(lerpf(OPEN[f][j], CLOSED[f][j], t))
		a.append(row)
	return {"angles": a, "oppose": oppose, "splay": [0.0, splay, splay * 0.3, -splay * 0.45, -splay]}

static func relaxed() -> Dictionary:
	var p := make_pose(0.0, 26.0, 0.0)
	p.angles = [[4.0, 10.0, 14.0], [16.0, 22.0, 12.0], [21.0, 27.0, 14.0], [26.0, 31.0, 16.0], [30.0, 33.0, 17.0]]
	return p

static func fist() -> Dictionary:
	var p := make_pose(1.0, 62.0)
	p.angles[0] = [14.0, 34.0, 46.0]
	return p

static func blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	var o := {"angles": [], "oppose": lerpf(a.oppose, b.oppose, w), "splay": []}
	for f in 5:
		var row := []
		for j in 3: row.append(lerpf(a.angles[f][j], b.angles[f][j], w))
		o.angles.append(row); o.splay.append(lerpf(a.splay[f], b.splay[f], w))
	return o

## Local bone rotation for a joint.
func joint_basis(pose: Dictionary, f: int, j: int) -> Basis:
	var b: Basis = rests[f][j].basis
	if j == 0:
		if f == 0: b = Basis(Vector3.UP, -sgn * deg_to_rad(pose.oppose)) * b
		else: b = Basis(Vector3.BACK, -sgn * deg_to_rad(pose.splay[f])) * b
	return b * Basis(Vector3.RIGHT, deg_to_rad(pose.angles[f][j]))

## Four points (joints + tip) of a finger, relative to the hand frame `hand`.
func finger_points(pose: Dictionary, f: int, hand: Transform3D) -> PackedVector3Array:
	var x := Transform3D(hand.basis * hand_to_bone, hand.origin)
	var pts := PackedVector3Array()
	for j in 3:
		x = x * Transform3D(joint_basis(pose, f, j), rests[f][j].origin)
		pts.append(x.origin)
	pts.append(x * Vector3(0, ((0.0149 if f == 0 else 0.012) + TIP_EXTRA) * SIZE, 0))
	return pts

func segments(pose: Dictionary, hand: Transform3D) -> Array:
	var out := []
	for f in 5:
		var p := finger_points(pose, f, hand)
		for j in 3: out.append([p[j], p[j + 1], _r(f, j)])
	return out

## Closes the hand on `obstacles` = [[Shape3D, Transform3D], ...] given in item space.
## Returns {"hand": Transform3D (hand frame in item space), "pose": Dictionary, "touch": int}.
func solve(marker: Transform3D, obstacles: Array, style: Style, oppose: float, splay: float, trigger_pose: Array) -> Dictionary:
	var body := ShapeDistance.new(obstacles)
	var pose := make_pose(0.0, oppose, splay)
	var hand := marker.orthonormalized()
	if style == Style.PINCH:
		# put the marker between the pads of thumb and index finger
		var pin := make_pose(0.0, oppose, splay)
		pin.angles[0] = [8.0, 16.0, 20.0]; pin.angles[1] = [48.0, 38.0, 22.0]
		var c := (finger_points(pin, 0, Transform3D.IDENTITY)[3] + finger_points(pin, 1, Transform3D.IDENTITY)[3]) * 0.5
		hand.origin = marker * (-c)
	else:
		# slide the palm onto the surface
		var n := (marker.basis.x * -sgn).normalized()
		var start := marker.origin - n * 0.15
		var d := 0.0
		for i in 60:
			var gap := 1e9
			for y in [-0.024, -0.012, 0.0, 0.012, 0.024]:
				for z in [-0.022, 0.0, 0.022]:
					gap = minf(gap, body.distance(start + n * (d - 0.008) + hand.basis * Vector3(0, y, z) * SIZE) - 0.008)
			if gap < 0.0003 or d > 0.3: break
			d += gap
		if d > 0.3: d = 0.15                         # nothing there: keep the marker position
		hand.origin = start + n * d - hand.basis * (PALM_CENTER + Vector3(-sgn * PALM_SURFACE, 0, 0)) * SIZE

	var hits := 0
	for f: int in [1, 2, 3, 4, 0]:
		if f == 1 and style == Style.TRIGGER:
			pose.angles[1] = trigger_pose.duplicate(); continue
		if f >= 2 and style == Style.PINCH:
			pose.angles[f] = [30.0 + f * 7.0, 40.0 + f * 5.0, 24.0]
			if f > 2: continue
			pose.angles[f] = OPEN[f].duplicate()
		if f == 0:
			hits += _close_thumb(pose, hand, body, oppose, style)
		else:
			hits += _close_finger(pose, f, hand, body)
	return {"hand": hand, "pose": pose, "touch": hits}

## Bends one finger from open to closed; a phalanx that touches freezes, the rest keeps wrapping.
func _close_finger(pose: Dictionary, f: int, hand: Transform3D, body: ShapeDistance) -> int:
	var locked := 0; var hits := 0
	for s in range(1, STEPS + 1):
		var before: Array = pose.angles[f].duplicate()
		for j in range(locked, 3): pose.angles[f][j] = lerpf(OPEN[f][j], CLOSED[f][j], float(s) / STEPS)
		# the last joint cannot bend on its own
		pose.angles[f][2] = minf(pose.angles[f][2], 0.7 * maxf(pose.angles[f][1], 0.0) + 22.0)
		var p := finger_points(pose, f, hand)
		var touched := -1
		for j in range(2, -1, -1):
			if j < locked or (f == 0 and j == 0): continue
			# the soft base of the thumb may rest on things; only its tip has to stop exactly
			var soft := 0.004 if f == 0 and j == 1 else 0.0
			if body.hits_capsule(p[j], p[j + 1], _r(f, j) - soft) or (f == 0 and j == 2 and _hit_fingers(pose, hand, p[j], p[j + 1], _r(0, j))):
				touched = j; break
		if touched >= 0:
			pose.angles[f] = before; locked = touched + 1; hits += 1
			if locked >= 3: break
	return hits

## The thumb can swing around the palm: try several swings, keep the one that wraps best
## while its tip still rests on the object or on the fingers.
func _close_thumb(pose: Dictionary, hand: Transform3D, body: ShapeDistance, oppose: float, style: Style) -> int:
	var best := -1e9; var best_angles: Array; var best_oppose := oppose; var best_hits := 0
	var swings: Array = [1.0, 0.8, 0.6, 1.2, 1.4, 1.6] if style == Style.POWER else [1.0, 0.8, 0.6]
	for k: float in swings:
		pose.oppose = minf(oppose * k, 88.0); pose.angles[0] = OPEN[0].duplicate()
		var p := finger_points(pose, 0, hand)
		var free := not (body.hits_capsule(p[1], p[2], _r(0, 1) - 0.004) or body.hits_capsule(p[2], p[3], _r(0, 2) - 0.001) or _hit_fingers(pose, hand, p[2], p[3], _r(0, 2) - 0.001))
		var hits := _close_finger(pose, 0, hand, body)
		p = finger_points(pose, 0, hand)
		var gap := maxf(body.distance(p[3]) - _r(0, 2), 0.0)
		for f in range(1, 5):
			var q := finger_points(pose, f, hand)
			for j in 3: gap = minf(gap, maxf(p[3].distance_to(Geometry3D.get_closest_point_to_segment(p[3], q[j], q[j + 1])) - _r(0, 2) - _r(f, j), 0.0))
		var a: Array = pose.angles[0]
		var score: float = (0.0 if free else -200.0) - gap * 6000.0 + minf(a[1], 40.0) + minf(a[2], 40.0) - absf(k - 1.0) * 25.0
		if score > best: best = score; best_angles = a.duplicate(); best_oppose = pose.oppose; best_hits = hits
	pose.angles[0] = best_angles; pose.oppose = best_oppose
	return best_hits

func _hit_fingers(pose: Dictionary, hand: Transform3D, a: Vector3, b: Vector3, r: float) -> bool:
	for f in range(1, 5):
		var p := finger_points(pose, f, hand)
		for j in 3:
			var c := Geometry3D.get_closest_points_between_segments(a, b, p[j], p[j + 1])
			if c[0].distance_to(c[1]) < r + _r(f, j) - 0.001: return true
	return false
