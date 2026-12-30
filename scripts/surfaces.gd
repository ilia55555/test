class_name Surfaces
## Materials of the ground and the walls. Photo textures are looked up by file name anywhere under res://assets (Poly Haven names),
## so they can stay out of the repository. EXR files are skipped (Godot cannot read the compression Poly Haven uses): the relief comes from _disp. What is missing is made from the detail texture.

## name -> [file name starts (first match wins), colour without photos, roughness, tiles per metre, how rough the relief looks]
const SETS := {
	"concrete": [["painted_concrete", "concrete"], Color(0.42, 0.415, 0.40), 0.9, 0.40, 0.5],
	"stucco": [["white_stucco", "stucco", "plaster"], Color(0.60, 0.58, 0.54), 0.95, 0.45, 0.6],
	"asphalt": [["asphalt"], Color(0.13, 0.13, 0.135), 0.95, 0.35, 0.8],
	"gravel": [["gravel_", "gravel"], Color(0.30, 0.285, 0.26), 1.0, 0.40, 1.0],
	"sand": [["sandy_gravel"], Color(0.36, 0.31, 0.24), 1.0, 0.35, 0.9],
	"grass": [["grass_ground"], Color(0.16, 0.18, 0.09), 1.0, 0.35, 1.0],
	"rock": [["marble_cliff", "rocky_trail", "marble_rock"], Color(0.33, 0.32, 0.30), 1.0, 0.25, 1.0],
}
const MAPS := {"diff": ["_diff", "_col", "_albedo", "basecolor"], "nor": ["_nor_gl", "_normalgl", "_nor", "_normal"], "rough": ["_rough"], "disp": ["_disp", "_height"]}

static var _files := {}
static var _mats := {}
static var _tex := {}

## Which photo files were found: "set/map" -> path.
static func files() -> Dictionary:
	if _files.is_empty():
		var all: Array = []; _scan("res://assets/", all); _files["-"] = ""
		for s: String in SETS:
			for start: String in SETS[s][0]:
				for map: String in MAPS:
					for end: String in MAPS[map]:
						for p: String in all:
							var f := p.get_file().to_lower()
							if not _files.has(s + "/" + map) and f.begins_with(start) and end in f: _files[s + "/" + map] = p
				if _files.has(s + "/diff"): break
	return _files

static func _scan(dir: String, out: Array) -> void:
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with("/"): _scan(dir + f, out)
		elif f.get_extension().to_lower() in ["jpg", "jpeg", "png", "webp"]: out.append(dir + f)

static func found(s: String) -> bool: return files().has(s + "/diff")

static func mat(s: String, tint := Color.WHITE) -> Material:
	var key := s + tint.to_html()
	if _mats.has(key): return _mats[key]
	var d: Array = SETS[s]; var m := StandardMaterial3D.new(); _mats[key] = m
	m.roughness = d[2]; m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * d[3]; m.uv1_triplanar_sharpness = 8.0; m.normal_enabled = true
	if found(s):
		m.albedo_color = tint; m.albedo_texture = _map(s, "diff"); var r := _map(s, "rough"); var n := _map(s, "nor")
		if r: m.roughness = 1.0; m.roughness_texture = r; m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		if n == null: n = _relief(s)
		m.normal_enabled = n != null; m.normal_texture = n
	else:
		m.albedo_color = d[1] * tint * 1.5; m.albedo_texture = _detail(false); m.normal_texture = _detail(true); m.normal_scale = d[4]
	return m

## The photo with mipmaps: files that were only copied into assets are imported without them.
static func _map(s: String, map: String) -> Texture2D:
	var p: String = files().get(s + "/" + map, "")
	if p == "": return null
	if not _tex.has(p):
		var t := load(p) as Texture2D; var i := t.get_image() if t else null
		if i and not i.has_mipmaps() and not i.is_empty(): i.decompress(); i.convert(Image.FORMAT_RGB8); i.generate_mipmaps(map == "nor"); t = ImageTexture.create_from_image(i)
		_tex[p] = t
	return _tex[p]

## Normal map from a height photo.
static func _relief(s: String) -> Texture2D:
	var p: String = files().get(s + "/disp", ""); var t := load(p) as Texture2D if p else null
	var i := t.get_image() if t else null
	if i == null or i.is_empty(): return _detail(true)
	i.decompress(); i.convert(Image.FORMAT_RF); i.resize(1024, 1024, Image.INTERPOLATE_TRILINEAR); i.bump_map_to_normal_map(14.0); i.generate_mipmaps(true); return ImageTexture.create_from_image(i)

static func _detail(normal: bool) -> Texture2D:
	var key := "detail" + str(normal)
	if not _tex.has(key):
		var t: Texture2D = load("res://assets/range/detail.png"); var i := t.get_image() if t else null
		if i == null or i.is_empty(): return null
		i.decompress(); i.convert(Image.FORMAT_RGBA8); i.resize(512, 512); var o := Image.create(512, 512, false, Image.FORMAT_L8 if not normal else Image.FORMAT_L8)
		for y in 512:
			for x in 512:
				var c := i.get_pixel(x, y); var v := (0.55 + 0.35 * c.g + 0.25 * (c.b - 0.5)) if not normal else 0.5 * c.b + 0.35 * c.r + 0.15 * c.g; o.set_pixel(x, y, Color(v, v, v))
		if normal: o.convert(Image.FORMAT_RGBA8); o.bump_map_to_normal_map(5.0)
		o.generate_mipmaps(normal); _tex[key] = ImageTexture.create_from_image(o)
	return _tex[key]

static func plain(n: String, c: Color, rough := 0.8, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := n + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal; _mats[key] = m
		if glow > 0.0: m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = glow
	return _mats[key]

## Painted steel with ribs, for containers and gates.
static func ribs(c: Color) -> Material:
	var key := "ribs" + c.to_html()
	if not _mats.has(key):
		var i := Image.create(64, 4, false, Image.FORMAT_RGBA8)
		for x in 64: for y in 4: var v := smoothstep(0.0, 0.18, absf(x / 64.0 - 0.5) - 0.12); i.set_pixel(x, y, Color(v, v, v))
		i.bump_map_to_normal_map(7.0); i.generate_mipmaps(true)
		var m := StandardMaterial3D.new(); m.albedo_color = c * 1.5; m.albedo_texture = _detail(false); m.roughness = 0.62; m.metallic = 0.15; m.normal_enabled = true; m.normal_texture = ImageTexture.create_from_image(i)
		m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3(3.6, 0.5, 3.6); _mats[key] = m
	return _mats[key]
