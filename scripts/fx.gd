class_name Fx
extends Node3D
## Smoke, fire, sparks, tracers and the shared meshes and materials.
## Every puff is one instance in a ring buffer; its whole life is computed in the vertex shader from its birth time.

static var on := false
static var I: Fx
static var dark: StandardMaterial3D
static var white: StandardMaterial3D
static var glass: StandardMaterial3D
static var trail_mat: StandardMaterial3D
static var flame_shader: Shader
static var cone_shader: Shader
static var flame_mesh: ArrayMesh
static var cone_mesh: ArrayMesh
static var _skins := {}
static var _missiles := {}

const MAXB := 420
var mm := MultiMesh.new()
var mat := ShaderMaterial.new()
var at := 0
var now := 0.0
var tr := MultiMesh.new()
var lights: Array[OmniLight3D] = []

static func rdir(k: float) -> Vector3: return Vector3(randf_range(-k, k), randf_range(-k, k), randf_range(-k, k))

static func setup() -> void: # once, before any aircraft is made
	on = DisplayServer.get_name() != "headless"
	if not on or dark: return
	dark = _std(Color(.05, .055, .06), .6, .3); white = _std(Color(.72, .73, .72), .45, .1); glass = _std(Color(.16, .11, .04), .06, .75); glass.clearcoat_enabled = true
	trail_mat = StandardMaterial3D.new(); trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; trail_mat.vertex_color_use_as_albedo = true; trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED; trail_mat.disable_receive_shadows = true
	flame_shader = load("res://shaders/flame.gdshader"); cone_shader = load("res://shaders/vapour.gdshader")
	flame_mesh = _tube(14, 24, func(v): return .62 * (1.0 - .78 * v) * (1.0 + .25 * sin(v * 5.0)), 8.5); cone_mesh = _tube(10, 32, func(v): return 1.3 + 3.9 * pow(v, .8), 3.4)

static func _std(c: Color, r: float, m: float) -> StandardMaterial3D: var s := StandardMaterial3D.new(); s.albedo_color = c; s.roughness = r; s.metallic = m; return s

static func skin(k: String) -> ShaderMaterial:
	if not _skins.has(k):
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/skin.gdshader"); _skins[k] = m; m.set_shader_parameter("detail_map", World._image("res://terrain/detail.png.bin"))
		if k == "mig": m.set_shader_parameter("a", Color(.30, .36, .38)); m.set_shader_parameter("b", Color(.15, .22, .24)); m.set_shader_parameter("belly", Color(.36, .42, .46)); m.set_shader_parameter("metal", .12)
	return _skins[k]

static func _tube(rows: int, seg: int, rad: Callable, length: float) -> ArrayMesh: # open tube along +Z, uv.y runs from 0 to 1
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows + 1:
		for s in seg + 1:
			var v := float(r) / rows; var a := TAU * s / seg; var d := Vector3(cos(a), sin(a), 0); st.set_normal(d); st.set_uv(Vector2(float(s) / seg, v)); st.add_vertex(d * rad.call(v) + Vector3(0, 0, v * length))
	for r in rows: for s in seg:
		var k := r * (seg + 1) + s; for i in [k, k + 1, k + seg + 1, k + 1, k + seg + 2, k + seg + 1]: st.add_index(i)
	return st.commit()

static func missile_node(id: String) -> MeshInstance3D:
	if not _missiles.has(id):
		var big := id in ["r27", "aim120"]; var l := 3.7 if big else 2.9; var r := .11 if big else .075; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var turn := Basis(Vector3.RIGHT, -PI / 2)
		var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r; c.height = l; c.radial_segments = 14; c.rings = 1; st.append_from(c, 0, Transform3D(turn, Vector3.ZERO))
		var n := CylinderMesh.new(); n.top_radius = .012; n.bottom_radius = r; n.height = r * 5; n.radial_segments = 14; n.rings = 1; st.append_from(n, 0, Transform3D(turn, Vector3(0, 0, -l / 2 - r * 2.5)))
		for z in [[l * .42, .5, .34], [-l * (.05 if big else .36), .34 if big else .2, .42 if big else .2]]:
			for k in 2: var b := BoxMesh.new(); b.size = Vector3((r + z[1] * .55) * 2, .014, z[2]); st.append_from(b, 0, Transform3D(Basis(Vector3.BACK, PI / 4 + k * PI / 2), Vector3(0, 0, z[0])))
		_missiles[id] = st.commit()
	var m := MeshInstance3D.new(); m.mesh = _missiles[id]; m.material_override = white; return m

func _ready() -> void:
	I = self
	if not on: return
	var qm := QuadMesh.new(); qm.size = Vector2(2, 2); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; mm.mesh = qm; mm.instance_count = 3000 if OS.has_feature("mobile") else 8000
	mm.custom_aabb = AABB(Vector3.ONE * -3e4, Vector3.ONE * 6e4)
	for i in mm.instance_count: mm.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3(.01, -99, 0)), Vector3.ZERO))
	mat.shader = load("res://shaders/puff.gdshader"); mat.render_priority = 5; mat.set_shader_parameter("sun_dir", World.SUN); mat.set_shader_parameter("noise_tex", World._image("res://terrain/detail.png.bin"))
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = mat; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(n)
	var bm := BoxMesh.new(); bm.size = Vector3(.16, .16, 13); tr.transform_format = MultiMesh.TRANSFORM_3D; tr.use_colors = true; tr.mesh = bm; tr.instance_count = MAXB; tr.visible_instance_count = 0; tr.custom_aabb = mm.custom_aabb
	var tm := StandardMaterial3D.new(); tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; tm.vertex_color_use_as_albedo = true; tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; tm.albedo_color = Color(4, 4, 4); tm.render_priority = 6; tm.disable_fog = true
	var tn := MultiMeshInstance3D.new(); tn.multimesh = tr; tn.material_override = tm; tn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(tn)
	for i in 3: var l := OmniLight3D.new(); l.light_energy = 0; l.omni_range = 260; l.light_color = Color(1, .6, .3); add_child(l); lights.append(l)

func step(dt: float) -> void:
	now += dt
	if not on: return
	mat.set_shader_parameter("now", now)
	for l in lights: l.light_energy = maxf(0, l.light_energy - l.light_energy * 6 * dt); l.visible = l.light_energy > .05

## heat > 0 makes the puff glow and burn out to `c`; kind 1 is a small bright spark
func puff(p: Vector3, v: Vector3, life: float, c: Color, alpha: float, s0: float, s1: float, drag := 1.0, heat := 0.0, kind := 0.0) -> void:
	if not on: return
	mm.set_instance_transform(at, Transform3D(Basis(v, Vector3(s0, s1, drag), Vector3(life, now, 0)), p)); mm.set_instance_color(at, Color(c.r, c.g, c.b, alpha)); mm.set_instance_custom_data(at, Color(heat, kind, randf(), 0)); at = (at + 1) % mm.instance_count

func explode(p: Vector3, v: Vector3, k: float) -> void:
	if not on: return
	var n := int(26 * k) + 8
	for i in n: var d := rdir(1).normalized(); puff(p + d * 3 * k, v * .35 + d * randf_range(10, 46) * k, randf_range(.7, 1.5), Color(.09, .07, .06), .95, 4 * k, randf_range(13, 22) * k, 2.4, randf_range(1.1, 2.0))
	for i in n: var d := rdir(1).normalized(); var c := randf_range(.05, .16); puff(p + d * 5 * k, v * .2 + d * randf_range(6, 26) * k + Vector3.UP * 5, randf_range(3, 6.5), Color(c, c * .96, c * .92), .8, 6 * k, randf_range(24, 42) * k, 1.6, .25)
	for i in int(34 * k): var d := rdir(1).normalized(); puff(p, v * .5 + d * randf_range(60, 190) * k, randf_range(.5, 1.6), Color(1, .6, .25), 1, .45, .1, .9, 1.6, 1)
	for i in int(5 * k): # burning pieces with their own smoke
		var d := rdir(1).normalized() * randf_range(40, 110) * k + v * .5
		for j in 30: puff(p + d * j * .026 + Vector3.DOWN * j * j * .012, d * .15 + rdir(1.5), 1.0 + j * .05, Color(.13, .12, .11), .55, 1.0 + randf(), randf_range(3.5, 6), 1, j * .03)
	puff(p, v * .4, .16, Color(1, .85, .6), 1, 16 * k, 34 * k, 1, 3, 1)
	var l := lights[0]
	for o in lights: if o.light_energy < l.light_energy: l = o
	l.position = p; l.light_energy = 40 * k

func splash(p: Vector3) -> void:
	if not on: return
	for i in 4: puff(p, Vector3(randf_range(-3, 3), 14 + i * 6, randf_range(-3, 3)), .9, Color(.85, .88, .92), .6, 1.5, 6 + i, 1.8)

func spark(p: Vector3, v: Vector3) -> void:
	for i in 7: puff(p, v + rdir(45), randf_range(.15, .4), Color(1, .75, .4), 1, .3, .05, 1, 1.5, 1)
	puff(p, v * .9, .5, Color(.3, .3, .3), .5, 1, 4, 1, .8)

func tracers(b: Array) -> void:
	if not on: return
	tr.visible_instance_count = b.size()
	for i in b.size(): tr.set_instance_transform(i, Transform3D(b[i].basis, b[i].p)); tr.set_instance_color(i, Color(1, .62, .2) if b[i].mine else Color(.35, 1, .4))
