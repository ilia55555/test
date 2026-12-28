class_name Aircraft
extends Node3D
## One jet: flight model, pilot, stores and everything visible on it.

const SURFACES := ["elevator", "stab", "tailplane"]
var kind: String
var perf: Dictionary
var info: Dictionary
var pilot: Dictionary = Data.PILOTS[0]
var is_player := false
var is_flare := false
var label := "MiG-29"

var pos: Vector3: get = _gp, set = _sp
func _gp() -> Vector3: return position
func _sp(v: Vector3) -> void: position = v
var q := Quaternion.IDENTITY
var vel := Vector3.ZERO
var fwd := Vector3.FORWARD
var up := Vector3.UP
var right := Vector3.RIGHT
var rp := 0.0; var rr := 0.0; var ry := 0.0 ## pitch, roll and yaw rate
var speed := 240.0
var throttle := .6
var ab := false
var brake := false
var in_pitch := 0.0; var in_roll := 0.0; var in_yaw := 0.0
var hp := 100.0
var alive := true
var stalled := false
var gun_t := 0.0
var side := 1
var load := 1.0
var gz := 0.0; var gn := 0.0; var loc := 0.0; var daze := 0.0; var tire := 0.0 ## grey-out, red-out, seconds left unconscious, dazed, tired
var wt := 0.0; var drag := 0.0; var sig := 1.0; var ext := false
var stores: Array[Dictionary] = [] ## {id, w, n, max, out, m}
var dmg: Array[Dictionary] = []
var fall := 0.0; var spin := 0.0
var ai := {}
var skill := .5

var model: Node3D
var hung: Node3D
var flames: Array[ShaderMaterial] = []
var flame_nodes: Array[Node3D] = []
var surfaces: Array = []
var trails: Array[Trail] = []
var cone: MeshInstance3D
var glow: OmniLight3D
var ab_k := 0.0; var cone_k := 0.0; var sm_t := 0.0; var clock := 0.0

func _init(k: String, player := false) -> void:
	kind = k; perf = Data.PERF[k]; info = Data.JETS[k]; is_player = player; sig = perf.sig
	if k == "mig": wt = .05; drag = .03
	if Fx.on: _build()

func axes() -> void:
	fwd = q * Vector3.FORWARD; up = q * Vector3.UP; right = q * Vector3.RIGHT; vel = fwd * speed; quaternion = q

func step(dt: float) -> void:
	var v := speed; var hand: float = pilot.hand
	# below corner speed the wing limits the turn, above it the g limit does
	var gl := lerpf(perf.g, perf.g_fast, smoothstep(300.0, 345.0, v)); var kg := 1.0 - wt * .7; var peak: float = (perf.g - 1.0) * Data.GK / perf.corner
	var rate := minf(peak * v / perf.corner * kg + perf.tvc * (1.0 - smoothstep(130.0, perf.corner + 20.0, v)) * clampf(throttle + .4, 0, 1), (gl - 1.0) * Data.GK / v)
	rate *= 1.0 - .5 * clampf(daze / 3.0, 0, 1) # still dazed after waking up
	var auth := clampf(v / 190.0, .45, 1.0)
	rp += (in_pitch * rate * (.4 if in_pitch < 0 else 1.0) - rp) * Data.damp(5.0 * hand, dt)
	rr += (in_roll * perf.roll * lerpf(1.0, hand, .5) * (1.0 - wt * .9) * (.55 + .45 * auth) - rr) * Data.damp(6.0 * hand, dt)
	ry += (in_yaw * perf.yaw - ry) * Data.damp(4.0, dt)
	q = q * Quaternion(Vector3.RIGHT, rp * dt) * Quaternion(Vector3.BACK, -rr * dt) * Quaternion(Vector3.UP, -ry * dt)
	if is_player: # banking turns the nose, like coordinated flight
		var f := q * Vector3.FORWARD; q = Quaternion(Vector3.UP, (q * Vector3.RIGHT).y * .26 * (1.0 - f.y * f.y) * dt) * q
	stalled = v < perf.stall * (1.0 + wt * .5)
	if stalled and fwd.y > -.8: # the nose falls until the speed is back
		var a := fwd.cross(Vector3.UP)
		if a.length_squared() > 1e-4: q = Quaternion(a.normalized(), -.75 * dt) * q
	q = q.normalized(); axes()
	var target: float = perf.v_ab if ab else lerpf(perf.v_min, perf.v_max, throttle)
	target *= 1.0 - drag
	if brake: target = perf.v_min * .9
	speed += (target - v) * (.55 if brake else (perf.acc_ab if ab else perf.acc) * (1.0 - wt)) * dt - fwd.y * 16.0 * dt - perf.bleed * pow(absf(rp) * v / Data.GK, 2) * 250.0 / maxf(v, 150.0) * (1.0 + wt) * dt
	speed = clampf(speed, 75.0, 520.0); vel = fwd * speed; position += vel * dt
	load = 1.0 + rp * speed / Data.GK; _strain(dt)

func _strain(dt: float) -> void: # blood leaves the head under load; past the limit the pilot is unconscious and the jet flies on alone
	if not alive: return
	var tol: float = pilot.tol - tire * 1.6; daze = maxf(0, daze - dt)
	if loc > 0:
		loc -= dt
		if loc <= 0: loc = 0; gz = .7; daze = 3.0
		return
	tire = clampf(tire + (.045 if load > pilot.tol - 1.5 else -.03) * dt, 0, 1) # repeated hard turns wear the pilot down
	gz = maxf(0, gz + ((load - tol + .8) * .11 if load > tol else -.3 * (1.0 - tire * .6)) * dt)
	gn = clampf(gn + ((-.6 - load) * .5 if load < -1.2 else -.6) * dt, 0, 1)
	if gz >= 1.0: gz = 1.0; loc = pilot.loc

func to_body(d: Vector3) -> Vector3: return q.inverse() * d

# ---- stores ----
func arm(l: Dictionary) -> void:
	stores.clear(); ext = false; var st := 0
	if hung: hung.queue_free(); hung = null
	if Fx.on: hung = Node3D.new(); add_child(hung)
	var order: Array = l.s.duplicate(); order.sort_custom(func(a, b): return Data.WEAPONS[a[0]].kg > Data.WEAPONS[b[0]].kg) # heavy ones inboard
	for s in l.s:
		if not stores.any(func(e): return e.id == s[0]): stores.append({id = s[0], w = Data.WEAPONS[s[0]], n = 0, max = 0, out = 0, m = []})
	for s in order:
		var e: Dictionary = stores.filter(func(x): return x.id == s[0])[0]; e.n += s[1]; e.max += s[1]
		if not s[2]: continue
		ext = true; e.out += s[1]
		for i in int(s[1]):
			if hung:
				var x: float = info.pylons[mini(info.pylons.size() - 1, st >> 1)] * (-1 if st % 2 else 1); var g := Fx.missile_node(s[0]); g.position = Vector3(x, info.pylon_y, 1.9); hung.add_child(g); e.m.append(g)
				var p := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(.09, .4, 1.4); p.mesh = b; p.material_override = Fx.dark; p.position = Vector3(x, info.pylon_y + .28, 2.1); hung.add_child(p)
			st += 1
	weigh()

func weigh() -> void: # mass, drag and radar signature follow what is still on board
	var kg := 0.0; drag = 0.0
	for e in stores: kg += e.n * e.w.kg; drag += mini(e.n, e.out) * .008
	wt = minf(.35, kg / 9000.0); sig = 1.0 if kind == "f22" and ext else perf.sig

func refill() -> void:
	for e in stores:
		e.n = e.max
		for m in e.m: m.visible = true
	weigh()

# ---- looks ----
func _build() -> void:
	model = Node3D.new(); add_child(model); var scene: Node3D = (ResourceLoader.load(info.model) as PackedScene).instantiate(); model.add_child(scene)
	scene.rotation_degrees.y = info.turn; var box := _bounds(scene)
	if box.size.x > box.size.z * 1.15: scene.rotation_degrees.y += 90.0; box = _bounds(scene) # both jets are longer than they are wide
	var s: float = info.length / box.size.z; scene.scale *= s; box = _bounds(scene); var c := box.get_center()
	scene.position -= Vector3(c.x, 0, c.z - info.get("mid", 0.0))
	if absf(c.y) > 1.5: scene.position.y -= c.y - .3 # origin on the ground, lift the body to the centre
	for n in scene.find_children("*", "Node3D", true, false):
		var nm := n.name.to_lower()
		if nm.contains("gear") or nm.contains("wheel") or nm.contains("ladder"): n.visible = false # in flight the wheels are up
		for w in SURFACES:
			if nm.contains(w): surfaces.append([n, n.transform, -1.0 if nm.ends_with("l") or nm.contains("left") else 1.0]); break
		if n is MeshInstance3D:
			for i in n.mesh.get_surface_count():
				var m: Material = n.mesh.surface_get_material(i)
				if m is BaseMaterial3D and m.albedo_texture == null and m.resource_name == "skin": n.set_surface_override_material(i, Fx.skin(kind))
				elif m is BaseMaterial3D and m.resource_name == "glass": n.set_surface_override_material(i, Fx.glass)
	for z in info.nozzles:
		var f := MeshInstance3D.new(); f.mesh = Fx.flame_mesh; var m := ShaderMaterial.new(); m.shader = Fx.flame_shader; f.material_override = m; f.position = z; f.scale = Vector3(1.25, .62, 1) if info.flat else Vector3(.82, .82, 1); f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(f); flames.append(m); flame_nodes.append(f)
	for _t in info.tips: var r := Trail.new(); add_child(r); trails.append(r)
	cone = MeshInstance3D.new(); cone.mesh = Fx.cone_mesh; cone.material_override = ShaderMaterial.new(); cone.material_override.shader = Fx.cone_shader; cone.position.z = 1.5; cone.visible = false; cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(cone)
	if is_player: glow = OmniLight3D.new(); glow.position = Vector3(0, .3, 10.5); glow.light_color = Color(1, .55, .25); glow.omni_range = 11; glow.light_energy = 0; add_child(glow)

func _bounds(root: Node3D) -> AABB:
	var out := AABB(); var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = n.transform; var p: Node = n.get_parent()
		while p != root and p is Node3D: t = p.transform * t; p = p.get_parent()
		var b: AABB = root.transform * t * n.get_aabb(); out = b if first else out.merge(b); first = false
	return out

func show_body(on: bool) -> void:
	if model: model.visible = on; hung.visible = on

func visuals(dt: float) -> void:
	if not model: return
	clock += dt; var fx := Fx.I
	cone_k += ((smoothstep(305, 345, speed) * (1 - smoothstep(380, 430, speed)) if alive else 0.0) - cone_k) * Data.damp(5, dt); cone.visible = cone_k > .01 and model.visible; cone.material_override.set_shader_parameter("k", cone_k); cone.scale = Vector3.ONE * randf_range(.86, .9)
	for s in surfaces: s[0].transform = s[1] * Transform3D(Basis(Vector3.RIGHT, -rp * .22 + rr * .05 * s[2]), Vector3.ZERO)
	ab_k += ((1.0 if ab and alive else 0.0) - ab_k) * Data.damp(6.0 if ab else 3.0, dt)
	for i in flames.size():
		flames[i].set_shader_parameter("ab", ab_k); flames[i].set_shader_parameter("pow_", throttle if alive else 0.0); flames[i].set_shader_parameter("t", clock)
		flame_nodes[i].scale.z = (.4 + .6 * ab_k) * randf_range(.96, 1.04); flame_nodes[i].visible = alive and model.visible
	if glow: glow.light_energy = ab_k * randf_range(5, 7)
	var a := smoothstep(.5, 1.0, absf(rp)) if alive else 0.0
	for i in trails.size(): trails[i].add(position + q * (info.tips[i] as Vector3), a)
	if a > .25: # condensation at the tips and over the wing root
		for tp: Vector3 in info.tips:
			if randf() < a * 60 * dt: fx.puff(position + q * tp, Fx.rdir(1.0), randf_range(.4, .8), Color(.95, .96, 1), .22 * a, .5, 2.5, 2)
			if a > .5 and randf() < a * 90 * dt: fx.puff(position + q * Vector3(tp.x * randf_range(.25, .6), .8, tp.z - 2.5), vel * .55 + Fx.rdir(2), .22, Color(.95, .96, 1), .3 * a, 1.6, 4.2, 1)
	if alive:
		for d in dmg: # light grey smoke when scratched, thick black smoke and fire when badly hit
			var heavy: bool = d.v >= 22; var stp := .022 if heavy else .06; d.t += dt
			while d.t > stp:
				d.t -= stp; var p: Vector3 = position + q * (d.p as Vector3) - vel * d.t; var c := randf_range(.04, .1) if heavy else randf_range(.45, .6)
				fx.puff(p, Fx.rdir(3) + Vector3.UP * 3, 3.4 if heavy else 1.6, Color(c, c, c), .7 if heavy else .35, 2.0 if heavy else 1.2, 15.0 if heavy else 7.0, 1)
				if heavy and randf() < .6: fx.puff(p, vel * .3 + Fx.rdir(3), .3, Color(.1, .08, .07), .5, 1.6, 4, 1, 1.0)
	else:
		sm_t += dt
		while sm_t > .02:
			sm_t -= .02; var p := position - vel * sm_t; fx.puff(p, Fx.rdir(4) + Vector3.UP * 2, 2.8, Color(.05, .05, .05), .75, 3, 15, 1); fx.puff(p, vel * .25 + Fx.rdir(6), .5, Color(.08, .06, .05), .7, 3.5, 8, 1, 1.2)
