class_name HiPower
extends Gun
## 9 mm pistol (Browning Hi-Power model) in the procedural hands: moving slide, trigger, magazine and suppressor.

const UNIT := 0.0082                             ## model unit (about 1 cm) in metres
const GRIP := Vector3(0, -1.7, -0.9)             ## model point that becomes the origin
const BORE_Y := (7.08 + 1.7) * UNIT
const TRAVEL := 0.036

var _slide: Node3D
var _trigger: Node3D
var _slide_t := 1.0                              # time since the last shot

func _init() -> void:
	name = "pistol"; slide_travel = TRAVEL
	var top := Models.create("pistol"); var turn := Basis(Vector3.UP, PI).scaled(Vector3.ONE * UNIT); var node := {}
	for k: String in ["base", "mag", "trigger", "slide", "hammer"]:
		var pivot := Vector3(0, 3.9, 5.2) if k == "trigger" else GRIP
		node[k] = Models.part(top.find_child(k, true, false), top, Transform3D(turn, turn * -pivot)); node[k].position = turn * (pivot - GRIP); add_child(node[k])
	top.free(); _slide = node.slide; _trigger = node.trigger; magazine = node.mag
	_box(Vector3(0.028, 0.092, 0.047), Vector3(0, -0.006, 0), -15)
	_box(Vector3(0.024, 0.022, 0.120), Vector3(0, 0.046, -0.040))
	_box(Vector3(0.022, 0.032, 0.190), Vector3(0, 0.068, -0.075))
	_box(Vector3(0.010, 0.004, 0.050), Vector3(0, 0.013, -0.060))
	_box(Vector3(0.010, 0.026, 0.004), Vector3(0, 0.026, -0.086))
	right_grip = _marker(Vector3(0.014, 0.004, 0.002), Vector3(0, -0.10, -1), Vector3.UP)
	left_grip = _marker(Vector3(-0.014, -0.012, -0.012), Vector3(0.10, -0.42, -1), Vector3(0, 1, -0.3))
	right_style = HandSolver.Style.TRIGGER; left_wraps_right = true; thumb_oppose = 44; left_thumb_oppose = 24; hold_position = Vector3(0.05, -0.130, -0.40)
	shoots = true; rpm = 420; recoil = 1.2; muzzle = Vector3(0, BORE_Y, -0.1825); ejection = Vector3(0.014, 0.080, -0.055)
	sight = Vector3(0, 0.0868, 0.008); eye_relief = 0.34
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-15)); var down := tilt * Vector3.DOWN
	var s := BoxShape3D.new(); s.size = Vector3(0.022, 0.110, 0.036); mag_shapes = [[s, Transform3D(tilt, tilt * Vector3(0, -0.012, 0))]]
	mag_grip = _marker(tilt * Vector3(-0.011, -0.040, 0.004), Vector3(0.1, 0.25, -1), Vector3.UP)
	mag_out = down * 0.14; mag_drops = true; mag_slide = down * 0.075; catch_move = Vector3(-0.045, 0.045, 0.03)
	reload_turn = Vector3(0.35, 0.25, -0.20); reload_shift = Vector3(0.0, 0.05, 0.03); fill(13)
	seat = Vector3(0, BORE_Y, -0.176); work_hold = Transform3D(Basis.from_euler(Vector3(0.22, 0.55, 0.05)), Vector3(0.115, -0.165, -0.300))
	var q := Models.suppressor(1, 0.0150)
	if q: add_suppressor(q.node, q.length, 0.0150)

func shot() -> void: super.shot(); _slide_t = 0.0

func advance(delta: float, pull: float) -> void:
	super.advance(delta, pull); _slide_t += delta
	var open := maxf(0.0, 1.0 - absf(_slide_t - 0.035) / 0.035)
	if capacity > 0 and (rounds == 0 and not reloading() and _slide_t > 0.035 or reloading() and locked_open()): open = 1.0     # stays open when empty
	_slide.position.z = TRAVEL * open; _trigger.rotation.x = -0.20 * pull
