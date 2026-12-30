class_name AnimatedPistol
extends Grippable
## Pistol 43 with its own rigged hands and animations (shot, two reloads, walk, run, inspect). FpsArms hides the procedural arms.

const SCALE := 1.65                              ## the file is smaller than life; scaled around the eye the picture stays the same
const GUN_SKIN := 1.0 / 38.847                   ## the gun mesh is stored in other units than its bones
const SPARE_OFFSET := 24.922
const EYE := 0.36
const LOWER := 0.35                              ## suppressor change: hands go down, work out of sight, come back
const WORK := 0.95

var _ap: AnimationPlayer
var _sk: Skeleton3D
var _view := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * SCALE), Vector3.ZERO)
var _clip := ""
var _action := false                             # a one-shot clip is running
var _slide := -1
var _slide_open := Vector3.ZERO
var _tip := Vector3.ZERO                         # barrel end in barrel-bone space
var _port := Vector3.ZERO
var _to_sights := Transform3D.IDENTITY
var _sup: Node3D
var _sup_length := 0.0
var _change := -1.0                              # clock of the suppressor change
var _look := false
var fitted := false

func _init() -> void:
	name = "glock"; own_hands = true
	var model := Models.create("glock"); var root := Node3D.new(); root.transform = _view; add_child(root); root.add_child(model)
	_ap = model.find_children("*", "AnimationPlayer", true, false)[0]; _sk = model.find_children("*", "Skeleton3D", true, false)[0]
	_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var his := Models.hero_arms("PistolArms", _sk)
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if m == his: continue
		m.extra_cull_margin = 5.0; var mat := m.mesh.surface_get_material(0) as BaseMaterial3D
		if mat.resource_name.begins_with("Glock"): _fit_gun(m)
		elif his: m.hide()
		elif mat.resource_name.begins_with("Tex_0012"):              # sleeves: black cloth instead of shiny grey
			mat = mat.duplicate(); mat.roughness = 0.92; mat.albedo_color = Color(0.20, 0.20, 0.215); m.material_override = mat
	var lib := AnimationLibrary.new(); _ap.add_animation_library("own", lib)
	for p: Array in [["idle", "Hands|Reloat_t"], ["empty", "Hands|Reloat_f"]]:
		var a: Animation = _ap.get_animation(p[1]).duplicate(); a.length = 0.001; lib.add_animation(p[0], a)
	for n: String in ["Hands|Walk", "Hands|Run"]: _ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	shoots = true; rpm = 380; recoil = 0.8; sight = Vector3.ONE; capacity = 6; rounds = 6; hold_position = Vector3.ZERO
	var s := Models.suppressor(1, 0.0150)
	if s:
		_sup = s.node; _sup_length = s.length; _sup.hide()
		var on := BoneAttachment3D.new(); on.bone_name = _sk.get_bone_name(_bone("Barrel")); _sk.add_child(on); on.add_child(_sup)
		var k := (_at(_bone("Barrel")).basis.get_scale().x)
		_sup.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE / k), _tip + Vector3(0, 0, -0.004 / k))

## Needs the scene tree: animations do nothing outside it.
func _ready() -> void:
	_slide = _bone("Slide")
	_pose("own/empty"); _slide_open = _sk.get_bone_pose_position(_slide)
	_pose("own/idle")
	var body := _at(_bone("Wpn_body_")); var rear := _at(_slide) * _port
	_to_sights.basis = Basis(Vector3.UP, PI) * body.basis.orthonormalized().inverse(); _to_sights.origin = Vector3(0, 0, -EYE) - _to_sights.basis * rear

func _bone(start: String) -> int:
	for i in _sk.get_bone_count():
		if _sk.get_bone_name(i).begins_with(start): return i
	return -1

## Bone in item space.
func _at(i: int) -> Transform3D: return Models.placed(_sk, self) * _sk.get_bone_global_pose(i)

func _fit_gun(m: MeshInstance3D) -> void:
	var skin: Skin = m.skin.duplicate(); var a := m.mesh.surface_get_arrays(0)
	for i in skin.get_bind_count():
		var x := skin.get_bind_pose(i) * Transform3D(Basis.from_scale(Vector3.ONE * GUN_SKIN), Vector3.ZERO)
		# the second magazine is stored beside its bone; without this it floats in the air instead of lying in the hand
		if _is_bone(skin, i, "Magazine2"): x = Transform3D(Basis.IDENTITY, Vector3(0, 0, -SPARE_OFFSET)) * x
		skin.set_bind_pose(i, x)
	m.skin = skin
	# measure the barrel end and the rear sight
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var b: PackedInt32Array = a[Mesh.ARRAY_BONES]; var per := b.size() / v.size()
	var tip := AABB(); var top := -INF
	for i in v.size():
		var j := b[i * per]; var bone := skin.get_bind_bone(j); var n := skin.get_bind_name(j)
		if n == "": n = _sk.get_bone_name(bone)
		var p := skin.get_bind_pose(j) * v[i]
		if n.begins_with("Barrel") and p.z > 0.0: tip = tip.expand(p) if tip.size != Vector3.ZERO or tip.position != Vector3.ZERO else AABB(p, Vector3.ZERO)
		elif n.begins_with("Slide") and p.z < -11.0 and p.y > top: top = p.y; _port = Vector3(0, p.y, p.z)
	_tip = tip.get_center(); _tip.z = tip.end.z

func _is_bone(skin: Skin, i: int, start: String) -> bool:
	var n := skin.get_bind_name(i)
	return (n if n != "" else _sk.get_bone_name(skin.get_bind_bone(i))).begins_with(start)

func _pose(clip: String) -> void:
	_ap.play(clip); _ap.seek(0.0, true); _clip = clip; _action = false

func _play(clip: String, blend: float, one_shot := false) -> void:
	if one_shot:
		if _ap.current_animation == clip: _ap.seek(0.0)
		else: _ap.play(clip, blend); _ap.seek(0.0)
	elif _clip != clip or _action: _ap.play(clip, blend)
	_clip = clip; _action = one_shot

func shot() -> void: _play("Hands|Shot", 0.02, true)

func inspect() -> void:
	if not busy(): _look = true; _play("Hands|Inspect", 0.12, true)

func reload() -> bool:
	if not super.reload(): return false
	_play("Hands|Reloat_f" if _dry else "Hands|Reloat_t", 0.08, true); return true

func _reload_end() -> float: return _ap.get_animation("Hands|Reloat_f" if _dry else "Hands|Reloat_t").length

func seek_reload(t: float) -> void:
	_dry = true; _r = t; _pose("Hands|Reloat_f"); _ap.seek(t, true); _action = true

func busy() -> bool: return reloading() or _change >= 0.0 or _look

func finish_action() -> void:
	_r = -1.0; _look = false
	if stock >= 0: stock += _left
	_left = 0
	if _change >= 0.0: _change = -1.0; _sup.visible = fitted
	_pose("own/idle")

func can_suppress() -> bool: return _sup != null

func is_suppressed() -> bool: return _sup != null and _sup.visible

func toggle_suppressor() -> void:
	if not busy() and _sup: fitted = not fitted; _change = 0.0

func advance(delta: float, _pull: float) -> void:
	if _r >= 0.0:
		var before := _r; _r += delta
		if _passed(before, 0.66 if _dry else 0.42): _mag_leaves()
		if _passed(before, 1.18): cue.emit("mag_in")
		if _passed(before, 1.25): _mag_seated()
		if _dry and _passed(before, 1.80): cue.emit("bolt")
		if _r >= _reload_end(): _r = -1.0
	if _change >= 0.0:
		var before := _change; _change += delta
		for t: float in [0.45, 0.75, 1.05]:
			if before < t and _change >= t: cue.emit("thread")
		if before < 0.75 and _change >= 0.75: _sup.visible = fitted
		if _change >= 2.0 * LOWER + WORK: _change = -1.0
	if _action and _ap.current_animation_position >= _ap.current_animation_length - 0.001: _action = false; _look = false; _clip = ""
	if _action and run and _clip == "Hands|Shot": _action = false; _clip = ""
	if not _action and _r < 0.0:
		var move := "" if aimed else "Hands|Run" if run else "Hands|Walk" if pace > 0.4 else ""
		_play(move if move else "own/idle", 0.18)
	_ap.advance(delta)
	ejection = _at(_slide) * Vector3(-1.2, 0.8, -4.0)
	if rounds == 0 and _r < 0.0 and not (_clip == "Hands|Shot" and _ap.current_animation_position < 0.08): _sk.set_bone_pose_position(_slide, _slide_open)

	if aim_w > 0.0: _drop_shoulder("r_"); _drop_shoulder("l_")

## Aiming brings the whole model to the middle of the view. The shoulders stay below the eye instead, the hands keep their place.
func _drop_shoulder(side: String) -> void:
	var up := _bone(side + "upperarm"); var fore := _bone(side + "forearm"); var wrist_ := _bone(side + "wrist")
	var a := _sk.get_bone_global_pose(up); var b := _sk.get_bone_global_pose(fore); var c := _sk.get_bone_global_pose(wrist_)
	var to_sk := Models.placed(_sk, self).affine_inverse(); var g := 1.0 if side == "r_" else -1.0
	var la := a.origin.distance_to(b.origin); var lb := b.origin.distance_to(c.origin)
	var goal := to_sk * (_to_sights.affine_inverse() * Vector3(0.20 * g, -0.20, 0.12))
	goal = c.origin + (a.origin.lerp(goal, aim_w) - c.origin).limit_length((la + lb) * 0.995)
	var down := (to_sk.basis * Vector3(0.7 * g, -1, 0)).normalized()
	var elbow := BodyShadow._joint(goal, c.origin, la, lb, (b.origin - a.origin).normalized().lerp(down, aim_w))
	_sk.set_bone_global_pose(up, Transform3D(_swing(b.origin - a.origin, elbow - goal) * a.basis, goal))
	_sk.set_bone_global_pose(fore, Transform3D(_swing(c.origin - b.origin, c.origin - elbow) * b.basis, elbow))
	_sk.set_bone_global_pose(wrist_, c)

static func _swing(from: Vector3, to: Vector3) -> Basis: return Basis(Quaternion(from.normalized(), to.normalized()))

func carry() -> Transform3D:
	if _change < 0.0: return Transform3D.IDENTITY
	var w := smoothstep(0.0, LOWER, _change) * (1.0 - smoothstep(LOWER + WORK, 2.0 * LOWER + WORK, _change))
	return Transform3D(Basis.from_euler(Vector3(-0.6, 0.0, 0.0) * w), Vector3(-0.05, -0.26, 0.06) * w)

func aim_pose() -> Transform3D: return _to_sights

func muzzle_point() -> Vector3:
	return _at(_bone("Barrel")) * _tip + (_at(_bone("Barrel")).basis.z.normalized() * _sup_length if is_suppressed() else Vector3.ZERO)

func length_ahead() -> float: return 0.62 + (_sup_length if is_suppressed() else 0.0)

func wrist(side: String) -> Vector3: return _at(_bone("r_wrist" if side == "Right" else "l_wrist")).origin
