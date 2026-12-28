class_name Battle
extends Node3D
## Rules of the fight: weapons, enemy pilots, targeting and the mission. No input and no drawing here, so tests can run it without a screen.

signal sound(what: String, at: Vector3, power: float)
signal ended(won: bool)

const BV := 1150.0

class Bullet:
	var p: Vector3; var v: Vector3; var basis: Basis; var life := 1.7; var mine: bool; var dmg: float
class Flare:
	var is_flare := true; var alive := true; var pos: Vector3; var vel: Vector3; var life: float; var t := 0.0
class Missile:
	var w: Dictionary; var src: Aircraft; var pos: Vector3; var dir: Vector3; var vel: Vector3; var speed: float; var tgt; var mine: bool; var life: float; var age := 0.0; var sm := 0.0; var om := Vector3.ZERO; var node: Node3D

var player: Aircraft
var enemies: Array[Aircraft] = []
var bullets: Array[Bullet] = []
var missiles: Array[Missile] = []
var flares: Array[Flare] = []
var tgt: Aircraft
var mode := "menu" ## menu, play, dead, over, win
var score := 0; var kills := 0; var ammo := 0; var cm := 0; var wpn := 0; var lock := 0.0
var wcd := 0.0; var flare_cd := 0.0; var en_msl := 6.0; var dead_t := 0.0; var next := 0.0; var won := false; var rearm := 0.0
var msg := ""; var msg_t := 0.0; var hit_mark := 0.0; var shake := 0.0; var flash := 0.0; var pull := false; var brief := 0.0
var home := Vector3.ZERO
var time := 0.0

static func lvl() -> Dictionary: return Data.LEVELS[Data.level]
static func skill_of(e: Aircraft) -> float: return clampf(e.skill + lvl().sk, 0, 1)
func say(t: String, s := 2.2) -> void: msg = t; msg_t = s
func left() -> int: return enemies.filter(func(e): return e.alive).size()
func weapon() -> Dictionary: return player.stores[wpn] if wpn < player.stores.size() else {}

# ---- mission ----
func clear() -> void:
	for e in enemies: e.queue_free()
	for m in missiles: if m.node: m.node.queue_free()
	enemies.clear(); missiles.clear(); bullets.clear(); flares.clear(); tgt = null
	if Fx.on: Fx.I.tracers(bullets)

func new_player() -> void:
	if player: player.queue_free()
	player = Aircraft.new(Data.jet, true); add_child(player); player.pilot = Data.PILOTS[Data.pilot]; player.arm(Data.JETS[Data.jet].loads[Data.load_of[Data.jet]]); refill()
	player.q = Quaternion(Vector3.UP, -2.2760334); player.axes(); player.pos = player.fwd * -2200; var top := 0.0
	for i in 8: top = maxf(top, World.ground(player.pos.x + player.fwd.x * i * 400, player.pos.z + player.fwd.z * i * 400))
	player.position.y = maxf(850, top + 450)

func refill() -> void: player.refill(); ammo = player.info.gun; cm = player.info.cm

func menu() -> void: clear(); new_player(); mode = "menu"; brief = 0

func start() -> void: # stage 1: three MiGs near the coast
	clear(); new_player(); mode = "play"; score = 0; kills = 0; wpn = 0; lock = 0; wcd = 0; flare_cd = 0; en_msl = 6; next = 0; won = false; rearm = 0; msg_t = 0; hit_mark = 0; shake = 0; flash = 0; pull = false; brief = 7; home = player.pos
	spawn(3, .55)

func spawn(n: int, skill: float) -> void:
	for i in n:
		var e := Aircraft.new("mig"); add_child(e); var a := atan2(player.fwd.x, player.fwd.z) + randf_range(-.6, .6) + (PI * .8 if i > 2 else 0.0); var d := randf_range(3600, 4800); var p := player.pos + Vector3(sin(a), 0, cos(a)) * d
		p.y = clampf(player.pos.y + randf_range(-200, 500), World.ground(p.x, p.z) + 500, 5000); e.pos = p; var to := (player.pos - p).normalized(); e.q = Quaternion(Vector3.UP, atan2(-to.x, -to.z)); e.axes(); e.skill = skill
		e.pilot = Data.PILOTS[0].duplicate(); e.pilot.tol = randf_range(6.7, 7.7); e.pilot.nerve = randf_range(.5, 1.2); e.arm(Data.JETS.mig.loads[0])
		e.ai = {s = "attack", t = randf_range(2, 5), t0 = 0.0, jink = Vector3.ZERO, jt = 0.0, lock = 0.0, cd = randf_range(4, 9), burst = 0.0, gcd = 0.0, flares = 2, fcd = 0.0, r27 = 2, r73 = 3, hold = 0.0, side = 0}; enemies.append(e)

func _step_mission(dt: float) -> void:
	brief -= dt
	if not player.alive and not won: return # a finished mission still counts after a crash
	if not won and left() == 0:
		won = true; next = 5; score += 2000 + int(round(player.hp)) * 10; say("MISSION COMPLETE", 4); sound.emit("good", Vector3.INF, 1); _save_best()
	if won:
		player.hp = maxf(player.hp, 1); next -= dt
		if next <= 0: mode = "win"; ended.emit(true)

func _save_best() -> void:
	if score > Data.best: Data.best = score; Data.save()

# ---- damage ----
func damage(t: Aircraft, d: float, by_player: bool, at := Vector3.INF) -> void:
	if not t.alive or (t == player and won): return
	t.hp -= d
	if at.is_finite():
		var l := t.to_body(at - t.pos).clamp(Vector3(-4.5, -.6, -7), Vector3(4.5, .9, 7.5)); var old: Array = t.dmg.filter(func(x): return x.p.distance_to(l) < 3.5)
		if old: old[0].v += d
		elif t.dmg.size() < 4: t.dmg.append({p = l, v = d, t = 0.0})
		else: t.dmg[0].v += d
	if t == player: sound.emit("hit", Vector3.INF, minf(1, .3 + d * .03)); shake = minf(1.5, shake + d * .05); flash = minf(1, flash + d * .03)
	elif by_player:
		hit_mark = .15
		if d < 20: sound.emit("tick", Vector3.INF, .5)
		elif t.hp > 0: say("HIT", .8)
	if t.hp <= 0: _kill(t, by_player)

func _boom(p: Vector3, v: Vector3, k: float) -> void:
	if Fx.on: Fx.I.explode(p, v, k)
	sound.emit("boom", p, k)

func _kill(t: Aircraft, by_player: bool) -> void:
	t.hp = 0; t.alive = false; _boom(t.pos, t.vel, 1)
	if t == player: mode = "dead"; dead_t = 3.2; shake = 1.5; _save_best(); return
	t.fall = randf_range(1.6, 3.6); t.spin = randf_range(-4, 4)
	if by_player: kills += 1; score += 1000; say("DESTROYED", 1.6)
	if tgt == t: tgt = null; lock = 0

# ---- guns ----
func lead(from: Aircraft, t: Aircraft) -> Vector3: return (t.vel - from.vel) * (from.pos.distance_to(t.pos) / BV) + t.pos

func fire_gun(ac: Aircraft, dt: float, t: Aircraft, spread: float, assist: float) -> void:
	ac.gun_t -= dt
	while ac.gun_t <= 0:
		ac.gun_t += .075 if ac == player and ac.kind == "mig" else .045
		if bullets.size() >= Fx.MAXB: continue
		if ac == player:
			if ammo <= 0: return
			ammo -= 1
		sound.emit("gun" if ac == player else "egun", ac.pos, 1); var d := ac.fwd
		if t and ac.pos.distance_to(t.pos) < 1700: var l := (lead(ac, t) - ac.pos).normalized(); if l.angle_to(ac.fwd) < assist: d = l
		d = (d + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var b := Bullet.new(); b.p = ac.pos + ac.fwd * 6 + ac.right * 1.2 + ac.up * .5; b.v = d * BV + ac.vel; b.basis = Basis(Quaternion(Vector3.FORWARD, d)); b.mine = ac == player; b.dmg = 14.0 if ac.kind == "mig" else 6.0; bullets.append(b)
		if Fx.on: Fx.I.puff(b.p, ac.vel * 1.02, .05, Color(1, .75, .35), 1, 1.0, 1.7, 0, 2, 1)

static func _sweep(p: Vector3, v: Vector3, dt: float, t: Aircraft, r: float) -> bool: # closest approach within this step
	var rel := p - t.pos; var rv := v - t.vel; var k := clampf(-rel.dot(rv) / maxf(rv.length_squared(), 1e-6), 0, dt); return (rel + rv * k).length_squared() < r * r

func _step_bullets(dt: float) -> void:
	var mine: Array[Aircraft] = [player]
	for i in range(bullets.size() - 1, -1, -1):
		var b := bullets[i]; b.life -= dt; var dead := b.life <= 0
		for t in (enemies if b.mine else mine):
			if dead or not t.alive or not _sweep(b.p, b.v, dt, t, 9.0 if b.mine else 6.0): continue
			dead = true
			if Fx.on: Fx.I.spark(b.p, t.vel)
			damage(t, b.dmg if b.mine else 1.8 * lvl().dmg, b.mine, b.p)
		b.p += b.v * dt
		if not dead and b.p.y < 2500 and b.p.y < World.ground(b.p.x, b.p.z):
			dead = true
			if not Fx.on: pass
			elif b.p.y < 3: Fx.I.splash(b.p)
			else: Fx.I.puff(b.p, Vector3(0, 14, 0), 1.2, Color(.36, .31, .24), .6, 2, 9, 1.4)
		if dead: bullets[i] = bullets[-1]; bullets.pop_back()
	if Fx.on: Fx.I.tracers(bullets)

# ---- missiles ----
func launch(ac: Aircraft, t: Aircraft, id: String, unit: Node3D = null) -> void:
	var m := Missile.new(); m.w = Data.WEAPONS[id]; m.src = ac; m.mine = ac == player; m.tgt = t; m.life = m.w.life; ac.side = -ac.side; m.dir = ac.fwd; m.speed = ac.speed + 40; m.vel = ac.vel
	if unit: m.pos = ac.pos + ac.q * unit.position - ac.up * .6; unit.visible = false
	else: m.pos = ac.pos + ac.right * ac.side * (.9 if ac.kind == "f22" else 2.6) - ac.up * 1.8
	if Fx.on: m.node = Fx.missile_node(id); add_child(m.node); m.node.transform = Transform3D(Basis(ac.q), m.pos)
	missiles.append(m); sound.emit("launch", m.pos, 1)

func _step_missiles(dt: float) -> void:
	var turn_k: float = lvl().turn; var mine: Array[Aircraft] = [player]
	for i in range(missiles.size() - 1, -1, -1):
		var k := missiles[i]; var w := k.w; k.age += dt; k.life -= dt; var boom := k.life <= 0; var hit: Aircraft = null
		if k.tgt != null and (not is_instance_valid(k.tgt) or not k.tgt.alive): k.tgt = null
		# motor burn, then coasting: drag and every turn cost speed, and a slow missile cannot turn hard
		if k.age > .25: k.speed = minf(k.speed + 620 * dt, w.vmax) if k.age < w.burn else k.speed - k.speed * k.speed * .00011 * dt
		if k.tgt != null and k.age > .25:
			var los: Vector3 = k.tgt.pos - k.pos; var d := los.length(); var lim: float = w.turn * (1.0 if k.mine else turn_k) * clampf(k.speed / (w.vmax * .8), .15, 1)
			var blind: bool = k.dir.angle_to(los) > w.fov
			if w.sarh and not k.tgt.is_flare: blind = blind or not is_instance_valid(k.src) or not k.src.alive or k.src.fwd.angle_to(k.tgt.pos - k.src.pos) > 1.0 or (k.mine and tgt != k.tgt)
			if blind: k.tgt = null; k.life = minf(k.life, 1.6) # target left the seeker: it flies on and destroys itself
			else:
				var used := 0.0
				if k.age < .8:
					var to: Vector3 = (k.tgt.vel * (d / maxf(k.speed, 400) * .8) + los).normalized(); var a := k.dir.angle_to(to); used = minf(a / dt, lim)
					if a > 1e-4: k.dir = k.dir.lerp(to, minf(1, used * dt / a)).normalized()
				else: # proportional navigation: turn with the sight line, within what the fins can give
					var om: Vector3 = los.cross(k.tgt.vel - k.vel) / maxf(d * d, 1.0) * 4.0; k.om = k.om.lerp(om.limit_length(lim), 1.0 - exp(-dt / w.lag)); used = k.om.length() # the airframe answers late, so a late hard break makes it overshoot
					k.dir = (k.dir + k.om.cross(k.dir) * dt).normalized()
				k.speed -= k.speed * used * .2 * dt
		if k.age > w.burn and k.speed < 270: k.life = minf(k.life, .3)
		k.vel = k.dir * k.speed
		for t in (enemies if k.mine else mine):
			if not hit and t.alive and k.age > .15 and _sweep(k.pos, k.vel, dt, t, 13.0 if k.mine else 9.0): hit = t; boom = true
		if k.tgt != null and k.tgt.is_flare and k.pos.distance_to(k.tgt.pos) < 25: boom = true
		var from := k.pos; k.pos += k.vel * dt
		if k.pos.y < 2600: var y := World.ground(k.pos.x, k.pos.z); if k.pos.y < y: boom = true; k.pos.y = y + 1
		if k.node: k.node.transform = Transform3D(Basis(Quaternion(Vector3.FORWARD, k.dir)), k.pos); _smoke(k, from, dt)
		if boom:
			_boom(k.pos, hit.vel if hit else Vector3.ZERO, .7 if hit else .45)
			if hit: damage(hit, w.dmg if k.mine else 34 * lvl().dmg, k.mine, k.pos)
			if k.node: k.node.queue_free()
			missiles.remove_at(i)

func _smoke(k: Missile, from: Vector3, dt: float) -> void:
	var lit: bool = k.age < k.w.burn; var gap := (3.0 if k.age < 1.2 else 4.0) if lit else 24.0; var fx := Fx.I
	if k.age > .2:
		k.sm += k.speed * dt; var n := int(k.sm / gap)
		for j in n: var c := randf_range(.74, .9); fx.puff(from.lerp(k.pos, (j + randf()) / n) - k.dir * 2, -k.dir * (20 if lit else 0) + Fx.rdir(2), randf_range(4, 6.5) if lit else 1.6, Color(c, c, c), .45 if lit else .2, 2.2, randf_range(9, 13) if lit else 6, 1.2, .1 if lit and k.age < k.w.burn * .9 else 0.0)
		k.sm -= n * gap
	if lit: fx.puff(k.pos - k.dir * 2.4, k.vel, .06, Color(1, .75, .4), 1, 1.5, .7, 0, 2.5, 1); fx.puff(k.pos - k.dir * 2.4, k.vel * .8, .1, Color(1, .4, .12), .7, 3.5, 1, 0, 1, 1)

func drop_flares(ac: Aircraft) -> void:
	for i in 6: var f := Flare.new(); f.pos = ac.pos - ac.fwd * 7; f.vel = ac.vel * .75 + ac.right * (i - 2.5) * 16 - ac.up * (28 + randf() * 14); f.life = randf_range(2.8, 3.8); flares.append(f)
	var f := flares[-3]; sound.emit("flare", ac.pos, 1)
	# flares pull heat seekers; the chaff in the same release only works well on radar missiles while flying across their path
	for k in missiles:
		if k.tgt != ac or k.pos.distance_to(ac.pos) > 3200: continue
		var beam := absf(ac.fwd.dot((k.pos - ac.pos).normalized())) < .45; var c: float = k.w.cm if k.w.ir else (.6 if beam else .15)
		if randf() < c + (lvl().cm + player.pilot.cm if ac == player else 0.0): k.tgt = f

func _step_flares(dt: float) -> void:
	for i in range(flares.size() - 1, -1, -1):
		var f := flares[i]; f.life -= dt; f.vel *= exp(-1.1 * dt); f.vel.y -= 14 * dt; f.pos += f.vel * dt
		if Fx.on:
			f.t += dt; Fx.I.puff(f.pos, f.vel, .05, Color(1, .95, .8), 1, 1.6, 1.2, 0, 3, 1); Fx.I.puff(f.pos, f.vel, .06, Color(1, .5, .2), .5, 8, 6, 0, 0, 1)
			while f.t > .025: f.t -= .025; Fx.I.puff(f.pos - f.vel * f.t, Fx.rdir(1.5), randf_range(1.6, 2.8), Color(.85, .85, .85), .5, .9, 6, 1, .9)
		if f.life <= 0: f.alive = false; flares.remove_at(i)

# ---- player's weapons ----
static func aspect(t: Aircraft, from: Aircraft) -> float: return .78 + .22 * t.fwd.dot((from.pos - t.pos).normalized()) # a chased jet is harder to reach than an oncoming one

func pick_target() -> Aircraft:
	var b: Aircraft = null; var bs := INF
	for e in enemies: if e.alive: var s := player.fwd.angle_to(e.pos - player.pos) * 2600 + e.pos.distance_to(player.pos); if s < bs: bs = s; b = e
	return b

func cycle() -> void:
	var l := enemies.filter(func(e): return e.alive)
	if l.is_empty(): return
	l.sort_custom(func(a, b): return a.pos.distance_squared_to(player.pos) < b.pos.distance_squared_to(player.pos)); tgt = l[(l.find(tgt) + 1) % l.size()]; lock = 0

func swap() -> void:
	if mode != "play": return
	var n := player.stores.size()
	for i in range(1, n + 1): if player.stores[(wpn + i) % n].n > 0: wpn = (wpn + i) % n; break
	lock = 0; say(weapon().w.n, .9); sound.emit("tick", Vector3.INF, 1)

func shoot() -> void:
	if mode != "play" or not player.alive or player.loc > 0: return
	var e := weapon()
	if e.is_empty() or e.n <= 0: say("EMPTY", .8); return
	if wcd > 0: return
	if lock < 1 or not tgt: say("NO LOCK", .9); return
	wcd = e.w.gap; e.n -= 1; var unit: Node3D = null
	if e.n < e.out: for m in e.m: if m.visible: unit = m; break
	launch(player, tgt, e.id, unit); player.weigh(); say(e.w.fox, .9)
	if e.n <= 0: swap()

func flare() -> void:
	if mode != "play" or player.loc > 0 or flare_cd > 0: return
	if cm <= 0: say("NO FLARES", .8); return
	cm -= 1; flare_cd = 1.2; drop_flares(player)

func _step_lock(dt: float) -> void:
	if player.loc > 0: lock = 0; return
	if not tgt or not tgt.alive: tgt = pick_target(); lock = 0
	if not tgt: return
	var e := weapon(); var d := tgt.pos.distance_to(player.pos); var a := player.fwd.angle_to(tgt.pos - player.pos)
	if e and e.n > 0 and d < e.w.range * aspect(tgt, player) and a < e.w.cone * (1.15 if lock >= 1 else 1.0): lock = minf(1, lock + dt * player.pilot.lock / e.w.lock)
	else: lock = maxf(0, lock - dt * 2)

func _step_rearm(dt: float) -> void: # fly back to the friendly zone for new weapons and repairs
	rearm -= dt; var p := player
	if rearm > 0 or not p.alive or Vector2(p.pos.x - home.x, p.pos.z - home.z).length() > 800: return
	if p.hp < 90 or cm < 4 or ammo < p.info.gun / 3.0 or p.stores.any(func(e): return e.n < e.max / 2.0):
		refill(); p.hp = minf(100, p.hp + 50); rearm = 20; say("REARMED", 2); sound.emit("good", Vector3.INF, .6)
		if p.hp > 90: p.dmg.clear()

# ---- enemy pilots ----
static func fly_toward(e: Aircraft, dir: Vector3) -> void: # bank-and-pull steering
	var l := e.to_body(dir); var ang := acos(clampf(-l.z, -1, 1))
	if ang < .07: e.in_roll = clampf(e.right.y * 1.4, -1, 1); e.in_pitch = clampf(l.y * 7, -1, 1); e.in_yaw = clampf(l.x * 7, -1, 1); return
	var re := atan2(l.x, l.y); e.in_roll = clampf(re * 1.7, -1, 1); e.in_pitch = clampf(ang * 2.6, 0, 1) * maxf(0, cos(re)); e.in_yaw = clampf(l.x * 2, -1, 1) * .6

static func ground_danger(e: Aircraft) -> float:
	var d := 0.0
	for t: float in [.8, 1.8, 3.0, 4.4]: if e.pos.y + e.vel.y * t - World.ground(e.pos.x + e.vel.x * t, e.pos.z + e.vel.z * t) < 230: d = maxf(d, 1 - t * .14)
	return d

func _think(e: Aircraft, dt: float) -> void:
	var A := e.ai; var p := player
	if e.loc > 0: e.in_pitch = 0; e.in_roll = 0; e.in_yaw = 0; e.ab = false; A.burst = 0.0; A.lock = 0.0; return
	for t in ["t", "t0", "cd", "fcd", "jt"]: A[t] -= dt
	var to := p.pos - e.pos; var dist := to.length(); to /= maxf(dist, 1); var off := e.fwd.angle_to(to); var threat := p.fwd.angle_to(-to) if p.alive else 9.0; var inc: Missile = null; var sk := skill_of(e)
	for k in missiles: if k.tgt == e: inc = k; break
	if inc and A.s != "evade": A.s = "evade"; A.t = randf_range(2.2, 3.5); A.jt = 0.0
	elif A.s == "attack":
		if threat < .3 and off > 1.5 and dist < 2200: A.s = "evade"; A.t = randf_range(2.5, 4.5); A.jt = 0.0
		elif dist < 380: A.s = "extend"; A.t = randf_range(2, 3.6); A.jt = 0.0
	elif A.t <= 0: A.s = "attack"; A.t = 4.0
	if inc and A.flares > 0 and A.fcd <= 0 and inc.pos.distance_to(e.pos) < 1100:
		A.fcd = 3.0
		if randf() < sk * .75: A.flares -= 1; drop_flares(e)
	e.ab = false; e.brake = false; var d: Vector3
	if A.s == "attack":
		d = (lead(e, p) - e.pos).normalized() if dist < 1700 else (p.vel * (dist / 900) + p.pos - e.pos).normalized()
		e.throttle = 1.0 if dist > 1500 else clampf(.35 + (dist - 500) / 1500 + (p.speed - 250) / 300, .2, 1); e.ab = dist > 2600
		if off > 1.2 and e.speed > 260: e.throttle = .35 # slow toward corner speed in a turning fight
	else:
		if A.jt <= 0: # pick a new break direction
			A.jt = randf_range(1.1, 2.1); var s := -1.0 if randf() < .5 else 1.0; var j: Vector3
			if A.s == "extend": j = e.fwd + e.right * s * randf_range(.2, .7); j.y = randf_range(-.05, .45)
			else: j = (inc.dir if inc else p.fwd).cross(Vector3.UP) * s + e.fwd * .35; j.y += randf_range(-.45, .6)
			A.jink = j.normalized()
		d = A.jink; A.hold -= dt
		if A.s == "evade" and threat < .4 and dist < 1300 and (A.hold > 0 or A.t0 <= 0): # someone is on the tail: one long hard turn, held until shaken or worn out
			if A.side == 0: A.side = -1 if e.right.y > 0 else 1; A.hold = randf_range(4, 7); A.t = A.hold; A.t0 = A.hold + randf_range(7, 12)
			d = e.fwd.cross(Vector3.UP) * A.side + e.fwd * .25; d.y = -.22 if e.pos.y - World.ground(e.pos.x, e.pos.z) > 900 else .04 # nose low keeps the speed up
		else: A.side = 0; A.hold = 0.0
		e.throttle = 1; e.ab = A.s == "extend" or A.side != 0
	for o in enemies: if o != e and o.alive: var s := o.pos.distance_to(e.pos); if s < 160 and s > .1: d += (e.pos - o.pos) * (1.4 / s * (1 - s / 160))
	var danger := ground_danger(e) # wins over everything else
	if danger > 0: d = Vector3(e.fwd.x, 0, e.fwd.z).normalized() * .8; d.y = .5 + danger
	elif e.pos.y > 6500: d.y = -.5
	fly_toward(e, d.normalized())
	if e.gz > e.pilot.nerve and danger == 0: e.in_pitch *= .6 # disciplined pilots ease off in time
	if not p.alive or danger > 0: A.lock = 0.0; return
	var ga := e.fwd.angle_to(lead(e, p) - e.pos)
	if A.burst > 0:
		A.burst -= dt; fire_gun(e, dt, p, .016 - sk * .007, .05)
		if A.burst <= 0: A.gcd = randf_range(.7, 1.8)
	else:
		A.gcd -= dt
		if ga < .045 and dist < 1150 and A.gcd <= 0: A.burst = randf_range(.35, .5 + sk * .6)
	# R-73 up close, R-27 further out; the R-27 needs its launcher to keep pointing at the target
	var id := "r73" if dist < 2100 and A.r73 > 0 else ("r27" if A.r27 > 0 and dist > 1300 else ""); var reach := 2100.0 if id == "r73" else 4300.0 * lerpf(1, p.sig, .7)
	if id != "" and off < .38 and dist > 600 and dist < reach * aspect(p, e) and A.s == "attack":
		A.lock += dt
		if A.lock > 3.2 - sk and A.cd <= 0 and en_msl <= 0:
			var unit: Node3D = null
			for s in e.stores: if s.id == id: for m in s.m: if m.visible: unit = m
			launch(e, p, id, unit); A[id] -= 1; A.lock = 0.0; A.cd = randf_range(11, 17); en_msl = maxf(2, randf_range(5, 8) - sk * 2) * lvl().gap
	else: A.lock = maxf(0, A.lock - dt * 2)

func _step_enemies(dt: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var e := enemies[i]
		if e.alive:
			_think(e, dt); e.step(dt)
			if e.pos.y < World.ground(e.pos.x, e.pos.z) + 4: _kill(e, true)
			elif player.alive and e.pos.distance_to(player.pos) < 13: damage(player, 60, false); damage(e, 200, true)
		else:
			e.fall -= dt; e.vel.y -= 32 * dt; e.vel *= exp(-.12 * dt); e.position += e.vel * dt; e.q = (e.q * Quaternion(Vector3(.25, .1, .96).normalized(), e.spin * dt)).normalized(); e.quaternion = e.q; e.fwd = e.q * Vector3.FORWARD
			if e.fall <= 0 or e.pos.y < World.ground(e.pos.x, e.pos.z): _boom(e.pos, e.vel * .3, 1.25); if tgt == e: tgt = null
			if e.fall <= 0 or e.pos.y < World.ground(e.pos.x, e.pos.z): e.queue_free(); enemies.remove_at(i); continue
		e.visuals(dt)

# ---- main step ----
func update(dt: float) -> void:
	time += dt; var p := player
	if mode == "menu":
		p.in_pitch = 0; p.in_roll = 0; p.position.y = lerpf(p.pos.y, maxf(700, World.ground(p.pos.x + p.fwd.x * 900, p.pos.z + p.fwd.z * 900) + 380), Data.damp(.5, dt)); p.speed = 200; p.step(dt); p.visuals(dt)
		if Vector2(p.pos.x, p.pos.z).length() > 14000: p.position.x *= -.98; p.position.z *= -.98
		return
	if mode == "win": p.in_pitch = 0; p.in_roll = clampf(p.right.y * .45, -.3, .3); if ground_danger(p) > 0: p.in_pitch = .5
	if p.alive:
		p.step(dt); p.visuals(dt)
		if mode == "play": _step_lock(dt)
		p.position.y = minf(p.pos.y, 7000); pull = false
		for t: float in [.7, 1.5, 2.4]: if p.pos.y + p.vel.y * t < World.ground(p.pos.x + p.vel.x * t, p.pos.z + p.vel.z * t) + 12: pull = true
		if Vector2(p.pos.x, p.pos.z).length() > 19000 and msg_t <= 0: say("RETURN TO THE COMBAT AREA", 1)
		if p.pos.y < World.ground(p.pos.x, p.pos.z) + 2.5: _kill(p, false)
	elif mode == "dead":
		p.show_body(false); p.vel = Vector3.ZERO
		for f in p.flame_nodes: f.visible = false
		if not won: dead_t -= dt
		if dead_t <= 0: mode = "over"; ended.emit(false)
	_step_enemies(dt); _step_missiles(dt); _step_bullets(dt); _step_flares(dt)
	wcd -= dt; flare_cd -= dt; en_msl -= dt; msg_t -= dt; hit_mark -= dt
	if mode == "play" or mode == "dead": _step_rearm(dt); _step_mission(dt)
