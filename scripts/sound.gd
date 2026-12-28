class_name Sound
extends Node3D
var s := {}
var loops := {}
var pool: Array[AudioStreamPlayer3D] = []
var flat: Array[AudioStreamPlayer] = []
var late: Array = [] ## far blasts arrive late
var foe: AudioStreamPlayer3D
var gun_t := 0.0; var tick_t := 0.0; var warn_t := 0.0; var breath_t := 0.0; var heart_t := 0.0; var pull_t := 0.0; var egun_t := 0.0

func _ready() -> void:
	for n in ["engine", "burner", "wind", "gun", "launch", "boom", "hit", "flare", "tick", "lock", "locked", "missile", "pull", "breath", "heart", "good"]: s[n] = load("res://audio/%s.wav" % n)
	for n in ["engine", "burner", "wind", "locked"]:
		var w: AudioStreamWAV = s[n]; w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = int(w.get_length() * w.mix_rate); var p := AudioStreamPlayer.new(); p.stream = w; p.volume_db = -80; add_child(p); p.play(); loops[n] = p
	for i in 14: var p := AudioStreamPlayer3D.new(); p.max_distance = 9000; p.attenuation_filter_cutoff_hz = 20500; add_child(p); pool.append(p)
	for i in 10: var p := AudioStreamPlayer.new(); add_child(p); flat.append(p)
	foe = AudioStreamPlayer3D.new(); foe.stream = s.engine; foe.unit_size = 45; foe.max_distance = 1600; foe.volume_db = 6; add_child(foe)

func play(n: String, vol := 1.0, pitch := 1.0) -> void:
	for p in flat: if not p.playing: p.stream = s[n]; p.volume_db = linear_to_db(vol); p.pitch_scale = pitch; p.play(); return

func on_sound(n: String, at: Vector3, k: float) -> void:
	match n:
		"gun": if gun_t <= 0: gun_t = .044; play("gun", .34, randf_range(.95, 1.05))
		"egun": if egun_t <= 0: egun_t = .09; _at("gun", at, .7, .72, 120)
		"boom": var d := get_viewport().get_camera_3d().global_position.distance_to(at); late.append([minf(1.6, d / 1400), at, k, clampf(1.25 - k * .3 - d / 9000, .5, 1.4)])
		"launch": _at("launch", at, 1, randf_range(.9, 1.1), 180)
		"flare": _at("flare", at, .9, 1, 150)
		_: play(n, k * .8)

func _at(n: String, p: Vector3, vol: float, pitch: float, size: float) -> void:
	for q in pool: if not q.playing: q.stream = s[n]; q.position = p; q.unit_size = size; q.volume_db = linear_to_db(vol); q.pitch_scale = pitch; q.play(); return

func _loop(n: String, v: float, pitch := 1.0) -> void: var p: AudioStreamPlayer = loops[n]; p.volume_db = linear_to_db(maxf(.0001, lerpf(db_to_linear(p.volume_db), v, .15))); p.pitch_scale = pitch

func step(b: Battle, dt: float, live: bool, cockpit: bool) -> void:
	var out: bool = b.player.loc > 0 and b.player.alive; AudioServer.set_bus_volume_db(0, lerpf(AudioServer.get_bus_volume_db(0), linear_to_db(maxf(.0001, Data.vol * (.15 if out else 1.0) if live else 0.0)), .2))
	var p := b.player; var a := 1.0 if p.alive else 0.0; var ins := .6 if cockpit else 1.0; var sp := clampf((p.speed - 95) / 365, 0, 1)
	_loop("engine", a * (.22 + p.throttle * .3) * ins, .7 + p.throttle * .45 + sp * .1); _loop("burner", a * p.ab_k * .7 * ins); _loop("wind", a * (sp * sp * .22 + absf(p.rp) * .12), .8 + sp * .5)
	gun_t -= dt; egun_t -= dt
	for i in range(late.size() - 1, -1, -1): late[i][0] -= dt; if late[i][0] <= 0: _at("boom", late[i][1], minf(2.5, 1.6 * late[i][2] + .4), late[i][3], 330); late.remove_at(i)
	var near: Aircraft = null; var nd := 1500.0; var cam := get_viewport().get_camera_3d().global_position
	for e in b.enemies: if e.alive and e.pos.distance_to(cam) < nd: nd = e.pos.distance_to(cam); near = e
	if near:
		foe.position = near.pos; foe.pitch_scale = clampf(1 - (near.vel - p.vel).dot((near.pos - cam) / maxf(nd, 1)) / 650, .55, 1.8)
		if not foe.playing: foe.play()
	elif foe.playing: foe.stop()
	if b.mode != "play" or not live or a == 0: _loop("locked", 0); return
	breath_t -= dt; heart_t -= dt; tick_t -= dt; warn_t -= dt; pull_t -= dt
	if breath_t <= 0 and p.loc <= 0 and (p.load > 6 or p.gz > .25 or p.daze > 0): breath_t = 1.2 - p.gz * .4; play("breath", .3 + p.gz * .4, 1 + p.gz * .25)
	if heart_t <= 0 and (p.gz > .35 or p.loc > 0): heart_t = .95 if p.loc > 0 else .72 - p.gz * .25; play("heart", 4.0 if p.loc > 0 else .4 + p.gz * .6)
	_loop("locked", .07 if b.tgt and b.lock >= 1 else 0.0)
	if b.tgt and b.lock > .02 and b.lock < 1 and tick_t <= 0: tick_t = .3 - b.lock * .16; play("lock", .16)
	var md := 1e9; for k in b.missiles: if not k.mine and k.tgt is Aircraft and k.tgt == p: md = minf(md, k.pos.distance_to(p.pos))
	if md < 1e8:
		if warn_t <= 0: warn_t = .24 if md < 1500 else .5; play("missile", .3, 1.15 if md < 900 else 1.0)
	elif b.pull and pull_t <= 0: pull_t = .55; play("pull", .4)
	elif warn_t <= 0 and b.enemies.any(func(e): return e.alive and e.ai.lock > .8): warn_t = .7; play("lock", .2, .6)
