class_name DemoItems
## Simple test props built from primitives (visual = collision), one per kind of grip.

static func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal; return m

static func _part(root: Grippable, shape: Shape3D, x: Transform3D, m: Material) -> void:
	var c := CollisionShape3D.new(); c.shape = shape; c.transform = x; root.add_child(c)
	var mi := MeshInstance3D.new(); var mesh: PrimitiveMesh
	if shape is BoxShape3D: mesh = BoxMesh.new(); mesh.size = shape.size
	elif shape is SphereShape3D: mesh = SphereMesh.new(); mesh.radius = shape.radius; mesh.height = shape.radius * 2.0
	else: mesh = CylinderMesh.new(); mesh.top_radius = shape.radius; mesh.bottom_radius = shape.radius; mesh.height = shape.height
	mi.mesh = mesh; mi.material_override = m; c.add_child(mi)

static func _box(r: Grippable, s: Vector3, p: Vector3, m: Material, rot := Vector3.ZERO) -> void:
	var b := BoxShape3D.new(); b.size = s; _part(r, b, Transform3D(Basis.from_euler(rot * PI / 180.0), p), m)

static func _cyl(r: Grippable, rad: float, h: float, p: Vector3, m: Material, rot := Vector3.ZERO) -> void:
	var b := CylinderShape3D.new(); b.radius = rad; b.height = h; _part(r, b, Transform3D(Basis.from_euler(rot * PI / 180.0), p), m)

## Marker from the direction of the fingers and of the thumb.
static func _grip(r: Grippable, pos: Vector3, fingers: Vector3, thumb: Vector3) -> Marker3D:
	var z := -fingers.normalized(); var y := (thumb - thumb.dot(z) * z).normalized()
	var m := Marker3D.new(); m.transform = Transform3D(Basis(y.cross(z), y, z), pos); r.add_child(m); return m

static func names() -> Array[String]:
	return ["pistol", "rifle", "flashlight", "ball", "can", "bat", "crate", "card", "pen"]

static func create(kind: String) -> Grippable:
	var r := Grippable.new(); r.name = kind
	var steel := _mat(Color(0.10, 0.105, 0.11), 0.38, 0.85); var poly := _mat(Color(0.055, 0.055, 0.058), 0.7)
	var tan_ := _mat(Color(0.30, 0.24, 0.16), 0.75); var orange := _mat(Color(0.75, 0.22, 0.05), 0.6)
	match kind:
		"pistol":
			_box(r, Vector3(0.029, 0.096, 0.046), Vector3(0, -0.006, 0), tan_, Vector3(-16, 0, 0))
			_box(r, Vector3(0.026, 0.022, 0.165), Vector3(0, 0.046, -0.058), tan_)
			_box(r, Vector3(0.027, 0.030, 0.190), Vector3(0, 0.072, -0.062), steel)
			_box(r, Vector3(0.010, 0.004, 0.055), Vector3(0, 0.004, -0.058), tan_)
			_box(r, Vector3(0.010, 0.034, 0.004), Vector3(0, 0.020, -0.086), tan_)
			r.right_grip = _grip(r, Vector3(0.015, 0.004, 0.002), Vector3(0, -0.10, -1), Vector3.UP)
			r.left_grip = _grip(r, Vector3(-0.015, -0.012, -0.012), Vector3(0.10, -0.42, -1), Vector3(0, 1, -0.3))
			r.right_style = HandSolver.Style.TRIGGER; r.left_wraps_right = true
			r.thumb_oppose = 44; r.left_thumb_oppose = 24; r.hold_position = Vector3(0.05, -0.130, -0.40)
		"rifle":
			_box(r, Vector3(0.030, 0.100, 0.044), Vector3(0, -0.012, 0), poly, Vector3(-20, 0, 0))
			_box(r, Vector3(0.036, 0.062, 0.230), Vector3(0, 0.070, -0.060), steel)
			_box(r, Vector3(0.024, 0.150, 0.060), Vector3(0, -0.020, -0.125), poly, Vector3(10, 0, 0))
			_cyl(r, 0.024, 0.250, Vector3(0, 0.078, -0.300), tan_, Vector3(90, 0, 0))
			_cyl(r, 0.009, 0.140, Vector3(0, 0.082, -0.490), steel, Vector3(90, 0, 0))
			_box(r, Vector3(0.030, 0.070, 0.180), Vector3(0, 0.055, 0.145), poly)
			_box(r, Vector3(0.022, 0.030, 0.060), Vector3(0, 0.118, -0.060), steel)
			r.right_grip = _grip(r, Vector3(0.016, 0.0, 0.0), Vector3(0, -0.14, -1), Vector3.UP)
			r.left_grip = _grip(r, Vector3(0, 0.054, -0.270), Vector3(1, 0.0, -0.75), Vector3(-0.75, 0, -1))
			r.right_style = HandSolver.Style.TRIGGER; r.thumb_oppose = 45; r.left_thumb_oppose = 20
			r.hold_position = Vector3(0.095, -0.200, -0.27)
		"flashlight":
			_cyl(r, 0.0135, 0.130, Vector3.ZERO, steel, Vector3(90, 0, 0))
			_cyl(r, 0.0190, 0.035, Vector3(0, 0, -0.080), steel, Vector3(90, 0, 0))
			r.right_grip = _grip(r, Vector3(0, -0.0135, 0.008), Vector3(-1, 0.0, -0.25), Vector3(-0.25, 0, -1))
			r.hold_position = Vector3(0.12, -0.085, -0.36)
		"ball":
			var s := SphereShape3D.new(); s.radius = 0.036; _part(r, s, Transform3D.IDENTITY, orange)
			r.right_grip = _grip(r, Vector3(0.036, 0, 0.012), Vector3(0, 0.25, -1), Vector3(0.0, 1, 0))
			r.splay = 7; r.hold_position = Vector3(0.12, -0.055, -0.40); r.hold_rotation = Vector3(8, 0, -35)
		"can":
			_cyl(r, 0.031, 0.125, Vector3.ZERO, _mat(Color(0.45, 0.47, 0.5), 0.3, 0.9))
			r.right_grip = _grip(r, Vector3(0.031, 0, 0.010), Vector3(0, 0, -1), Vector3.UP); r.hold_position = Vector3(0.12, -0.065, -0.40)
		"bat":
			_cyl(r, 0.0155, 0.36, Vector3(0, 0.02, 0), tan_); _cyl(r, 0.031, 0.42, Vector3(0, 0.40, 0), tan_)
			r.right_grip = _grip(r, Vector3(0.0155, 0.055, 0.0), Vector3(0, 0, -1), Vector3.UP)
			r.left_grip = _grip(r, Vector3(-0.0155, -0.045, 0.0), Vector3(0.2, 0, -1), Vector3.UP)
			r.hold_position = Vector3(0.05, -0.135, -0.40); r.hold_rotation = Vector3(-28, 0, 14)
		"crate":
			_box(r, Vector3(0.20, 0.13, 0.16), Vector3.ZERO, tan_)
			r.right_grip = _grip(r, Vector3(0.10, 0.02, 0.0), Vector3(0, -0.1, -1), Vector3.UP)
			r.left_grip = _grip(r, Vector3(-0.10, 0.02, 0.0), Vector3(0, -0.1, -1), Vector3.UP)
			r.thumb_oppose = 34; r.left_thumb_oppose = 34; r.splay = 6; r.hold_position = Vector3(0, -0.16, -0.40)
		"card":
			_box(r, Vector3(0.0016, 0.054, 0.086), Vector3(0, 0, -0.035), _mat(Color(0.8, 0.82, 0.85), 0.35))
			r.right_grip = _grip(r, Vector3.ZERO, Vector3(-0.2, 0.0, -1), Vector3.UP); r.right_style = HandSolver.Style.PINCH
			r.hold_position = Vector3(0.09, -0.035, -0.40); r.hold_rotation = Vector3(10, 35, 0)
		"pen":
			_cyl(r, 0.0045, 0.14, Vector3(0, 0, -0.01), orange, Vector3(72, 0, 0))
			r.right_grip = _grip(r, Vector3.ZERO, Vector3(-0.2, 0.0, -1), Vector3.UP); r.right_style = HandSolver.Style.PINCH
			r.hold_position = Vector3(0.09, -0.035, -0.38)
	return r
