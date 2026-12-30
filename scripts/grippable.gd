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
@export var trigger_pose: Array = [22.0, 34.0, 18.0]
## Left fingers also collide with the right hand (two-handed pistol grip).
@export var left_wraps_right := false

@export_group("Shooting")
@export var shoots := false
@export var automatic := false
@export var rpm := 400.0
@export var recoil := 1.0
@export var muzzle := Vector3.ZERO
@export var ejection := Vector3.ZERO                       ## where casings leave, zero = none
@export var sight := Vector3.ZERO                          ## rear sight, the front sight is straight ahead of it; zero = cannot aim
@export var eye_relief := 0.10                             ## camera to rear sight while aiming

func obstacles() -> Array:
	var out := []
	for c: CollisionShape3D in find_children("*", "CollisionShape3D", true, false):
		var x := c.transform; var p := c.get_parent()
		while p != self:
			if p is Node3D: x = (p as Node3D).transform * x
			p = p.get_parent()
		out.append([c.shape, x])
	return out

## Hooks for items with their own animation (see m4.gd).
func busy() -> bool: return false

func finish_action() -> void: pass

func advance(_delta: float, _pull: float) -> void: pass

## Item transform in camera space.
func carry() -> Transform3D:
	return Transform3D(Basis.from_euler(hold_rotation * PI / 180.0), hold_position)

## Item transform in camera space with the sights on the middle of the screen.
func aim_pose() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0, -eye_relief) - sight)

func muzzle_point() -> Vector3: return muzzle

func is_suppressed() -> bool: return false

## Distance from the camera to the end of the item in the normal hold.
func length_ahead() -> float: return -hold_position.z - muzzle_point().z + 0.08

func left_hand(_solver: HandSolver, normal: Dictionary, _view: Transform3D) -> Dictionary: return normal
