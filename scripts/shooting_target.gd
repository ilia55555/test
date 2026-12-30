class_name ShootingTarget
extends StaticBody3D
## Paper bullseye on a wooden stand; origin on the ground, faces +Z.

signal scored(points: int, total: int, shots: int)

const SIZE := 0.8
const RING := 0.035                              ## same as tools/build_range.py
const CENTER := Vector3(0, 1.5, 0.012)

var total := 0
var shots := 0

func _ready() -> void:
	var paper := StandardMaterial3D.new(); paper.albedo_texture = preload("res://assets/range/target.jpg"); paper.roughness = 0.95
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color(0.23, 0.15, 0.085); wood.roughness = 0.85
	_part(Vector3(SIZE + 0.06, SIZE + 0.06, 0.02), Vector3(0, CENTER.y, 0), wood)
	for x: float in [-0.36, 0.36]:
		_part(Vector3(0.05, 1.95, 0.04), Vector3(x, 0.975, -0.03), wood)
		_part(Vector3(0.05, 0.05, 0.70), Vector3(x, 0.025, -0.03), wood)
	var q := QuadMesh.new(); q.size = Vector2(SIZE, SIZE); q.material = paper
	var m := MeshInstance3D.new(); m.mesh = q; m.position = CENTER; add_child(m)

func _part(size: Vector3, p: Vector3, mat: Material) -> void:
	var b := BoxMesh.new(); b.size = size; b.material = mat
	var m := MeshInstance3D.new(); m.mesh = b; m.position = p; add_child(m)
	var s := BoxShape3D.new(); s.size = size
	var c := CollisionShape3D.new(); c.shape = s; c.position = p; add_child(c)

## Points for a global hit position: 10 in the middle ... 1, 0 outside the rings.
func points_at(at: Vector3) -> int:
	var p := to_local(at) - CENTER
	return maxi(0, 10 - int(Vector2(p.x, p.y).length() / RING))

func on_paper(at: Vector3) -> bool:
	var p := to_local(at) - CENTER
	return absf(p.x) < SIZE / 2 and absf(p.y) < SIZE / 2 and absf(p.z) < 0.01

func hit(at: Vector3) -> int:
	var pts := points_at(at) if on_paper(at) else 0
	total += pts; shots += 1; scored.emit(pts, total, shots)
	return pts

func reset() -> void:
	total = 0; shots = 0; scored.emit(-1, 0, 0)
