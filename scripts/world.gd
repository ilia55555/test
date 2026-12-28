class_name World
extends Node3D
## Terrain, sea, forest, sky, clouds and light. All of it reads the maps baked by tools/.

const N := 2048
const CELL := 20.0
static var SUN := Vector3(-.62, .30, -.77).normalized()
static var H: PackedFloat32Array

var levels: Array[Node3D] = []
var env: Environment
var sun: DirectionalLight3D
var sea: MeshInstance3D
var land_mat := ShaderMaterial.new()
var sea_mat := ShaderMaterial.new()
var cloud_mat := ShaderMaterial.new()
var clouds: MeshInstance3D
var woods: Array[ShaderMaterial] = []
var wood_nodes: Array[MultiMeshInstance3D] = []
var maps := {}
var t := 0.0

static func height(x: float, z: float) -> float:
	var u := clampf(x / CELL + 1024.0, 0.0, 2046.9); var v := clampf(z / CELL + 1024.0, 0.0, 2046.9)
	var i := int(u); var j := int(v); var k := j * N + i; u -= i; v -= j
	return lerpf(lerpf(H[k], H[k + 1], u), lerpf(H[k + N], H[k + N + 1], u), v)

static func ground(x: float, z: float) -> float: return maxf(0.0, height(x, z))

static func load_heights() -> void:
	if H.is_empty(): H = _gunzip("res://terrain/height.bin").to_float32_array()

static func _gunzip(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)

static func _image(path: String) -> ImageTexture:
	var im := Image.new(); im.load_png_from_buffer(FileAccess.get_file_as_bytes(path)); im.generate_mipmaps(); return ImageTexture.create_from_image(im)

func _ready() -> void:
	load_heights()
	if DisplayServer.get_name() == "headless": return # rules only, nothing to draw
	maps = {height_map = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RF, H.to_byte_array())), mask_map = _image("res://terrain/masks.png.bin"), light_map = _image("res://terrain/light.png.bin"), detail_map = _image("res://terrain/detail.png.bin"), sun_dir = SUN}
	_sky(); _land(); _sea(); _forest(); _clouds()

func _mat(m: ShaderMaterial, path: String) -> ShaderMaterial:
	m.shader = load(path)
	for k in maps: m.set_shader_parameter(k, maps[k])
	return m

func _sky() -> void:
	var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/sky.gdshader"); sm.set_shader_parameter("sun_dir", SUN); sm.set_shader_parameter("detail_map", maps.detail_map)
	var sky := Sky.new(); sky.sky_material = sm; sky.radiance_size = Sky.RADIANCE_SIZE_256; sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env = Environment.new(); env.background_mode = Environment.BG_SKY; env.sky = sky; env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_energy = 1.0; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES; env.tonemap_exposure = 1.0; env.tonemap_white = 7.0
	env.glow_enabled = true; env.glow_intensity = .55; env.glow_bloom = .03; env.glow_hdr_threshold = 1.15; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT if false else Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true; env.fog_light_color = Color(.55, .62, .70); env.fog_density = .000052; env.fog_aerial_perspective = .85; env.fog_sun_scatter = .22; env.fog_sky_affect = 0.0; env.fog_height = 60.0; env.fog_height_density = .00012
	env.ssao_radius = 2.5; env.ssao_intensity = 1.6; env.adjustment_enabled = true; env.adjustment_contrast = 1.05; env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	sun = DirectionalLight3D.new(); sun.light_color = Color(1.0, .83, .62); sun.light_energy = 3.1; sun.shadow_enabled = true; sun.light_angular_distance = .5; sun.directional_shadow_max_distance = 420.0; sun.directional_shadow_split_1 = .09; sun.directional_shadow_split_2 = .22; sun.directional_shadow_split_3 = .5; sun.directional_shadow_blend_splits = true; sun.shadow_normal_bias = 1.2; sun.shadow_bias = .04
	add_child(sun); sun.look_at_from_position(SUN, Vector3.ZERO)

func _tile(x0: int, x1: int, z0: int, z1: int, cell: float) -> ArrayMesh:
	var v := PackedVector3Array(); var ix := PackedInt32Array(); var w := x1 - x0 + 1
	for z in range(z0, z1 + 1): for x in range(x0, x1 + 1): v.append(Vector3(x, 0, z))
	for z in z1 - z0: for x in x1 - x0:
		var a := z * w + x
		if (x + z) % 2: ix.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
		else: ix.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); m.custom_aabb = AABB(Vector3(x0 - 2, -130, z0 - 2), Vector3(x1 - x0 + 4, 2700, z1 - z0 + 4)); return m

func _land() -> void:
	_mat(land_mat, "res://shaders/terrain.gdshader")
	var mob := OS.has_feature("mobile"); var half := 44 if mob else 68; var hole := 20 if mob else 32; land_mat.set_shader_parameter("half_cells", float(half))
	var cuts := [-half, -hole, 0, hole, half]; var cell := 10.0
	for l in 6 if not mob else 7:
		var g := Node3D.new(); g.scale = Vector3(cell, 1, cell); add_child(g); levels.append(g)
		for a in 4: for b in 4:
			if l > 0 and a in [1, 2] and b in [1, 2]: continue
			var mi := MeshInstance3D.new(); mi.mesh = _tile(cuts[a], cuts[a + 1], cuts[b], cuts[b + 1], cell); mi.material_override = land_mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.add_child(mi)
		cell *= 2.0

func _sea() -> void: # rings that grow outward, up to the horizon
	_mat(sea_mat, "res://shaders/water.gdshader"); var v := PackedVector3Array(); var nn := PackedVector3Array(); var ix := PackedInt32Array(); v.append(Vector3.ZERO); nn.append(Vector3.UP); var seg := 64; var r := 120.0; var rings := 0
	while r < 56000.0:
		for i in seg: v.append(Vector3(cos(TAU * i / seg) * r, 0, sin(TAU * i / seg) * r)); nn.append(Vector3.UP)
		for i in seg:
			var j := (i + 1) % seg; var o := 1 + rings * seg
			if rings == 0: ix.append_array([0, 1 + i, 1 + j])
			else: ix.append_array([o - seg + i, o + i, o - seg + j, o - seg + j, o + i, o + j])
		r *= 1.45; rings += 1
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nn; arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); sea = MeshInstance3D.new(); sea.mesh = m; sea.material_override = sea_mat; sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(sea)

func _tree_mesh(sides: int) -> ArrayMesh: # a spruce of stacked skirts, 13 m tall
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in [[1.2, 6.2, 2.7], [4.2, 9.6, 2.05], [7.6, 13.2, 1.3]]:
		for i in sides:
			var a: float = TAU * i / sides + k[0]; var b: float = a + TAU / sides; var wob := .82 + .3 * absf(sin(i * 2.4 + k[0]))
			var p := Vector3(cos(a) * k[2] * wob, k[0], sin(a) * k[2] * wob); var q := Vector3(cos(b) * k[2] * wob, k[0] + .35, sin(b) * k[2] * wob); var top := Vector3(0, k[1], 0)
			for w in [[p, 0.0], [top, 1.0], [q, 0.0]]:
				var pt: Vector3 = w[0]; st.set_normal((Vector3(pt.x, .9 + w[1], pt.z) if w[1] == 0.0 else Vector3(cos(a), 1.6, sin(a))).normalized()); st.set_uv(Vector2(0, clampf(k[0] / 13.0 + w[1] * .55, 0, 1))); st.add_vertex(pt)
	return st.commit()

func _forest() -> void:
	var mob := OS.has_feature("mobile")
	for q in ([[90, 17.0, 1.05, 0.0, 5], [100, 42.0, 1.9, 700.0, 4]] if mob else [[170, 13.0, 1.0, 0.0, 7], [190, 33.0, 1.7, 1000.0, 5]]):
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = _tree_mesh(q[4]); mm.instance_count = q[0] * q[0]
		var one := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]); var buf := one.duplicate()
		while buf.size() < 12 * mm.instance_count: buf.append_array(buf)
		buf.resize(12 * mm.instance_count); mm.buffer = buf; mm.custom_aabb = AABB(Vector3(-3e4, -600, -3e4), Vector3(6e4, 4000, 6e4))
		var m := _mat(ShaderMaterial.new(), "res://shaders/trees.gdshader"); m.set_shader_parameter("side", q[0]); m.set_shader_parameter("gap", q[1]); m.set_shader_parameter("size", q[2]); m.set_shader_parameter("inner", q[3])
		var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = m; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q[3] == 0.0 and not mob else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(n); woods.append(m); wood_nodes.append(n)

func _clouds() -> void:
	var raw := _gunzip("res://terrain/cloud.bin"); var ims: Array[Image] = []
	for i in 64: ims.append(Image.create_from_data(64, 64, false, Image.FORMAT_RG8, raw.slice(i * 8192, (i + 1) * 8192)))
	var tex := ImageTexture3D.new(); tex.create(Image.FORMAT_RG8, 64, 64, 64, false, ims)
	_mat(cloud_mat, "res://shaders/clouds.gdshader"); cloud_mat.set_shader_parameter("noise_map", tex); cloud_mat.render_priority = -100
	clouds = MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(1, 1); clouds.mesh = qm; clouds.material_override = cloud_mat; clouds.extra_cull_margin = 16000.0; clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(clouds)

func quality(q: int) -> void:
	if not env: return
	var vp := get_viewport(); var mob := OS.has_feature("mobile")
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q] if mob or q < 2 else Viewport.MSAA_2X; vp.use_taa = q > 0 and not mob; vp.scaling_3d_scale = [.7, .85, 1.0][q]
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if not mob else Viewport.SCALING_3D_MODE_BILINEAR
	env.ssao_enabled = q > 0 and not mob; env.glow_enabled = q > 0 or not mob; cloud_mat.set_shader_parameter("steps", [14, 28, 46][q] if not mob else [10, 14, 22][q]); cloud_mat.set_shader_parameter("light_steps", [2, 3, 5][q] if not mob else 2)
	sun.directional_shadow_max_distance = [180.0, 300.0, 420.0][q]; wood_nodes[1].visible = q > 0

func follow(cam: Camera3D, dt: float) -> void:
	if not env: return
	t += dt; var p := cam.global_position
	for g in levels: var s: float = g.scale.x * 2.0; g.position = Vector3(floorf(p.x / s) * s, 0, floorf(p.z / s) * s)
	sea.position = Vector3(snappedf(p.x, 20.0), 0, snappedf(p.z, 20.0)); clouds.global_transform = cam.global_transform.translated_local(Vector3(0, 0, -2))
	for m in woods: m.set_shader_parameter("centre", Vector2(p.x, p.z))
	for m in [land_mat, sea_mat, cloud_mat, woods[0], woods[1]]: m.set_shader_parameter("cloud_time", t)
	sea_mat.set_shader_parameter("time_s", t)
