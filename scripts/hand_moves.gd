class_name HandMoves
## Motion of the ready-made hands (pistol 43), read once and retargeted to the procedural hands and other guns.
## Everything is in our conventions: metres, camera space, guns with the muzzle along -Z, hand frames as in HandSolver.

const RATE := 30.0
const CLIPS := {"shot": "Hands|Shot", "reload": "Hands|Reloat_f", "walk": "Hands|Walk", "run": "Hands|Run", "inspect": "Hands|Inspect"}
const KNUCKLE := Vector3(0, 0.0016, -0.0852)       ## middle knuckle of our hand: the two hands differ in size and meet here
const CYCLES := {"walk": [1.24, 0.99], "run": [1.17, 0.585]}   ## one full cycle (two steps) in the clip: start, length
const MAG_TILT := -15.0                          ## degrees, magazine of pistol 43
const SWAP := 0.35
const FLIP := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))

static var _clips := {}
static var _tried := false
static var mag_seat := Transform3D.IDENTITY      ## seated magazine in gun space: origin in its middle, +Y up along it
static var rear_sight := Vector3.ZERO
static var _run_mean := Basis.IDENTITY

## `host` = a node in the tree; the first call with one reads the clips.
static func ready(solver: HandSolver = null, host: Node = null) -> bool:
	if not _tried and host: _tried = true; _read(solver, host)
	return not _clips.is_empty()

static func length(clip: String) -> float: return _clips[clip].length

## {"gun": how the gun moved from its rest (basis, origin offset), "left": left hand in gun space, "pose": left fingers,
##  "old", "new": how the seated and the fresh magazine moved from the seat, in gun space}
static func sample(clip: String, t: float) -> Dictionary:
	var c: Dictionary = _clips[clip]; var f := clampf(t, 0.0, c.length) * RATE; var i := mini(int(f), c.frames.size() - 1); var j := mini(i + 1, c.frames.size() - 1)
	var a: Dictionary = c.frames[i]; var b: Dictionary = c.frames[j]; var w := f - i; var o := {}
	for k: String in ["gun", "left", "old", "new"]:
		# a jump of a magazine between two frames is a swap, not a movement
		o[k] = a[k] if (a[k] as Transform3D).origin.distance_to(b[k].origin) > SWAP else (a[k] as Transform3D).interpolate_with(b[k], w)
	o.pose = HandSolver.blend(a.pose, b.pose, w)
	return o

## Walking or running for `phase` in radians (TAU = two steps), without a seam.
static func cycle(clip: String, phase: float) -> Transform3D:
	var c: Array = CYCLES[clip]; var u := fposmod(phase, TAU) / TAU; var x: Transform3D = sample(clip, c[0] + u * c[1]).gun
	return x.interpolate_with(sample(clip, c[0] + (u - 1.0) * c[1]).gun, smoothstep(0.75, 1.0, u))

## Only the swinging of the run, without the raised gun.
static func run_swing(phase: float) -> Transform3D:
	var x := cycle("run", phase); return Transform3D(x.basis * _run_mean.inverse(), x.origin * Vector3(1, 1, 0))

## Turns `pose` around its own origin and shifts it, `w` = how much of the movement.
static func moved(pose: Transform3D, by: Transform3D, w: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY.slerp(by.basis.orthonormalized(), w) * pose.basis, pose.origin + by.origin * w)

static func _read(solver: HandSolver, host: Node) -> void:
	if not Models.has("glock"): return
	var g := AnimatedPistol.new(); g.hide(); host.add_child(g)
	var body := g._bone("Wpn_body_"); var m1 := g._bone("Magazine_"); var m2 := g._bone("Magazine2")
	g._pose("own/idle")
	var rest := _gun(g, body); var inv := rest.affine_inverse()
	var seat := inv * g._at(m1); var middle := seat * Vector3(0, 9.336, 3.369); var up := (seat.basis.y * signf(seat.basis.y.y)).normalized()
	mag_seat = Transform3D(Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)), middle); rear_sight = inv * (g._at(g._slide) * g._port)
	var fingers := []
	for f: String in ["thumb", "index", "middle", "ring", "pinky"]: fingers.append([g._bone("l_%s_low" % f), g._bone("l_%s_mid" % f), g._bone("l_%s_tip_0" % f), g._bone("l_%s_tip_end" % f)])
	for k: String in CLIPS:
		var long := g._ap.get_animation(CLIPS[k]).length; var frames := []; g._pose(CLIPS[k]); var pose := HandSolver.relaxed()
		for n in int(ceilf(long * RATE)) + 1:
			g._ap.seek(minf(n / RATE, long - 0.0001), true)
			var x := _gun(g, body); var ix := x.affine_inverse(); var pts := []
			for f: Array in fingers: pts.append(f.map(func(b: int) -> Vector3: return ix * g._at(b).origin))
			var hand := _hand(ix * g._at(g._bone("l_wrist")).origin, pts)
			if k in ["reload", "inspect"]: pose = _fingers(solver, hand, pts, pose)
			frames.append({"gun": Transform3D(x.basis * rest.basis.inverse(), x.origin - rest.origin), "left": hand, "pose": pose,
				"old": _rigid(ix * g._at(m1) * seat.affine_inverse()), "new": _rigid(ix * g._at(m2) * seat.affine_inverse())})
		# the hand snaps round within a frame or two in places: soften it together with the magazine it holds
		for pass_ in 2:
			for part: String in ["left", "new"]:
				var was := frames.map(func(f: Dictionary) -> Transform3D: return f[part])
				for i in range(1, frames.size() - 1):
					if was[i - 1].origin.distance_to(was[i].origin) < SWAP and was[i + 1].origin.distance_to(was[i].origin) < SWAP:
						frames[i][part] = was[i].interpolate_with(was[i - 1].interpolate_with(was[i + 1], 0.5), 0.5)
		_clips[k] = {"length": long, "frames": frames}
	var sum := Vector3.ZERO
	for i in 12: sum += cycle("run", TAU * i / 12.0).basis.get_euler() / 12.0
	_run_mean = Basis.from_euler(sum)
	host.remove_child(g); g.free()

static func _rigid(x: Transform3D) -> Transform3D: return Transform3D(x.basis.orthonormalized(), x.origin)

static func _gun(g: AnimatedPistol, body: int) -> Transform3D:
	var x := g._at(body); return Transform3D(x.basis.orthonormalized() * FLIP, x.origin)

## Left hand frame from the joints: -Z to the middle knuckle, +Y towards the index finger.
static func _hand(wrist: Vector3, p: Array) -> Transform3D:
	var z: Vector3 = (wrist - p[2][0]).normalized(); var y: Vector3 = p[1][0] - p[4][0]; y = (y - y.dot(z) * z).normalized()
	var b := Basis(y.cross(z), y, z); return Transform3D(b, (p[2][0] as Vector3) - b * KNUCKLE * HandSolver.SIZE)

static func _fingers(solver: HandSolver, hand: Transform3D, p: Array, last: Dictionary) -> Dictionary:
	var o := last.duplicate(true); var inv := hand.basis.inverse()
	for f in range(1, 5):
		var before := 0.0
		for j in 3:
			var d: Vector3 = inv * (p[f][j + 1] - p[f][j]); var a := rad_to_deg(atan2(d.x, -d.z))       # the left palm faces +X
			if a < -100.0: a += 360.0
			o.angles[f][j] = clampf(a - before, HandSolver.OPEN[f][j] - 12.0, HandSolver.CLOSED[f][j]); before = a
	# the thumb has other axes: turn ours until its bones point the same way
	var want := []
	for j in 3: want.append((inv * (p[0][j + 1] - p[0][j])).normalized())
	var best := _thumb_error(solver, o, want)
	for step: float in [16.0, 8.0, 4.0, 2.0]:
		for k in 4:
			for s: float in [step, -step]:
				var old: float = o.oppose if k == 3 else o.angles[0][k]
				var v := clampf(old + s, 0.0, 80.0) if k == 3 else clampf(old + s, HandSolver.OPEN[0][k] - 10.0, HandSolver.CLOSED[0][k])
				if k == 3: o.oppose = v
				else: o.angles[0][k] = v
				var e := _thumb_error(solver, o, want)
				if e < best: best = e; break
				if k == 3: o.oppose = old
				else: o.angles[0][k] = old
	return o

static func _thumb_error(solver: HandSolver, pose: Dictionary, want: Array) -> float:
	var q := solver.finger_points(pose, 0, Transform3D.IDENTITY); var e := 0.0
	for j in 3: e += (q[j + 1] - q[j]).normalized().distance_squared_to(want[j]) * (1.0 + j)
	return e
