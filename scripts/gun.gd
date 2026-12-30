class_name Gun
extends Grippable
## A gun held by the procedural hands, with a suppressor that the left hand screws on and off.
## FpsArms calls advance() every frame and reads carry() and left_hand().

signal suppressor_changed(fitted: bool)

const DURATION := 3.3
const TURNS := 3
const TURN := deg_to_rad(75.0)
const THREAD := 0.012                            ## travel while screwing
## Moments of the attach animation in seconds; detaching plays it backwards.
const T_POUCH := 0.40
const T_FRONT := 1.05
const T_START := 1.30
const T_TIGHT := 2.80

var seat := Vector3.ZERO                         ## suppressor rear face when tight
var length := 0.14
var radius := 0.016
var work_hold := Transform3D(Basis.from_euler(Vector3(0.30, 0.62, 0.10)), Vector3(0.150, -0.200, -0.215))   ## gun in camera space while screwing
var fitted := false                              ## state that is (being) reached
var _time := 0.0
var _part: Node3D
var _hold: Dictionary = {}                       # left hand on the suppressor, in suppressor space
var _open: Dictionary = {}

func can_suppress() -> bool: return _part != null

## `node` has its rear face at the origin and points along -Z.
func add_suppressor(node: Node3D, long: float, thick: float) -> void:
	_part = node; length = long; radius = thick; add_child(node); _place()

func is_suppressed() -> bool: return _time == DURATION

func muzzle_point() -> Vector3: return seat + Vector3(0, 0, -length) if is_suppressed() else muzzle

func toggle_suppressor() -> void:
	if super.busy() or _part == null: return
	fitted = not fitted

func busy() -> bool: return screwing() or super.busy()

func screwing() -> bool: return _time != _goal()

func finish_action() -> void:
	super.finish_action(); _time = _goal(); _place()

## Jumps to a moment of the animation (render checks).
func seek(t: float) -> void:
	_time = clampf(t, 0.0, DURATION); _place()

func advance(delta: float, pull: float) -> void:
	super.advance(delta, pull)
	if not screwing(): return
	var before := _time; var turn := int(_stroke().z / TURN + 0.9)
	_time = move_toward(_time, _goal(), delta); _place()
	if _time > T_START and _time < T_TIGHT and (int(_stroke().z / TURN + 0.9) != turn or before <= T_START or before >= T_TIGHT): cue.emit("thread")
	if not screwing(): suppressor_changed.emit(fitted)

## Item transform in camera space: normal hold, or muzzle turned towards the player while working on it.
func carry() -> Transform3D:
	var rest := super.carry()
	return rest.interpolate_with(work_hold, _ease(_time, 0.05, 0.75) * (1.0 - _ease(_time, T_TIGHT, DURATION)))

## {"hand", "pose"} in item space. `normal` = the solved grip on the handguard, `view` = camera space -> item space.
func left_hand(solver: HandSolver, normal: Dictionary, view: Transform3D) -> Dictionary:
	if super.busy(): return super.left_hand(solver, normal, view)
	if not screwing() and (_time == 0.0 or _time == DURATION): return normal
	if _hold.is_empty():
		var c := CylinderShape3D.new(); c.radius = radius; c.height = length
		var m := _basis(Vector3(1, 0, -0.22), Vector3(-0.22, 0, -1))
		_hold = solver.solve(Transform3D(m, Vector3(0, -radius, -0.54 * length)),
			[[c, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -length / 2))]], HandSolver.Style.POWER, 20.0, 0.0, trigger_pose)
		_open = HandSolver.blend(_hold.pose, HandSolver.make_pose(0.0, 20.0), 0.38)
	var pouch := view * Transform3D(Basis.from_euler(Vector3(0.5, -0.5, 0.0)), Vector3(-0.17, -0.44, -0.20))
	var part := _path(pouch)
	if _time > T_POUCH and _time < T_TIGHT: _part.transform = part
	if _time <= T_POUCH:
		var w := _ease(_time, 0.0, T_POUCH)
		return {"hand": _between(normal.hand, pouch * _hold.hand, w), "pose": HandSolver.blend(normal.pose, _hold.pose, w)}
	if _time >= T_TIGHT:
		var w := _ease(_time, T_TIGHT, DURATION)
		var away := sin(w * PI)
		var last: Transform3D = _spin(TURN * 0.5) * _hold.hand
		var h := _between(last, normal.hand, w); h.origin.y -= 0.045 * away
		return {"hand": h, "pose": HandSolver.blend(HandSolver.blend(_hold.pose, normal.pose, w), _open, away)}
	if _time <= T_START:
		return {"hand": part * _hold.hand, "pose": _hold.pose}
	# screwing: turn with the part, let go, swing back, take hold again
	var s := _stroke()
	return {"hand": Transform3D(Basis.IDENTITY, Vector3(0, 0, part.origin.z - seat.z)) * _spin(s.x) * _hold.hand,
		"pose": HandSolver.blend(_hold.pose, _open, s.y)}

func _goal() -> float: return DURATION if fitted else 0.0

## Hand angle, how far the fingers are open, and the total angle of the part.
func _stroke() -> Vector3:
	var u := clampf((_time - T_START) / (T_TIGHT - T_START), 0.0, 1.0) * (TURNS - 0.38)
	var i := minf(floorf(u), TURNS - 1.0); var f := u - i
	var fwd := _ease(f, 0.0, 0.62); var back := _ease(f, 0.68, 0.96)
	var free := _ease(f, 0.60, 0.72) * (1.0 - _ease(f, 0.88, 1.0))
	return Vector3(TURN * (fwd - back - 0.5), free, TURN * (i + fwd))

## Rotation about the bore, for something sitting at seat.
func _spin(a: float) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, a), seat)

func _path(pouch: Transform3D) -> Transform3D:
	var start := Transform3D(Basis(Vector3.BACK, -TURN * 0.5), seat + Vector3(0, 0, -THREAD))
	var front := start; front.origin.z -= 0.050
	if _time <= T_POUCH: return pouch
	if _time <= T_FRONT: return _between(pouch, front, _ease(_time, T_POUCH, T_FRONT))
	if _time <= T_START: return start.translated(Vector3(0, 0, -0.050 * (1.0 - _ease(_time, T_FRONT, T_START))))
	var a := _stroke().z
	return Transform3D(Basis(Vector3.BACK, a - TURN * 0.5), seat + Vector3(0, 0, -THREAD * (1.0 - a / (TURN * TURNS))))

func _place() -> void:
	if _part == null: return
	_part.visible = _time > T_POUCH
	if _time >= T_TIGHT: _part.transform = Transform3D(Basis(Vector3.BACK, TURN * (TURNS - 0.5)), seat)

static func _ease(t: float, a: float, b: float) -> float: return smoothstep(a, b, t)

static func _between(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	return a.orthonormalized().interpolate_with(b.orthonormalized(), w)

static func _basis(fingers: Vector3, thumb: Vector3) -> Basis:
	var z := -fingers.normalized(); var y := (thumb - thumb.dot(z) * z).normalized()
	return Basis(y.cross(z), y, z)

func _marker(p: Vector3, fingers: Vector3, thumb: Vector3) -> Marker3D:
	var m := Marker3D.new(); m.transform = Transform3D(_basis(fingers, thumb), p); add_child(m); return m

func _shape(s: Shape3D, x: Transform3D) -> void:
	var c := CollisionShape3D.new(); c.shape = s; c.transform = x; add_child(c)

func _box(size: Vector3, p: Vector3, tilt := 0.0) -> void:
	var b := BoxShape3D.new(); b.size = size; _shape(b, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(tilt)), p))

func _cylinder(r: float, h: float, p: Vector3) -> void:
	var c := CylinderShape3D.new(); c.radius = r; c.height = h; _shape(c, Transform3D(Basis(Vector3.RIGHT, PI / 2), p))
