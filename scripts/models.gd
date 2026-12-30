class_name Models
## Downloaded models that are not part of the repository: the player puts the .glb files anywhere under res://assets.
## Names are the ones Sketchfab gives; only the part below has to match.

const FILES := {
	"glock": "pistol_43_tactical__fps_animations.glb",
	"pistol": "pistol_9mm.glb",
	"silencers": "silencecrs_and_muzzle_accessories_and_more_v2.0.glb",
	"red_dot": "sig_sauer_romeo7_red_dot_11_parts__4k_texture.glb",
	"m4": "free_-_m4_modular_kit_gun.glb",
	"hero": "hero.glb",
}
const MATCH := {"glock": "pistol_43", "pistol": "pistol_9mm", "silencers": "silencecrs", "red_dot": "romeo7", "m4": "m4_modular_kit", "hero": "hero"}

static var _paths := {}
static var _scanned := false

static func has(key: String) -> bool:
	if not _scanned: _scanned = true; _scan("res://assets/")
	return _paths.has(key)

## File names that were not found.
static func missing() -> Array:
	return FILES.keys().filter(func(k: String) -> bool: return not has(k)).map(func(k: String) -> String: return FILES[k])

## A new copy of the model, or null.
static func create(key: String) -> Node3D:
	if not has(key): return null
	var scene := load(_paths[key]) as PackedScene
	return scene.instantiate() as Node3D if scene else null

## The mesh `name` of the player's character bound to another skeleton with bones of the same names, or null.
static func hero_arms(mesh_name: String, sk: Skeleton3D) -> MeshInstance3D:
	var top := create("hero")
	if top == null: return null
	var src := top.find_child(mesh_name, true, false) as MeshInstance3D; var m: MeshInstance3D = null
	if src: m = MeshInstance3D.new(); m.name = mesh_name; m.mesh = src.mesh; m.skin = src.skin; m.extra_cull_margin = 5.0; sk.add_child(m); m.skeleton = NodePath("..")
	top.free(); return m

static func _scan(dir: String) -> void:
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with("/"): _scan(dir + f); continue
		if not f.to_lower().ends_with(".glb"): continue
		for k: String in MATCH:
			if MATCH[k] in f.to_lower() and not _paths.has(k): _paths[k] = dir + f

## Transform of `n` in the space above `top`, without needing the scene tree.
static func placed(n: Node, top: Node) -> Transform3D:
	var x := Transform3D.IDENTITY
	while n:
		if n is Node3D: x = (n as Node3D).transform * x
		if n == top: break
		n = n.get_parent()
	return x

## Copies the meshes under `from` into a new node; `to` maps the space of `top` to that node.
static func part(from: Node, top: Node, to: Transform3D) -> Node3D:
	var out := Node3D.new()
	var list := from.find_children("*", "MeshInstance3D", true, false)
	if from is MeshInstance3D: list.append(from)
	for m: MeshInstance3D in list:
		var c := MeshInstance3D.new(); c.mesh = m.mesh; c.transform = to * placed(m, top); out.add_child(c)
		for i in m.get_surface_override_material_count(): c.set_surface_override_material(i, m.get_surface_override_material(i))
	return out

## Removes the triangles whose corners all pass `inside` (in the space of the part).
static func cut(p: Node3D, inside: Callable) -> void:
	for m: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
		var mesh := ArrayMesh.new()
		for s in m.mesh.get_surface_count():
			var a := m.mesh.surface_get_arrays(s); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var gone := PackedByteArray(); gone.resize(v.size())
			for i in v.size(): gone[i] = int(inside.call(m.transform * v[i]))
			var keep := PackedInt32Array()
			for i in range(0, ix.size(), 3):
				if not (gone[ix[i]] and gone[ix[i + 1]] and gone[ix[i + 2]]): keep.append_array(ix.slice(i, i + 3))
			a[Mesh.ARRAY_INDEX] = keep
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); mesh.surface_set_material(s, m.mesh.surface_get_material(s))
		m.mesh = mesh

## Suppressor `n` (1..4) of the pack: rear face at the origin, body along -Z, given radius. {} without the pack.
static func suppressor(n: int, radius: float) -> Dictionary:
	var top := create("silencers")
	if top == null: return {}
	var src := top.find_child("Silencer %d" % n, true, false)
	if src == null: top.free(); return {}
	var raw := part(src, top, Transform3D.IDENTITY); var m: MeshInstance3D = raw.get_child(0); var box := m.transform * m.get_aabb()
	var k := radius * 2.0 / box.size.x; var c := box.get_center(); raw.free()
	var node := part(src, top, Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3(-c.x, -(box.position.y + box.size.x / 2.0), -box.end.z) * k)); top.free()
	return {"node": node, "length": box.size.z * k}

## Romeo7: optical axis through the origin, rear end at z = 0, front towards -Z. Null without the file.
static func red_dot(k: float) -> Node3D:
	var top := create("red_dot")
	if top == null: return null
	var node := part(top, top, Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3(0, -0.6976, -4.574) * k)); top.free()
	var solid: BaseMaterial3D
	for m: MeshInstance3D in node.get_children():
		if solid == null and m.mesh.surface_get_material(0) is BaseMaterial3D:
			solid = m.mesh.surface_get_material(0).duplicate(); solid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; solid.alpha_scissor_threshold = 0.5
		m.material_override = solid
	# the dot: a collimated reticle, it stays on the target wherever the eye is
	var q := QuadMesh.new(); q.size = Vector2.ONE * 0.30 * k; var sh := ShaderMaterial.new(); sh.shader = preload("res://scripts/red_dot.gdshader"); q.material = sh
	var lens := MeshInstance3D.new(); lens.mesh = q; lens.position.z = -0.62 * k; lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.add_child(lens)
	return node
