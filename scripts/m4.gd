class_name M4
extends Gun
## M4 put together from the modular kit, with a red dot and a suppressor from the other downloads.

const K := 1.12                                  ## model scale; numbers below are for 1.0
const UNIT := 0.0092 * K                         ## kit unit in metres
const GRIP := Vector3(0, -4.5, -13.5)            ## kit point that becomes the origin
const BORE_Y := 0.07385 * K
const RAIL := 0.1192                             ## top of the rail in metres
const PARTS := {"Upper": "Upper", "Lower": "Lower", "Magazine": "Magazine", "Grip3": "Grip", "Trigger": "Trigger", "Stock3": "Stock", "Handguard": "Handguard", "Suppressor": "Suppressor"}
const PIVOTS := {"Trigger": Vector3(0, -1.9, -7.4), "Suppressor": Vector3(0, 3.527, 35.486)}

var _trigger: Node3D

func _init() -> void:
	name = "m4"; long_gun = true; moves = 0.45
	var kit := Models.create("m4"); var node := {}; var turn := Basis(Vector3.UP, PI).scaled(Vector3.ONE * UNIT)
	for k: String in PARTS:
		var pivot: Vector3 = PIVOTS.get(PARTS[k], GRIP)
		var n := Models.part(kit.find_child(k, true, false), kit, Transform3D(turn, turn * -pivot)); n.name = PARTS[k]; n.position = turn * (pivot - GRIP); node[PARTS[k]] = n
		if k != "Suppressor": add_child(n)
	kit.free(); _trigger = node.Trigger; magazine = node.Magazine
	_box(Vector3(0.0305, 0.105, 0.041) * K, Vector3(0, -0.026, 0.004) * K, -23)                     # grip
	_box(Vector3(0.030, 0.050, 0.200) * K, Vector3(0, 0.055, -0.070) * K)                           # receiver
	_box(Vector3(0.026, 0.110, 0.058) * K, Vector3(0, -0.020, -0.132) * K, 8)                       # magazine
	_box(Vector3(0.010, 0.004, 0.055) * K, Vector3(0, -0.012, -0.066) * K)                          # trigger guard
	_cylinder(0.0265 * K, 0.235 * K, Vector3(0, BORE_Y / K, -0.250) * K)                                    # handguard
	right_grip = _marker(Vector3(0.016, -0.024, 0.006) * K, Vector3(0, -0.20, -1), Vector3.UP)
	left_grip = _marker(Vector3(0, BORE_Y / K - 0.027, -0.275) * K, Vector3(1, 0.0, -0.75), Vector3(-0.75, 0, -1))
	right_style = HandSolver.Style.TRIGGER; thumb_oppose = 45; left_thumb_oppose = 20
	hold_position = Vector3(0.105, -0.185, -0.30); hold_rotation = Vector3(3.0, 9.0, 0.0)
	shoots = true; automatic = true; rpm = 750; recoil = 0.6; muzzle = Vector3(0, BORE_Y, -0.4145 * K); ejection = Vector3(0.026, 0.072, -0.075) * K
	sight = Vector3(0, 0.1349, -0.0417) * K; eye_relief = 0.115
	mag_grip = _marker(Vector3(-0.0135, -0.072, -0.136) * K, Vector3(0.12, 0.10, -1), Vector3.UP)
	var b := BoxShape3D.new(); b.size = Vector3(0.027, 0.150, 0.062) * K
	mag_shapes = [[b, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(8)), Vector3(0, -0.045, -0.136) * K)]]
	catch_move = Vector3(-0.022, 0.105, 0.045) * K
	fill(30)
	var dot := Models.red_dot(0.0716)
	if dot:
		# the folding iron sights would stand in front of it
		Models.cut(node.Upper, func(v: Vector3) -> bool: return v.y > RAIL and v.z > -0.07)
		Models.cut(node.Handguard, func(v: Vector3) -> bool: return v.y > RAIL)
		dot.position = Vector3(0, sight.y, -0.062); add_child(dot); sight.z = dot.position.z; eye_relief = 0.095
	seat = Vector3(0, BORE_Y, -0.391 * K)
	var s := Models.suppressor(2, 0.0162)
	if s: node.Suppressor.free(); add_suppressor(s.node, s.length, 0.0162)
	else: add_suppressor(node.Suppressor, 0.1265 * K, 0.0145 * K)

func advance(delta: float, pull: float) -> void:
	_trigger.rotation.x = -0.22 * pull; super.advance(delta, pull)
