extends AnimatableBody3D
## The moving board of a PopUp: passes hits on.
var owner_target: PopUp
func hit(at: Vector3) -> int: return owner_target.hit(at)
