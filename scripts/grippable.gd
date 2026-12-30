class_name Grippable
extends Node3D
## Anything the hands can hold: put CollisionShape3D nodes and grip markers under it.
## Marker origin = where the palm (or pinch) goes, -Z = fingers, +Y = thumb side.

@export var right_grip: Marker3D
@export var left_grip: Marker3D
@export var right_style := HandSolver.Style.POWER
@export var left_style := HandSolver.Style.POWER
@export var hold_position := Vector3(0.16, -0.17, -0.42)   ## in camera space
@export var hold_rotation := Vector3.ZERO                  ## degrees
@export var thumb_oppose := 58.0
@export var left_thumb_oppose := 58.0
@export var splay := 0.0
@export var shoulder := Vector3.ZERO                       ## moves the right shoulder to straighten the wrist, mirrored on the left
@export var elbow := Vector3(0.55, -1.0, 0.15)             ## where the right elbow points, mirrored on the left
@export var trigger_pose: Array = [22.0, 34.0, 18.0]
## Left fingers also collide with the right hand (two-handed pistol grip).
@export var left_wraps_right := false

## The right hand as it was measured, {"hand", "pose"} in item space, instead of the solved one.
var right_fixed := {}
var left_thumb := {}                                         ## {"angles", "oppose"} of the left thumb instead of the solved ones

@export_group("Shooting")
@export var shoots := false
@export var automatic := false
@export var rpm := 400.0
@export var recoil := 1.0
@export var muzzle := Vector3.ZERO
@export var ejection := Vector3.ZERO                       ## where casings leave, zero = none
@export var sight := Vector3.ZERO                          ## rear sight, the front sight is straight ahead of it; zero = cannot aim
@export var eye_relief := 0.10                             ## camera to rear sight while aiming

@export_group("Magazine")
@export var capacity := 0                                  ## 0 = never runs dry, no reload
@export var magazine: Node3D
@export var mag_grip: Marker3D                             ## left palm on the seated magazine
@export var mag_out := Vector3(0, -0.15, 0)                ## way out of the well
@export var mag_drops := false                             ## falls out by itself instead of being pulled
@export var mag_slide := Vector3.ZERO                      ## hand moves by this while pushing the magazine home
@export var catch_move := Vector3(-0.03, 0.08, 0.03)       ## hand from the magazine to the bolt catch
@export var reload_turn := Vector3(0.28, 0.22, -0.30)      ## added to the hold, radians
@export var reload_shift := Vector3(-0.03, 0.05, -0.02)
@export var moves := 1.0                                   ## how much of the pistol motion of HandMoves it takes; long guns less
@export var slide_travel := 0.0                            ## of a pistol slide
@export var long_gun := false                              ## the bolt catch instead of the slide, own carrying pose while running

signal cue(sound: String)

## Moments of the reload in seconds.
const R_GRAB := 0.35
const R_OUT := 0.52
const R_POUCH := 0.90
const R_NEW := 1.02
const R_WELL := 1.45
const R_IN := 1.62
const R_BOLT := 2.02
## The same for the reload copied from the ready-made hands (HandMoves).
const M_OUT := 0.66
const M_IN := 1.25
const M_BOLT := 1.78
const M_CATCH := 1.62

var rounds := 0
var stock := -1                                            ## rounds in the pouches, -1 = endless
var damage := 30.0
var _left := 0                                             # rounds of the magazine that was pulled out
var mag_shapes := []                                       ## [[Shape3D, Transform3D]] of the seated magazine, for the fingers
var _r := -1.0                                             # reload clock, < 0 = not reloading
var _dry := false                                          # started empty: the bolt has to be released
var _mag_rest := Transform3D.IDENTITY
var _mag_hold := {}
var _mag_open := {}
var _slide_hold := {}                                      # left hand on the slide
var _spare: Node3D                                         # the fresh magazine
var _look_t := -1.0                                          # inspect clock

func fill(count: int) -> void:
	capacity = count; rounds = count; _mag_rest = magazine.transform
	_spare = magazine.duplicate(); add_child(_spare); _spare.hide()

## The old magazine leaves, the fresh one is in. What was left in the old one goes back to the pouch.
func _mag_leaves() -> void: _left = rounds; rounds = 0; cue.emit("mag_out")

func _mag_seated() -> void:
	if stock < 0: rounds = capacity
	else: rounds = mini(capacity, _left + stock); stock += _left - rounds
	_left = 0

func reload() -> bool:
	if stock == 0: return false
	if capacity == 0 or rounds >= capacity or busy(): return false
	_r = 0.0; _dry = rounds == 0
	return true

func reloading() -> bool: return _r >= 0.0

func _reload_end() -> float:
	if HandMoves.ready(): return 2.20 if _dry else 1.80
	return 2.45 if _dry else 2.10

## The slide or bolt is still locked back.
func locked_open() -> bool: return _dry and _r < ((M_CATCH if long_gun else M_BOLT) if HandMoves.ready() else R_BOLT)

func inspect() -> void:
	if capacity > 0 and not busy() and HandMoves.ready(): _look_t = 0.0

func _end_reload() -> void:
	_r = -1.0
	if stock >= 0: stock += _left
	_left = 0
	if magazine: magazine.transform = _mag_rest; magazine.show()
	if _spare: _spare.hide()

func _passed(before: float, t: float) -> bool: return before < t and _r >= t

func obstacles() -> Array:
	var out := []
	for c: CollisionShape3D in find_children("*", "CollisionShape3D", true, false):
		var x := c.transform; var p := c.get_parent()
		while p != self:
			if p is Node3D: x = (p as Node3D).transform * x
			p = p.get_parent()
		out.append([c.shape, x])
	return out

## Hooks for guns (see gun.gd, animated_pistol.gd).
var own_hands := false                                     ## the model brings its own animated arms
var pace := 0.0                                            ## set by FpsArms: walking, running, aiming
var run := false
var aimed := false
var aim_w := 0.0                                           ## 0..1 while the sights come up

func shot() -> void: pass

func can_suppress() -> bool: return false

func toggle_suppressor() -> void: pass

func wrist(_side: String) -> Vector3: return Vector3.ZERO

func busy() -> bool: return reloading() or _look_t >= 0.0

func finish_action() -> void: _look_t = -1.0; _end_reload()

func advance(delta: float, _pull: float) -> void:
	if _look_t >= 0.0:
		_look_t += delta
		if _look_t >= HandMoves.length("inspect"): _look_t = -1.0
	if _r < 0.0: return
	var before := _r; _r += delta; var copied := HandMoves.ready()
	if _passed(before, M_OUT if copied else R_GRAB): _mag_leaves()
	if _passed(before, (M_IN if copied else R_IN) - 0.08): cue.emit("mag_in")
	if _passed(before, M_IN if copied else R_IN): _mag_seated()
	if _dry and _passed(before, (M_CATCH if long_gun else M_BOLT) if copied else R_BOLT): cue.emit("bolt")
	if _r >= _reload_end(): _end_reload()

## Jumps to a moment of the reload (render checks).
func seek_reload(t: float) -> void: _r = t; _dry = true

## Item transform in camera space.
func carry() -> Transform3D:
	var rest := Transform3D(Basis.from_euler(hold_rotation * PI / 180.0), hold_position)
	if _look_t >= 0.0: return HandMoves.moved(rest, HandMoves.sample("inspect", _look_t).gun, moves)
	if _r < 0.0: return rest
	if HandMoves.ready(): return HandMoves.moved(rest, HandMoves.sample("reload", _r).gun, moves * (1.0 if _dry else 1.0 - smoothstep(M_IN + 0.08, _reload_end(), _r)))
	var w := smoothstep(0.0, R_GRAB, _r) * (1.0 - smoothstep(_reload_end() - 0.40, _reload_end(), _r))
	var push := smoothstep(R_IN - 0.06, R_IN, _r) * (1.0 - smoothstep(R_IN, R_IN + 0.16, _r))      # the magazine hits home
	var turned := Transform3D(Basis.from_euler(reload_turn) * rest.basis, rest.origin + reload_shift + Vector3(0, 0.014 * push, 0))
	return rest.interpolate_with(turned, w)

## Item transform in camera space with the sights on the middle of the screen.
func aim_pose() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0, -eye_relief) - sight)

func muzzle_point() -> Vector3: return muzzle

func is_suppressed() -> bool: return false

## Distance from the camera to the end of the item in the normal hold.
func length_ahead() -> float: return -hold_position.z - muzzle_point().z + 0.08

## {"hand", "pose"} in item space. `normal` = the solved grip, `view` = camera space -> item space.
func left_hand(solver: HandSolver, normal: Dictionary, view: Transform3D) -> Dictionary:
	if _look_t >= 0.0: return _copied_look(solver, normal)
	if _r < 0.0: return normal
	if _mag_hold.is_empty():
		_mag_hold = solver.solve(global_transform.affine_inverse() * mag_grip.global_transform, mag_shapes, HandSolver.Style.POWER, 24.0, 0.0, trigger_pose)
		_mag_open = HandSolver.blend(_mag_hold.pose, HandSolver.make_pose(0.0, 24.0), 0.55)
	if HandMoves.ready(): return _copied_reload(solver, normal)
	var hold: Transform3D = _mag_hold.hand
	var home := Transform3D.IDENTITY; var out := Transform3D(home.basis, mag_out)
	var pouch := view * Transform3D(Basis.from_euler(Vector3(0.35, -0.3, 0.0)), Vector3(-0.16, -0.50, -0.16)) * Transform3D(Basis.IDENTITY, -mag_grip.position)
	var m := home                                          # how far the magazine is from its seat
	if _r > R_WELL: m = out.interpolate_with(home, ease(clampf((_r - R_WELL) / (R_IN - R_WELL), 0.0, 1.0), 1.8))
	elif _r > R_NEW: m = _blend_x(pouch, out, smoothstep(R_NEW, R_WELL, _r))
	elif mag_drops:
		var fall := maxf(_r - R_GRAB, 0.0); m = Transform3D(home.basis, mag_out.normalized() * 4.9 * fall * fall)
	elif _r > R_OUT: m = _blend_x(out, pouch, smoothstep(R_OUT, R_POUCH, _r))
	elif _r > R_GRAB: m = home.interpolate_with(out, smoothstep(R_GRAB, R_OUT, _r))
	magazine.transform = m * _mag_rest
	if mag_drops and _r < R_NEW:
		var w := smoothstep(0.0, R_POUCH, _r)
		return {"hand": _blend_x(normal.hand, pouch * hold, w), "pose": HandSolver.blend(normal.pose, _mag_hold.pose, w)}
	if _r < R_GRAB:
		var w := smoothstep(0.0, R_GRAB, _r)
		return {"hand": _aside(_blend_x(normal.hand, hold, w), sin(w * PI)), "pose": HandSolver.blend(HandSolver.blend(normal.pose, _mag_hold.pose, w), _mag_open, sin(w * PI))}
	if _r <= R_IN:
		var s := smoothstep(R_WELL, R_IN, _r) if mag_slide != Vector3.ZERO else 0.0
		return {"hand": (m * hold).translated(mag_slide * s), "pose": HandSolver.blend(_mag_hold.pose, _mag_open, s)}
	var last := hold.translated(mag_slide); var t0 := R_IN + 0.06
	if _dry:
		var hit := hold.translated(catch_move)
		if _r < R_BOLT:
			var w := smoothstep(t0, R_BOLT, _r)
			return {"hand": _aside(_blend_x(last, hit, w), sin(w * PI) * 0.8), "pose": HandSolver.blend(_mag_hold.pose, _mag_open, smoothstep(0.0, 0.4, w))}
		last = hit; t0 = R_BOLT + 0.05
	var back := smoothstep(t0, _reload_end(), _r)
	var from: Dictionary = _mag_open if _dry or mag_slide != Vector3.ZERO else _mag_hold.pose
	return {"hand": _aside(_blend_x(last, normal.hand, back), sin(back * PI)), "pose": HandSolver.blend(HandSolver.blend(from, normal.pose, back), _mag_open, sin(back * PI))}

## Reload with the hand, finger and magazine paths of the ready-made hands, moved from their pistol onto this gun.
func _copied_reload(solver: HandSolver, normal: Dictionary) -> Dictionary:
	var s := HandMoves.sample("reload", _r); var seat_: Transform3D = mag_shapes[0][1]
	var fit := Transform3D(seat_.basis * Basis(Vector3.RIGHT, deg_to_rad(HandMoves.MAG_TILT)).inverse(), seat_.origin) * Transform3D(Basis.IDENTITY, -HandMoves.mag_seat.origin)
	var inside := _r < M_IN
	magazine.transform = fit * (s.old as Transform3D) * fit.affine_inverse() * _mag_rest if inside else _mag_rest
	magazine.visible = not inside or _r < 1.0
	_spare.visible = inside and _r > 0.12; _spare.transform = fit * (s.new as Transform3D) * fit.affine_inverse() * _mag_rest
	var hand: Transform3D = fit * (s.left as Transform3D); var pose: Dictionary = s.pose; var end := _reload_end()
	var out := smoothstep(M_IN + 0.05, end, _r)
	if _dry and long_gun:
		# slap the bolt catch on the way back to the handguard
		var w := smoothstep(M_IN + 0.03, M_CATCH, _r)
		hand = _aside(_blend_x(hand if inside else fit * (HandMoves.sample("reload", M_IN).left as Transform3D), (_mag_hold.hand as Transform3D).translated(catch_move), w), sin(w * PI) * 0.8)
		pose = HandSolver.blend(pose if inside else HandMoves.sample("reload", M_IN).pose, _mag_open, w); out = smoothstep(M_CATCH + 0.05, end, _r)
	elif _dry:
		# from the magazine to the slide
		hand = _blend_x(hand, (s.left as Transform3D).translated(sight - HandMoves.rear_sight), smoothstep(M_IN + 0.02, 1.42, _r))
		var on := smoothstep(1.40, 1.56, _r); var grab := _slide_grip(solver)
		hand = _blend_x(hand, (grab.hand as Transform3D).translated(Vector3(0, 0, slide_travel + 0.006 * smoothstep(1.58, 1.72, _r))), on)
		pose = HandSolver.blend(pose, grab.pose, on); out = smoothstep(M_BOLT, end, _r)
	elif not inside:
		s = HandMoves.sample("reload", M_IN); hand = fit * (s.left as Transform3D); pose = s.pose
	return _merge(normal, hand, pose, smoothstep(0.0, 0.26, _r) * (1.0 - out), sin(out * PI))

func _copied_look(solver: HandSolver, normal: Dictionary) -> Dictionary:
	if long_gun: return normal
	# the hand stays on the grip, takes the slide while the gun is turned over and goes back
	var on := smoothstep(1.35, 1.90, _look_t) * (1.0 - smoothstep(3.00, 3.70, _look_t)); var grab := _slide_grip(solver)
	return _merge(normal, grab.hand, grab.pose, on, sin(on * PI))

## Left hand over the top of the slide, closed around it.
func _slide_grip(solver: HandSolver) -> Dictionary:
	if _slide_hold.is_empty():
		var b := BoxShape3D.new(); b.size = Vector3(0.025, 0.030, 0.180); var z := Vector3(-0.85, -0.10, -0.50).normalized()
		var y := (Vector3(-0.5, 0, 0.85) - Vector3(-0.5, 0, 0.85).dot(z) * z).normalized()
		_slide_hold = solver.solve(Transform3D(Basis(y.cross(z), y, z), sight + Vector3(-0.006, -0.004, -0.030)),
			[[b, Transform3D(Basis.IDENTITY, sight + Vector3(0, -0.019, -0.090))]], HandSolver.Style.POWER, 40.0, 0.0, trigger_pose)
	return _slide_hold

func _merge(normal: Dictionary, hand: Transform3D, pose: Dictionary, w: float, around: float) -> Dictionary:
	return {"hand": _aside(_blend_x(normal.hand, hand, w), around), "pose": HandSolver.blend(normal.pose, pose, w)}

## Swings the hand out to the left and down, around the gun instead of through it.
func _aside(x: Transform3D, w: float) -> Transform3D: return x.translated(Vector3(-0.035, -0.020, 0) * w)

static func _blend_x(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	return a.orthonormalized().interpolate_with(b.orthonormalized(), w)
