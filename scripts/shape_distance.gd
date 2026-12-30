class_name ShapeDistance
extends RefCounted
## Distance from a point to collision shapes, without the physics server
## (exact for primitives and trimeshes, iterative for convex hulls).

var _shapes: Array = []                          # [Shape3D, inverse transform, points]

func _init(obstacles: Array) -> void:
	for o in obstacles:
		var pts := PackedVector3Array()
		if o[0] is ConvexPolygonShape3D: pts = o[0].points
		elif o[0] is ConcavePolygonShape3D: pts = o[0].get_faces()
		_shapes.append([o[0], (o[1] as Transform3D).affine_inverse(), pts])

func distance(p: Vector3) -> float:
	var best := 1e9
	for s in _shapes: best = minf(best, _one(s[0], s[1] * p, s[2]))
	return best

func hits_capsule(a: Vector3, b: Vector3, r: float) -> bool:
	# march along the axis; every distance tells how far the next hit can be
	var length := a.distance_to(b); var t := 0.0
	while true:
		var d := distance(a.lerp(b, t / length)) - r
		if d <= 0.0: return true
		if t >= length: return false
		t = minf(t + maxf(d, 0.0015), length)
	return false

static func _one(shape: Shape3D, p: Vector3, pts: PackedVector3Array) -> float:
	if shape is BoxShape3D:
		var q: Vector3 = p.abs() - shape.size * 0.5
		return q.max(Vector3.ZERO).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0)
	if shape is SphereShape3D: return p.length() - shape.radius
	if shape is CapsuleShape3D:
		var h: float = shape.height * 0.5 - shape.radius
		return Vector3(p.x, p.y - clampf(p.y, -h, h), p.z).length() - shape.radius
	if shape is CylinderShape3D:
		var d := Vector2(Vector2(p.x, p.z).length() - shape.radius, absf(p.y) - shape.height * 0.5)
		return d.max(Vector2.ZERO).length() + minf(maxf(d.x, d.y), 0.0)
	if shape is ConvexPolygonShape3D: return _hull(p, pts)
	if shape is ConcavePolygonShape3D:
		var best := 1e9
		for i in range(0, pts.size(), 3): best = minf(best, _triangle(p, pts[i], pts[i + 1], pts[i + 2]))
		return best
	return 1e9

static func _hull(p: Vector3, pts: PackedVector3Array) -> float:
	if pts.is_empty(): return 1e9
	var x := pts[0]
	for i in 32:
		var dir := p - x
		if dir.length_squared() < 1e-9: return 0.0
		var far := pts[0]; var m := -1e9
		for v in pts:
			var k := v.dot(dir)
			if k > m: m = k; far = v
		if m - x.dot(dir) < 1e-8: break
		x = Geometry3D.get_closest_point_to_segment(p, x, far)
	return p.distance_to(x)

static func _triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a)
	if n.length_squared() > 1e-16:
		n = n.normalized()
		var q := p - n * n.dot(p - a)
		if (b - a).cross(q - a).dot(n) >= 0.0 and (c - b).cross(q - b).dot(n) >= 0.0 and (a - c).cross(q - c).dot(n) >= 0.0: return p.distance_to(q)
	return minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)), minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)), p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a))))
