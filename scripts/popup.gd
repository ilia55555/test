class_name PopUp
extends StaticBody3D
## Pop-up target of a gunman or a civilian; origin on the ground, faces +Z.

signal down(target: PopUp, head: bool)

var civil := false
var standing := false
var gone := false                                ## was hit
var _hinge := AnimatableBody3D.new()
var _w := 0.0
var _sound := AudioStreamPlayer3D.new()

static func create(is_civil: bool) -> PopUp: var p := PopUp.new(); p.civil = is_civil; return p

func _ready() -> void:
	var base := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.5, 0.06, 0.24); b.material = Surfaces.plain("steel", Color(0.09, 0.09, 0.095), 0.5, 0.6); base.mesh = b; base.position.y = 0.03; add_child(base)
	var m := StandardMaterial3D.new(); m.albedo_texture = load("res://assets/range/%s.jpg" % ("civil" if civil else "hostile")); m.roughness = 0.95
	var board := MeshInstance3D.new(); var x := BoxMesh.new(); x.size = Vector3(0.86, 1.72, 0.02); x.material = Surfaces.plain("card", Color(0.30, 0.23, 0.15), 0.95); board.mesh = x; board.position.y = 0.90; _hinge.add_child(board)
	var q := QuadMesh.new(); q.size = Vector2(0.86, 1.72); q.material = m; var face := MeshInstance3D.new(); face.mesh = q; face.position = Vector3(0, 0.90, 0.0115); _hinge.add_child(face)
	var c := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = x.size; c.shape = s; c.position.y = 0.90; _hinge.add_child(c)
	_hinge.set_script(preload("res://scripts/popup_board.gd")); _hinge.set("owner_target", self); _hinge.sync_to_physics = false; _hinge.set_meta("kind", "paper"); _hinge.position.y = 0.04; _hinge.rotation.x = -PI / 2; add_child(_hinge)
	_sound.stream = preload("res://assets/sounds/popup.wav"); _sound.bus = "Effects"; _sound.unit_size = 8.0; add_child(_sound)

func rise() -> void:
	if standing or gone: return
	standing = true; _sound.play()

func lower() -> void: standing = false

func hit(at: Vector3) -> int:
	if gone or not standing: return 0
	gone = true; standing = false; _sound.play(); var head := _hinge.to_local(at).y > 1.38; down.emit(self, head); return 0 if civil else 10

func _physics_process(delta: float) -> void:
	_w = move_toward(_w, float(standing), delta * (4.0 if standing else 3.0)); _hinge.rotation.x = -PI / 2 * (1.0 - smoothstep(0.0, 1.0, _w))
