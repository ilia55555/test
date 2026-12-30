class_name HiPower
extends Gun
## 9 mm pistol (Browning Hi-Power model) in the procedural hands: moving slide, trigger, magazine and suppressor.

const K := 0.94                                  ## the numbers below were measured at 0.0082
const UNIT := 0.0082 * K                         ## model unit (about 1 cm) in metres; the slide is 197 mm like the real one
const GRIP := Vector3(0, -1.7, -0.9)             ## model point that becomes the origin
const BORE_Y := (7.08 + 1.7) * UNIT
const TRAVEL := 0.036 * K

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
	_box(Vector3(0.028, 0.092, 0.047) * K, Vector3(0, -0.006, 0) * K, -15)
	_box(Vector3(0.024, 0.022, 0.120) * K, Vector3(0, 0.046, -0.040) * K)
	_box(Vector3(0.022, 0.032, 0.190) * K, Vector3(0, 0.068, -0.075) * K)
	_box(Vector3(0.010, 0.004, 0.050) * K, Vector3(0, 0.013, -0.060) * K)
	_box(Vector3(0.010, 0.026, 0.004) * K, Vector3(0, 0.026, -0.086) * K)
	right_grip = _marker(Vector3(0.014, 0.010, -0.012) * K, Vector3(0.11, 0.10, -0.98), Vector3(-0.25, 0.96, 0.11))     # turned as the ready-made hand of pistol 43: web behind the frame, wrist in line
	left_grip = _marker(Vector3(-0.014, -0.020, -0.020) * K, Vector3(0.18, -0.30, -1), Vector3(0.25, 1, -0.3)); left_thumb = {"angles": [12.0, 6.0, 6.0], "oppose": 4.0}
	# measured on the ready-made hand of pistol 43: the web sits behind the frame and the wrist in line with the barrel
	var z := -Vector3(0.113, 0.142, -0.983); var y := Vector3(-0.25, 0.962, 0.110); y = (y - y.dot(z) * z).normalized(); z = z.normalized()
	right_fixed = {"hand": Transform3D(Basis(y.cross(z), y, z), Vector3(0.012, -0.001, 0.058)), "pose": {"angles": [[8.0, 20.0, 44.0], [-6.0, 62.0, 36.0], [70.0, 78.0, 46.0], [80.0, 68.0, 43.0], [79.0, 50.0, 55.0]], "oppose": 32.0, "splay": [0.0, 0.0, 0.0, 0.0, 0.0]}}
	right_style = HandSolver.Style.TRIGGER; left_wraps_right = true; thumb_oppose = 44; left_thumb_oppose = 24; hold_position = Vector3(0.05, -0.125, -0.44); elbow = Vector3(0.8, -0.7, 0.1); shoulder = Vector3(-0.07, 0.05, 0.10)
	shoots = true; rpm = 420; recoil = 1.2; muzzle = Vector3(0, BORE_Y, -0.1825 * K); ejection = Vector3(0.014, 0.080, -0.055) * K
	sight = Vector3(0, 0.0868, 0.008) * K; eye_relief = 0.40
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-15)); var down := tilt * Vector3.DOWN
	var s := BoxShape3D.new(); s.size = Vector3(0.022, 0.110, 0.036) * K; mag_shapes = [[s, Transform3D(tilt, tilt * Vector3(0, -0.012, 0) * K)]]
	mag_grip = _marker(tilt * Vector3(-0.011, -0.040, 0.004) * K, Vector3(0.1, 0.25, -1), Vector3.UP)
	mag_out = down * 0.14; mag_drops = true; mag_slide = down * 0.075; catch_move = Vector3(-0.045, 0.045, 0.03)
	reload_turn = Vector3(0.35, 0.25, -0.20); reload_shift = Vector3(0.0, 0.05, 0.03); fill(13)
	seat = Vector3(0, BORE_Y, -0.176 * K); work_hold = Transform3D(Basis.from_euler(Vector3(0.22, 0.55, 0.05)), Vector3(0.115, -0.165, -0.300))
	var q := Models.suppressor(1, 0.0150)
	if q: add_suppressor(q.node, q.length, 0.0150)

func shot() -> void: super.shot(); _slide_t = 0.0

func advance(delta: float, pull: float) -> void:
	super.advance(delta, pull); _slide_t += delta
	var open := maxf(0.0, 1.0 - absf(_slide_t - 0.035) / 0.035)
	if capacity > 0 and (rounds == 0 and not reloading() and _slide_t > 0.035 or reloading() and locked_open()): open = 1.0     # stays open when empty
	_slide.position.z = TRAVEL * open; _trigger.rotation.x = -0.20 * pull
