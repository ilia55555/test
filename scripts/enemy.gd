class_name Enemy
extends CharacterBody3D
## An enemy: walks his round, sees and hears, looks for the player, fights from cover and calls the others.

enum { PATROL, SEARCH, FIGHT, DEAD }
const WALK := 1.35
const RUN := 4.1
const SIGHT := 60.0
const CONE := 0.42                               ## cosine of half the viewing angle
const MAG := 30

var stage: Stage
var body := Soldier.new()
var round_: Array = []                           ## patrol points; one point = stands guard there
var facing := 0.0                                ## yaw at the last patrol point when standing guard
var state := PATROL
var health := 100.0
var aware := 0.0                                 ## 0..1, the player is recognised at 1
var sees := false
var hunter := false                              ## knows where the player is from the start (attack waves)
var known := Vector3.ZERO                        ## last known place of the player
var seen_for := 0.0
var lost_for := 0.0
var fight_time := 0.0
var _path := PackedVector3Array()
var _at := 0
var _next := 0
var _wait := 0.0
var _think := randf() * 0.12
var _mode := 0.0                                 # time until the next change of place
var _low := false
var _burst := 0
var _cool := 1.0
var _mag := MAG
var _reload := 0.0
var _speed := WALK
var _stuck := 0.0
var _step := 0
var _peek := 0.0
var _voice := AudioStreamPlayer3D.new()
var _snd := {}

func _ready() -> void:
	add_to_group("enemy"); collision_layer = 2; collision_mask = 1 | 2 | 4
	var c := CollisionShape3D.new(); var s := CapsuleShape3D.new(); s.radius = 0.3; s.height = 1.75; c.shape = s; c.position.y = 0.88; c.name = "Body"; add_child(c)
	add_child(body); body.rotation = Vector3.ZERO
	_voice.bus = "Effects"; _voice.unit_size = 5.0; add_child(_voice)
	for n: String in ["step1", "step2", "mag_out", "mag_in"]: _snd[n] = load("res://assets/sounds/%s.wav" % n)
	if hunter: state = FIGHT; known = stage.player().position; aware = 1.0; _mode = 0.0

func alive() -> bool: return state != DEAD

func eye() -> Vector3: return global_position + Vector3(0, 1.12 if body.crouch > 0.5 else 1.62, 0)

func _physics_process(delta: float) -> void:
	if state == DEAD: return
	_think -= delta
	if _think <= 0.0: _look(0.12); _think = 0.12
	match state:
		PATROL: _patrol(delta)
		SEARCH: _search(delta)
		FIGHT: _fight(delta)
	_walk(delta)

# ---- senses
func _look(dt: float) -> void:
	var p := stage.player(); var to := p.eye() - eye(); var d := to.length(); sees = false
	if p.alive() and d < SIGHT:
		var ahead := -global_basis.z.dot(to / maxf(d, 0.01)) if not (state == PATROL) else -Basis(Vector3.UP, rotation.y + body.look_yaw).z.dot(to / maxf(d, 0.01))
		if (ahead > CONE or d < 1.4 or state == FIGHT and ahead > -0.2) and (stage.clear(eye(), p.eye()) or stage.clear(eye(), p.position + Vector3(0, 0.75, 0))): sees = true
	var dark := stage.light_on(p) if sees else 1.0
	if sees and state != FIGHT:
		var rate := clampf(2.6 - d / 13.0, 0.10, 3.0) * dark * (0.6 if p.crouch else 1.0) * (1.25 if p.speed() > 4.0 else 1.0) / float(Data.rules().react)
		if d > 26.0 * maxf(dark, 0.3): rate *= 0.25
		aware += rate * dt * (1.6 if state == SEARCH else 1.0)
		if aware > 0.45 and state == PATROL: known = p.position; body.look_yaw = 0.0; _turn_to(known, 0.3)
		if aware >= 1.0: known = p.position; spot()
	elif state != FIGHT: aware = maxf(aware - dt * 0.10, 0.0 if state == PATROL else 0.25)
	if state == FIGHT:
		if sees and dark < 0.2 and d > 14.0: sees = false
		if sees: known = p.position; seen_for += dt; lost_for = 0.0
		else: seen_for = maxf(seen_for - dt, 0.0); lost_for += dt
	elif Engine.get_physics_frames() % 5 == 0:
		for o: Enemy in get_tree().get_nodes_in_group("fallen"):
			if not o.has_meta("found") and eye().distance_to(o.global_position) < 22.0 and -global_basis.z.dot((o.global_position - eye()).normalized()) > CONE and stage.clear(eye(), o.global_position + Vector3(0, 0.4, 0)):
				o.set_meta("found", true); stage.say("body", false); stage.found_body()
				for e: Enemy in get_tree().get_nodes_in_group("enemy"): e.hear(o.global_position + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)), true)

## The player is recognised: fight, and tell those nearby.
func spot() -> void:
	if state == FIGHT or state == DEAD: return
	var first := state != FIGHT; state = FIGHT; aware = 1.0; _mode = 0.0; _cool = 0.55 * float(Data.rules().react); fight_time = 0.0; seen_for = 0.0; lost_for = 0.0; body.look_yaw = 0.0
	if first: stage.spotted(self)
	for e: Enemy in get_tree().get_nodes_in_group("enemy"):
		if e != self and e.global_position.distance_to(global_position) < 28.0: e.told(known)

func told(at: Vector3) -> void:
	if state == DEAD or state == FIGHT: return
	known = at; _go_search(at, true); aware = maxf(aware, 0.6)

func hear(at: Vector3, sure: bool) -> void:
	if state == DEAD: return
	if state == FIGHT:
		if not sees: known = at
		return
	if state == PATROL and not sure: stage.say("noise", false)
	aware = maxf(aware, 0.6 if sure else 0.4); known = at; _go_search(at, sure)

# ---- what he does
func _patrol(delta: float) -> void:
	body.ready_w = move_toward(body.ready_w, 0.0, delta * 2.0); body.crouch = move_toward(body.crouch, 0.0, delta * 3.0); _speed = WALK
	if _path.size() or round_.is_empty(): return
	_wait -= delta; body.look_yaw = sin(Time.get_ticks_msec() * 0.0007 + get_instance_id() % 7) * 0.9
	if round_.size() == 1:
		if global_position.distance_to(round_[0]) > 0.8: goto(round_[0])
		else: rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-3.0 * delta))
	elif _wait <= 0.0: _next = (_next + 1) % round_.size(); goto(round_[_next]); _wait = randf_range(1.5, 4.0); body.look_yaw = 0.0

func _go_search(at: Vector3, fast: bool) -> void:
	state = SEARCH; _speed = RUN * 0.75 if fast else WALK * 1.3; _wait = 4.0; _mode = 3; body.look_yaw = 0.0; goto(at)

func _search(delta: float) -> void:
	body.ready_w = move_toward(body.ready_w, 0.85, delta * 2.5); body.crouch = move_toward(body.crouch, 0.0, delta * 3.0)
	if _path.size(): return
	_wait -= delta; rotation.y += delta * 0.9 * sin(Time.get_ticks_msec() * 0.0011)
	if _wait <= 0.0:
		_mode -= 1.0; _wait = randf_range(1.5, 3.0); _speed = WALK * 1.3
		if _mode < 0.0 and not stage.alarmed: state = PATROL; aware = 0.0
		else: goto(stage.walkable(known + Vector3(randf_range(-9, 9), 0, randf_range(-9, 9))))

func _fight(delta: float) -> void:
	fight_time += delta; _cool -= delta; _mode -= delta; _peek -= delta; body.ready_w = move_toward(body.ready_w, 1.0 if _path.is_empty() or sees else 0.4, delta * 4.0)
	if not stage.player().alive(): state = PATROL; aware = 0.0; _low = false; return
	if _reload > 0.0:
		_reload -= delta; _low = true
		if _reload <= 0.0: _mag = MAG; _play("mag_in")
	elif _mag <= 0: _reload = 2.4; _play("mag_out"); _burst = 0
	var p := stage.player(); var d := global_position.distance_to(known)
	if lost_for > 5.0 and _path.is_empty() and _reload <= 0.0: # he comes closer to where the player was
		if d < 2.5: _go_search(known, false); return
		_low = false; _speed = RUN * 0.6; goto(known); lost_for = 3.0
	elif _mode <= 0.0 and _reload <= 0.0:
		_mode = randf_range(4.0, 8.0) * (1.0 if sees else 0.6); var spot_ := _cover(p)
		if spot_ != Vector3.INF: _speed = RUN; goto(spot_)
	if _path.is_empty():
		# in place: down between the bursts, up to fire
		if _peek <= 0.0: _peek = randf_range(1.2, 2.6); _low = _reload > 0.0 or not _low and (randf() < 0.3 or not stage.clear(global_position + Vector3(0, 1.05, 0), p.eye()))
	else: _low = false
	body.crouch = move_toward(body.crouch, 1.0 if _low else 0.0, delta * 3.2)
	_turn_to(p.eye() if sees else known, delta * 7.0); var to := (p.position + Vector3(0, 1.15 if not p.crouch else 0.75, 0) if sees else known + Vector3(0, 1.1, 0)) - (global_position + Vector3(0, 1.45 - 0.45 * body.crouch, 0))
	body.look_pitch = lerp_angle(body.look_pitch, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.9, 0.9), 1.0 - exp(-9.0 * delta))
	if _cool > 0.0 or _reload > 0.0 or body.ready_w < 0.9: return
	if _burst <= 0:
		if not sees and not (lost_for < 1.5 and randf() < 0.4): _cool = 0.25; return
		if -global_basis.z.dot(Vector3(to.x, 0, to.z).normalized()) < 0.96: return
		_burst = randi_range(2, 5) if d > 9.0 else randi_range(4, 7)
	_fire(to.normalized()); _burst -= 1; _cool = 0.095 if _burst > 0 else randf_range(0.5, 1.3) * sqrt(float(Data.rules().react)) * (1.0 + d / 60.0)

func _fire(dir: Vector3) -> void:
	_mag -= 1; body.kick(); var p := stage.player(); var from := body.muzzle_at(); var R := Data.rules()
	var off := deg_to_rad((0.75 + 2.6 * exp(-seen_for * 0.9) + 0.18 * p.speed() + (0.9 if _path.size() else 0.0) + 0.25 * _burst * 0.5) * float(R.miss))
	var aim_at := p.position + Vector3(0, randf_range(0.7, 1.35) if not p.crouch else randf_range(0.45, 0.95), 0) if sees else known + Vector3(0, 1.1, 0)
	var chest := global_position + Vector3(0, 1.4 - 0.45 * body.crouch, 0)                       # rays start inside the body, a muzzle may stick through a wall
	dir = (aim_at - chest).normalized(); var side := dir.cross(Vector3.UP).normalized(); var r := off * sqrt(-2.0 * log(maxf(randf(), 0.001))) * 0.7; var w := randf() * TAU
	dir = (dir + side * cos(w) * r + side.cross(dir) * sin(w) * r).normalized()
	var hit := stage.ray(chest, chest + dir * 120.0); var end: Vector3 = hit.position if hit else chest + dir * 120.0
	var q := Geometry3D.get_closest_points_between_segments(chest, end, p.position + Vector3(0, 0.25, 0), p.eye() + Vector3(0, 0.02, 0))
	if q[0].distance_to(q[1]) < 0.24 and p.alive():
		end = q[0]; p.wound(randf_range(9.0, 14.0) * float(R.hurt) * (1.7 if q[1].y > p.eye().y - 0.2 else 1.0), global_position)
	elif hit: p.shooter.impact(hit)
	p.shooter.other_shot(from, end)
	for e: Enemy in get_tree().get_nodes_in_group("enemy"): if e != self and e.state == PATROL and e.global_position.distance_to(global_position) < 55.0: e.told(known)

## A place nearby that hides him when he is down. INF = stay.
func _cover(p: Player) -> Vector3:
	var best := Vector3.INF; var top := -1e9; var pe := p.eye() if sees else known + Vector3(0, 1.6, 0); var here := global_position.distance_to(known)
	for i in 14:
		var w := randf() * TAU; var at := stage.walkable(global_position + Vector3(cos(w), 0, sin(w)) * randf_range(2.0, 10.0))
		if at == Vector3.INF or at.distance_to(global_position) > 14.0: continue
		var hidden := not stage.clear(at + Vector3(0, 0.85, 0), pe); var open := stage.clear(at + Vector3(0, 1.5, 0), pe); var d := at.distance_to(known)
		var s := (5.0 if hidden else 0.0) + (4.0 if open else 0.0) - absf(d - 15.0) * 0.16 - at.distance_to(global_position) * 0.12 - (6.0 if d < 5.0 else 0.0) + randf()
		if here > 26.0: s += (here - d) * 0.5
		for e: Enemy in get_tree().get_nodes_in_group("enemy"): if e != self and (e.global_position.distance_to(at) < 2.2 or e._path.size() and e._path[-1].distance_to(at) < 2.2): s -= 6.0
		if s > top: top = s; best = at
	return best if top > 3.0 else Vector3.INF

# ---- moving
func goto(at: Vector3) -> void:
	_path = stage.way(global_position, at) if at != Vector3.INF else PackedVector3Array(); _at = 1; _stuck = 0.0
	if _path.size() < 2: _path = PackedVector3Array()

func _turn_to(at: Vector3, w: float) -> void:
	var d := at - global_position
	if Vector2(d.x, d.z).length() > 0.2: rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(w, 1.0))

func _walk(delta: float) -> void:
	var want := Vector3.ZERO
	if _path.size():
		var d := _path[_at] - global_position; d.y = 0.0
		if d.length() < (0.35 if _at < _path.size() - 1 else 0.25): _at += 1
		if _at >= _path.size(): _path = PackedVector3Array()
		else: want = d.normalized() * _speed
	for e: Enemy in get_tree().get_nodes_in_group("enemy"):
		var o := global_position - e.global_position; o.y = 0.0
		if e != self and want and o.length() < 0.9 and o.length() > 0.01: want += o.normalized() * (0.9 - o.length()) * 2.5
	if want and (state != FIGHT or not sees and lost_for > 1.5): _turn_to(global_position + want, delta * 7.0)
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(want, 14.0 * delta); var before := global_position
	velocity = Vector3(flat.x, velocity.y - 9.8 * delta if not is_on_floor() else -0.5, flat.z); move_and_slide()
	if want:
		_stuck = _stuck + delta if before.distance_to(global_position) < 0.3 * _speed * delta else 0.0
		if _stuck > 0.7: _path = PackedVector3Array(); _mode = minf(_mode, 0.5) if state == FIGHT else _mode
	body.move = global_basis.inverse() * Vector3(velocity.x, 0, velocity.z)
	if body.steps != _step and flat.length() > 0.8: _step = body.steps; _play("step%d" % (1 + _step % 2), -4.0 if _speed > 2.0 else -12.0)

func _play(n: String, db := -4.0) -> void: _voice.stream = _snd[n]; _voice.volume_db = db; _voice.pitch_scale = randf_range(0.9, 1.05); _voice.play()

# ---- wounds
## True when he is down.
func wound(amount: float, on: Dictionary, dir: Vector3) -> bool:
	if state == DEAD: return false
	if state != FIGHT: amount *= 1.6                                      # taken by surprise
	health -= amount; body.flinch(); known = stage.player().position
	if health > 0.0:
		_cool = maxf(_cool, 0.35); _burst = 0
		if state != FIGHT: aware = 1.0; spot()
		return false
	state = DEAD; remove_from_group("enemy"); add_to_group("fallen"); body.move = global_basis.inverse() * velocity; collision_layer = 0; collision_mask = 0; (get_node("Body") as CollisionShape3D).set_deferred("disabled", true)
	body.fall(dir * 55.0 + Vector3(0, 8, 0), on.get("bone", "Chest")); stage.killed(self, on.get("part", "body") == "head"); return true
