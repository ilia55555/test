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

func left_hand(_solver: HandSolver, normal: Dictionary, _view: Transform3D) -> Dictionary: return normal
