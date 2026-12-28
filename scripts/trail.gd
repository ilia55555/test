class_name Trail
extends MeshInstance3D
## Thin vapour ribbon that always faces the camera.
const LEN := 34
var pts: Array[Vector3] = []
var str_: Array[float] = []
var im := ImmediateMesh.new()

func _init() -> void:
	mesh = im; top_level = true; material_override = Fx.trail_mat; cast_shadow = SHADOW_CASTING_SETTING_OFF; extra_cull_margin = 400

func add(p: Vector3, k: float) -> void:
	pts.push_front(p); str_.push_front(k)
	if pts.size() > LEN: pts.pop_back(); str_.pop_back()
	im.clear_surfaces()
	if pts.size() < 3 or str_.max() < .02: return
	var cam := get_viewport().get_camera_3d()
	if not cam: return
	global_transform = Transform3D(Basis.IDENTITY, p); im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in pts.size():
		var d := pts[maxi(i - 1, 0)] - pts[mini(i + 1, pts.size() - 1)]; var s := d.cross(pts[i] - cam.global_position).normalized() * (.05 + .011 * i); var f := float(i) / LEN
		im.surface_set_color(Color(1, 1, 1, str_[i] * (1 - f) * minf(1, i * .5) * .5))
		im.surface_add_vertex(pts[i] - p + s); im.surface_set_color(Color(1, 1, 1, str_[i] * (1 - f) * minf(1, i * .5) * .5)); im.surface_add_vertex(pts[i] - p - s)
	im.surface_end()
