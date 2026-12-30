class_name FpsArms
extends Node3D
## First-person arms. Add under a Camera3D and call hold(item) / release().

const LAYER := 2                                 ## arms and item: lit by ViewSun, which ignores the body shadow

@export var glove: Material = preload("res://assets/arms/glove.tres")
@export var sleeve: Material = preload("res://assets/arms/sleeve.tres")
@export var switch_time := 0.28
@export var finger_speed := 14.0
@export var sway := 1.0

var item: Grippable
var show_palms := false                       ## empty hands: palms up instead of backs
var trigger := 0.0                               ## 0..1, squeezes the trigger finger
var aiming := false
var running := false
var walk_speed := 0.0
var blocked := 0.0                               ## 0..1, a wall right in front
var steps := 0                                   ## counts footsteps of the walk cycle
var _aim := 0.0
var _run := 0.0
var _block := 0.0
var _walk := 0.0
var _phase := 0.0
var _sk: Skeleton3D
var _model: Node3D
var _solver := {}
var _mod := {}
var _grip := {}                                  # side -> solve() result
var _raise := 0.0                                # 0 lowered, 1 in view
var _next: Grippable
var _palms := 0.0
var _switching := false
var _time := 0.0
var _look := Vector2.ZERO
var _kick := 0.0
var _kick_v := 0.0
var _shot := 9.0                                 # time since the last shot
var _holder := Node3D.new()

func _ready() -> void:
	var model: Node3D = preload("res://assets/arms/fps_arms.glb").instantiate()
	_model = model; add_child(model); add_child(_holder)
	model.position = Vector3(0, -0.21, -0.505)   # shoulders just behind and below the camera
	_sk = model.find_children("*", "Skeleton3D", true, false)[0]
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.material_override = glove if "Glove" in m.name else sleeve
		m.extra_cull_margin = 1.0; m.layers = LAYER
	var his := Models.hero_arms("ViewArms", _sk)
	if his:
		his.layers = LAYER
		for m: MeshInstance3D in model.find_children("*Glove", "MeshInstance3D", true, false) + model.find_children("*Sleeve", "MeshInstance3D", true, false): m.hide()
	for s: String in ["Right", "Left"]:
		_solver[s] = HandSolver.new(_sk, s)
		var a := ArmModifier.new(); a.name = s + "Arm"; _sk.add_child(a); a.setup(_solver[s], _sk); _mod[s] = a
	HandMoves.ready(_solver.Left, self)
	_apply(0.0, true)

func hold(new_item: Grippable) -> void:
	_next = new_item; _switching = true

## The item in the hands, or the one that is being drawn.
func upcoming() -> Grippable: return _next if _switching else item

func release() -> void:
	hold(null)

func kick(strength := 1.0) -> void:
	_shot = 0.0
	_kick_v += 9.0 * strength

func add_look(relative: Vector2) -> void:
	_look = (_look + relative * 0.0006).limit_length(0.05)

func is_busy() -> bool: return _switching or (item != null and item.busy())

func can_aim() -> bool: return item != null and item.sight != Vector3.ZERO and not is_busy()

func is_ready() -> bool: return not is_busy() and _raise >= 1.0 and _run < 0.25 and _block < 0.5

func aim_amount() -> float: return smoothstep(0.0, 1.0, _aim)

## A moment of walking or running (render checks).
func pose_walk(phase: float, run: bool) -> void:
	_phase = phase; _walk = 1.0; running = run; snap(); running = false; _walk = 0.0; _run = 0.0

## Jump to the final state without animation.
func snap() -> void:
	if _switching: _swap()
	_raise = 1.0; _aim = float(aiming and can_aim()); _run = float(running); _apply(0.0, true)

func _process(delta: float) -> void:
	_time += delta; _shot += delta
	_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	_kick_v += (-420.0 * _kick - 26.0 * _kick_v) * delta; _kick += _kick_v * delta
	if _switching:
		_raise = move_toward(_raise, 0.0, delta / switch_time)
		if _raise <= 0.0: _swap()
	else:
		_raise = move_toward(_raise, 1.0, delta / switch_time)
	_aim = move_toward(_aim, float(aiming and can_aim() and blocked < 0.5), delta / 0.20)
	_run = lerpf(_run, float(running), 1.0 - exp(-10.0 * delta)); _block = lerpf(_block, blocked, 1.0 - exp(-12.0 * delta))
	_walk = lerpf(_walk, clampf(walk_speed / 3.2, 0.0, 1.6), 1.0 - exp(-8.0 * delta))
	if walk_speed > 0.3: _phase += delta * (3.4 + walk_speed * 1.45)
	steps = int(_phase / PI)
	_apply(delta, false)

func _swap() -> void:
	_switching = false
	if item: item.finish_action(); _holder.remove_child(item)
	item = _next; _next = null; _grip.clear()
	_model.visible = item == null or not item.own_hands
	if item == null: return
	if item.get_parent(): item.get_parent().remove_child(item)
	_holder.add_child(item); item.transform = Transform3D.IDENTITY
	for m: GeometryInstance3D in item.find_children("*", "GeometryInstance3D", true, false): m.layers = LAYER
	var obs := item.obstacles()
	if item.right_fixed: _grip.Right = item.right_fixed
	elif item.right_grip:
		_grip.Right = _solver.Right.solve(_local(item.right_grip), obs, item.right_style, item.thumb_oppose, item.splay, item.trigger_pose)
	if item.left_grip:
		if item.left_wraps_right and _grip.has("Right"):
			for s in _solver.Right.segments(_grip.Right.pose, _grip.Right.hand):
				var c := CapsuleShape3D.new(); c.radius = s[2]; c.height = s[0].distance_to(s[1]) + 2.0 * s[2]
				obs.append([c, Transform3D(Basis(Quaternion(Vector3.UP, (s[1] - s[0]).normalized())), (s[0] + s[1]) * 0.5)])
		_grip.Left = _solver.Left.solve(_local(item.left_grip), obs, item.left_style, item.left_thumb_oppose, item.splay, item.trigger_pose)
		if item.left_thumb: _grip.Left.pose.angles[0] = item.left_thumb.angles.duplicate(); _grip.Left.pose.oppose = item.left_thumb.oppose

func _local(m: Node3D) -> Transform3D:
	return item.global_transform.affine_inverse() * m.global_transform

func wrist(side: String) -> Vector3:
	if item and item.own_hands: return item.global_transform * item.wrist(side)
	return (_mod[side] as ArmModifier).target.origin

func walk_phase() -> float: return _phase

func walk_amount() -> float: return _walk

func grip_info() -> Dictionary: return _grip

func _apply(delta: float, instant: bool) -> void:
	var e := smoothstep(0.0, 1.0, _raise)
	_palms = float(show_palms) if instant else move_toward(_palms, float(show_palms), delta * 2.5)
	var low := Transform3D(Basis.from_euler(Vector3(-0.7, 0.15, 0.0)), Vector3(0.0, -0.34, 0.10) * (1.0 - e))
	low.basis = Basis.IDENTITY.slerp(low.basis, 1.0 - e)
	var a := aim_amount(); var free := lerpf(1.0, 0.10, a); var own := item != null and item.own_hands; var copied := HandMoves.ready()      # aiming steadies the hands
	var br := Vector3(sin(_time * 0.9) * 0.0012, sin(_time * 1.7) * 0.0022, 0.0) * sway * free
	br += Vector3(cos(_phase) * 0.0075, -absf(sin(_phase)) * 0.0085, 0.0) * (0.0 if own or item and copied else _walk * free)
	var snappy := copied and item != null and not own and not item.long_gun      # pistols take the recoil of the ready-made hands
	var sw := Transform3D(Basis.from_euler(Vector3(-_look.y * 1.4 * free + _kick * lerpf(0.35, 0.03, a) * (0.4 if snappy else 1.0), -_look.x * 1.4 * free, -_look.x * 1.2 * free)), Vector3(-_look.x * free, _look.y * free, _kick * 0.18) * 0.5 + br)
	var base := sw * low
	if item:
		item.pace = walk_speed; item.run = running; item.aimed = aiming; item.aim_w = a
		item.advance(delta, trigger if not item.busy() else 0.0)
		var pose := item.carry()
		if a > 0.0: pose = pose.interpolate_with(item.aim_pose(), a)
		var r := 0.0 if own else smoothstep(0.0, 1.0, _run)
		if copied and not own:
			var k := item.moves * (1.0 - a)
			if _walk > 0.01: pose = HandMoves.moved(pose, HandMoves.cycle("walk", _phase), 0.75 * k * minf(_walk, 1.0) * (1.0 - r))
			if r > 0.001: pose = HandMoves.moved(pose, HandMoves.run_swing(_phase) if item.long_gun else HandMoves.cycle("run", _phase), k * r)
			if snappy and _shot < HandMoves.length("shot"): pose = HandMoves.moved(pose, HandMoves.sample("shot", _shot).gun, lerpf(0.65, 0.10, a))
		if r > 0.001 and (item.long_gun or not copied): pose = Transform3D(Basis.from_euler(Vector3(-0.06, 0.50, 0.22) * r), Vector3(0.05, 0.0, 0.03) * r) * pose
		if _block > 0.001: pose = Transform3D(pose.basis * Basis(Vector3.RIGHT, 1.0 * _block), pose.origin + Vector3(0, -0.05, 0.10) * _block)
		_holder.transform = base * pose
	if own: return
	for s: String in ["Right", "Left"]:
		var m: ArmModifier = _mod[s]; var g := 1.0 if s == "Right" else -1.0
		var want: Dictionary; m.elbow_hint = item.elbow if item else Vector3(0.55, -1.0, 0.15)
		var shift := item.shoulder if item and not (s == "Left" and item.busy()) else Vector3.ZERO        # the left arm swings freely while it works
		m.shoulder_shift = shift if instant else m.shoulder_shift.lerp(shift, 1.0 - exp(-10.0 * delta))
		if _grip.has(s):
			var g_now: Dictionary = _grip[s]
			if s == "Left": g_now = item.left_hand(_solver.Left, g_now, _holder.transform.affine_inverse() * base)
			m.target = _holder.global_transform * (g_now.hand as Transform3D)
			want = g_now.pose
			if s == "Right" and item.right_style == HandSolver.Style.TRIGGER and trigger > 0.0 and not item.busy():
				want = want.duplicate(true); want.angles[1][1] += 16.0 * trigger; want.angles[1][2] += 8.0 * trigger
		else:
			var turn := lerpf(1.05, -0.75, smoothstep(0.0, 1.0, _palms)) * g
			var idle := Transform3D(Basis.from_euler(Vector3(lerpf(0.85, 0.42, _palms), 0.20 * g, turn)), Vector3(0.12 * g, -0.10, -0.34))
			if item: idle.origin.y -= 0.22; idle.origin.z += 0.12
			m.target = global_transform * base * idle
			want = HandSolver.blend(HandSolver.relaxed(), HandSolver.fist(), trigger if item == null else 0.0)
		m.pose = want if instant else HandSolver.blend(m.pose, want, 1.0 - exp(-finger_speed * delta))
