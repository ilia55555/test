class_name Game
extends Node3D
## The whole game: menu, stages, weapons, saving and results.
## Render check of the hands: godot --path . -- --shots=DIR [--only=pistol,m4@1.5,m4+] [--view=x,y,z]
##   "m4@r1.5" = that moment of the reload, "m4@1.5" = that moment of the suppressor animation, "+" = aiming, view = extra camera in player space looking at the item

@onready var player: Player = $Player
@onready var arms: FpsArms = $Player/Camera/Arms
@onready var hud: Hud = $UI/Hud
@onready var radio: Radio = $UI/Radio
@onready var menu: GameMenu = $Menu
@onready var env: WorldEnvironment = $Env
@onready var sun: DirectionalLight3D = $Sun
@onready var view_sun: DirectionalLight3D = $ViewSun
@onready var rim: DirectionalLight3D = $Rim

var stage: Stage
var playing := false
var reason := ""
var report: Array = []                           ## [[text, value]] for the result page
var rim_energy := 1.3
var guns: Array[Grippable] = []                  ## carried in this stage
var _items := {}
var _use := {}
var _hold := 0.0

func _ready() -> void:
	randomize(); add_child(Snd.new()); Data.restore(); Keys.apply(); hud.game = self; menu.game = self
	player.hurt.connect(hud.pain); player.died.connect(_died); player.stepped.connect(func(loud: float) -> void: if loud > 0.0 and playing: stage.noise(player.position, loud))
	player.shooter.struck.connect(_struck); player.shooter.shot_at.connect(_heard); menu.action.connect(_action); get_window().focus_exited.connect(_focus_lost); apply("")
	for a in OS.get_cmdline_user_args(): if a.begins_with("--shots="): _shots(a.get_slice("=", 1)); return
	to_menu()

# ---- settings
func apply(only := "") -> void:
	var v := Data.values; var vp := get_viewport()
	if only in ["", "fullscreen"]:
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if v.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode: DisplayServer.window_set_mode(mode)
	if only in ["", "vsync"]: DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = v.fps; vp.scaling_3d_scale = clampf(v.scale, 0.5, 1.0); vp.msaa_3d = clampi(v.msaa, 0, 3) as Viewport.MSAA
	if only in ["", "shadows"]:
		var q := clampi(v.shadows, 0, 3); RenderingServer.directional_shadow_atlas_set_size([2048, 2048, 4096, 8192][q], q < 3); vp.positional_shadow_atlas_size = [1024, 2048, 4096, 4096][q]
		for f: Callable in [RenderingServer.directional_soft_shadow_filter_set_quality, RenderingServer.positional_soft_shadow_filter_set_quality]: f.call([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.SHADOW_QUALITY_SOFT_ULTRA][q])
	env.environment.ssao_enabled = v.ssao; player.hip_fov = v.fov; player.aim_fov = v.fov * 0.7; player.sensitivity = v.sens; player.pad_sens = v.pad_sens; player.invert_y = v.invert; player.aim_toggle = v.aim_toggle; player.crouch_toggle = v.crouch_toggle; Snd.levels()

# ---- flow
func _action(what: String) -> void:
	match what:
		"start": start()
		"resume": resume()
		"menu": to_menu()

func _drop() -> void:
	playing = false; Snd.hush(); radio.clear(); arms.release(); arms.snap(); player.shooter.clear_holes()
	if stage: stage.over = true; remove_child(stage); stage.queue_free(); stage = null

func to_menu() -> void:
	get_tree().paused = false; _drop(); _put(preload("res://scripts/stage_menu.gd").new()); player.hide(); player.process_mode = Node.PROCESS_MODE_DISABLED; $UI.hide(); (stage.get("cam") as Camera3D).current = true; rim.light_energy = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; menu.open("menu"); Snd.music(true)

func _put(s: Stage) -> void: stage = s; add_child(s); s.setup(self)

func start() -> void:
	menu.open("load"); await get_tree().process_frame; await get_tree().process_frame
	get_tree().paused = false; _drop(); _put(load(Data.STAGES[Data.stage].map if Data.stage >= 0 else "res://scripts/stage_range.gd").new()); stage.ended.connect(_ended); reason = ""; report = []
	player.show(); player.process_mode = Node.PROCESS_MODE_INHERIT; player.controls = true; player.place(stage.start.origin, stage.start.basis.get_euler().y); player.toughness = 1.0; player.shooter.shots = 0; player.shooter.hits = 0; player.cam.current = true
	hud.stage = stage; hud.player = player; hud.full = true; hud.reset(); $UI.show(); _equip(); hud.notice = (["این فایل‌ها در پوشهٔ assets نیستند:"] + Models.missing()) if Data.stage < 1 and Models.missing() else []
	for i in 10: await get_tree().process_frame                                       # the paths of the new map and the light of its sky are ready
	menu.hide(); Snd.music(false); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; playing = true; stage.begin()

func pause() -> void:
	if not playing or get_tree().paused: return
	get_tree().paused = true; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; menu.open("pause")

func resume() -> void: menu.hide(); get_tree().paused = false; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _focus_lost() -> void: if playing and not OS.has_feature("editor_hint") and DisplayServer.get_name() != "headless": pause()

func _died() -> void:
	if not playing: return
	Snd.once("breath", "Effects"); radio.say("down"); stage.finish(false, "از پا درآمدید")

func _ended(win: bool, why: String) -> void:
	if not playing: return
	playing = false; reason = why; player.controls = false; player.wish = Vector2.ZERO; player.fire = false; player.run = false; player.aim = false; hud.prompt("", 0); var s := stage; await get_tree().create_timer(1.5 if win else 2.6, false).timeout
	if stage != s: return
	_score(win); get_tree().paused = true; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; menu.open("win" if win else "over"); Snd.hush(); Snd.once("good" if win else "hit")

func _score(win: bool) -> void:
	var shooter := player.shooter; var hits := float(shooter.hits) / maxi(shooter.shots, 1); report = [["زمان", Hud.time(stage.clock)], ["هدف‌ها", stage.kills], ["تیر به سر", stage.heads], ["دقت", "%d٪" % roundi(hits * 100)]]
	if not win: return
	var par: float = Data.STAGES[Data.stage].par; var sum := 1000.0 + stage.kills * 100 + stage.heads * 50 + hits * 1000 + clampf(2.0 - stage.clock / par, 0.0, 1.5) * 800
	for b: Array in stage.bonus: report.append(["%s" % b[0], ("+%d" if b[1] > 0 else "%d") % b[1]]); sum += b[1]
	var score := roundi(maxf(sum, 0.0) * [0.8, 1.0, 1.3][Data.level]); var record := Data.finished(Data.stage, score); report.append(["امتیاز", "%d%s" % [score, "  رکورد تازه" if record else ""], true])

# ---- weapons
func item(kind: String) -> Grippable:
	if not _items.has(kind):
		_items[kind] = DemoItems.create(kind)
		if _items[kind]: _items[kind].name = kind; _items[kind].cue.connect(player.shooter.cue)
	return _items[kind]

func _equip() -> void:
	guns.clear(); var free := Data.stage < 0; var list: Array = Data.guns(false) + Data.guns(true) if free else [Data.primary if Data.primary in Data.guns(true) else "", Data.secondary if Data.secondary in Data.guns(false) else Data.guns(false)[0]]
	for k: String in list:
		if k == "": continue
		var g := item(k); g.finish_action(); g.rounds = g.capacity; g.stock = -1 if free else full_stock(g); g.damage = 34.0 if k == "m4" else 30.0; guns.append(g)
		if g.can_suppress(): g.set("fitted", Data.quiet); g.finish_action(); if g is AnimatedPistol: (g as AnimatedPistol)._sup.visible = Data.quiet
	if free: guns.reverse()
	arms.hold(guns[0]); arms.snap()

static func full_stock(g: Grippable) -> int: return g.capacity * (5 if g.long_gun or g.capacity > 20 else 8 if g.capacity < 10 else 4)

func refill() -> void:
	for g in guns: g.stock = maxi(g.stock, full_stock(g)) if g.stock >= 0 else -1
	hud.flash("مهمات پر شد"); player.shooter.cue("mag_in")

func supply(first: int, second: int, t: String) -> void:
	for g in guns: if g.stock >= 0: g.stock = mini(g.stock + (first if g.long_gun or g.capacity > 20 else second), full_stock(g) * 2)
	hud.flash(t); player.shooter.cue("mag_in")

func select(g: Grippable) -> void: if g and arms.upcoming() != g: arms.hold(g)

func _cycle(by: int) -> void: if guns.size() > 1: select(guns[posmod(guns.find(arms.upcoming()) + by, guns.size())])

# ---- what the shots do
func _struck(part: String, down: bool) -> void: hud.hit("سر" if part == "head" and down else "", down); Snd.once("hit", "Interface", -8.0 if down else -14.0)

func _heard(from: Vector3, at: Vector3, loud: float) -> void:
	if not playing: return
	stage.noise(from, loud)
	if loud < 20.0: stage.noise(at, 5.0)

# ---- each frame
func _process(delta: float) -> void:
	if not playing: return
	var roof := not stage.clear(player.eye(), player.eye() + sun.global_basis.z * 14.0) or not stage.clear(player.eye(), player.eye() + Vector3(0, 9, 0)); rim.light_energy = lerpf(rim.light_energy, rim_energy * (0.25 if roof else 1.0), 1.0 - exp(-5.0 * delta))
	_use = {}; var best := 0.80
	for u: Dictionary in stage.uses:
		if not u.on: continue
		var d: Vector3 = u.at - player.eye(); var f := -player.cam.global_basis.z.dot(d.normalized())
		if d.length() < u.r + 0.5 and f > best: best = f; _use = u
	if _use and Input.is_action_pressed("use"):
		if _hold >= 0.0: _hold += delta
		if _hold >= _use.hold: _hold = -1.0; (_use.f as Callable).call()
	else: _hold = 0.0
	hud.prompt(_use.t if _use else "", clampf(_hold / _use.hold, 0, 1) if _use else 0.0)

func _input(e: InputEvent) -> void:
	Keys.seen(e)
	if e.is_action_pressed("screen"): Data.values.fullscreen = not Data.values.fullscreen; Data.save(); apply("fullscreen")

func _unhandled_input(e: InputEvent) -> void:
	if not playing or get_tree().paused: return
	if e is InputEventMouseMotion: player.look(e.relative); return
	if e.is_action_pressed("pause") or e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE: pause(); get_viewport().set_input_as_handled(); return
	if e is InputEventKey and e.echo or not player.alive(): return
	var it := arms.item
	if e.is_action_pressed("reload"): if it and arms.is_ready(): it.reload()
	if e.is_action_pressed("suppressor"): if it and not arms.is_busy() or it is Gun: it.toggle_suppressor()
	if e.is_action_pressed("inspect"): if it and arms.is_ready(): it.inspect()
	if e.is_action_pressed("light"): player.toggle_light(); player.shooter.cue("dry")
	if e.is_action_pressed("swap"): _cycle(1)
	if e.is_action_pressed("swap_back"): _cycle(-1)
	if e.is_action_pressed("weapon1"): select(guns[0])
	if e.is_action_pressed("weapon2") and guns.size() > 1: select(guns[1])
	if e.is_action_pressed("hud"): hud.full = not hud.full
	if Data.stage < 0 and e is InputEventKey and e.pressed:
		var k: Key = e.physical_keycode
		if k == KEY_0: arms.release()
		elif k == KEY_N: stage.call("clean")
		elif k >= KEY_3 and k <= KEY_9: select(item((["pistol", "flashlight", "ball", "can", "bat", "crate", "card"])[k - KEY_3]))

func _shots(dir: String) -> void:
	to_menu(); menu.hide(); player.show(); _drop(); Data.stage = -1; _put(preload("res://scripts/stage_range.gd").new()); player.place(Vector3(0, 0, 0), 0.0); player.cam.current = true; rim.light_energy = 1.3; $UI.hide(); arms.sway = 0.0; set_process(false); arms.set_process(false); player.set_physics_process(false); player.cam.fov = player.hip_fov
	var list: Array = ["", "palms", "fist"] + DemoItems.names()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): list = Array(a.get_slice("=", 1).split(","))
	var eye: Camera3D
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			var v := a.get_slice("=", 1).split_floats(","); eye = Camera3D.new(); eye.fov = 40; eye.near = 0.02
			player.cam.add_child(eye); eye.position = Vector3(v[0], v[1], v[2]); eye.current = true
	for k: String in list:
		var at := -1.0
		var file := k
		var aimed := k.ends_with("+"); k = k.trim_suffix("+")
		var tail := k.get_slice("@", 1) if "@" in k else ""; k = k.get_slice("@", 0)
		if tail != "" and tail.is_valid_float(): at = float(tail)
		arms.hold(null if k in ["", "open", "palms", "fist"] else item(k))
		arms.trigger = 1.0 if k == "fist" else 0.0
		arms.show_palms = k == "palms"
		arms.snap()
		if arms.item: arms.item.finish_action()
		if arms.item is Gun: arms.item.fitted = at > 0.0; arms.item.seek(maxf(at, 0.0)); arms.snap()
		if arms.item is AnimatedPistol and at > 0.0: arms.item.fitted = true; arms.item._sup.show()
		if tail.begins_with("i"): arms.item._look_t = float(tail.substr(1)); arms.snap()
		if tail.begins_with("r"): arms.item.seek_reload(float(tail.substr(1))); arms.snap()
		arms.aiming = aimed; arms.snap(); player.cam.fov = player.aim_fov if aimed else player.hip_fov
		if tail.begins_with("w") or tail.begins_with("u"): arms.pose_walk(float(tail.substr(1)), tail.begins_with("u"))
		if eye and arms.item: eye.look_at(arms.item.global_position)
		for i in 3: await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, file if file else "open"])
		for s: String in arms.grip_info(): print(k, " ", s, " contacts=", arms.grip_info()[s].touch, " ", arms.grip_info()[s].pose.angles)
	get_tree().quit()
