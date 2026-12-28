extends Node3D
## Ties everything together: input, camera, menus and the frame loop.
var world: World; var b: Battle; var fx: Fx; var hud: Hud; var menu: Menu; var touch: Touch; var snd: Sound
var cam := Camera3D.new()
var over: ColorRect
var over_mat := ShaderMaterial.new()
var paused := false
var cam_q := Quaternion.IDENTITY
var view := 0
var ab_k := 0.0; var blur := 0.0; var black := 0.0; var fade := 1.0
var mouse_on := false; var mouse := Vector2.ZERO; var anchor := Vector2.ZERO
var slow := 0.0; var frames := 0; var scale3d := 1.0
const VIEWS := [Vector3(0, 6, 24), Vector3(0, 9, 36)]
const STEER := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]

func _ready() -> void:
	randomize(); Data.restore(); get_tree().quit_on_go_back = false; World.load_heights(); Fx.setup()
	world = World.new(); add_child(world); fx = Fx.new(); add_child(fx); cam.near = .6; cam.far = 60000; add_child(cam); cam.make_current(); snd = Sound.new(); add_child(snd); b = Battle.new(); add_child(b); b.sound.connect(snd.on_sound); b.ended.connect(func(w): menu.open("win" if w else "over"))
	var ui := CanvasLayer.new(); add_child(ui); over = ColorRect.new(); over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); over.mouse_filter = Control.MOUSE_FILTER_IGNORE; over.material = over_mat; ui.add_child(over)
	hud = Hud.new(); hud.b = b; hud.cam = cam; ui.add_child(hud); touch = Touch.new(); touch.tap.connect(_tap); ui.add_child(touch); menu = Menu.new(); menu.b = b; ui.add_child(menu); menu.action.connect(_action)
	_quality(); _action("menu")

func _quality() -> void:
	world.quality(Data.gfx); scale3d = get_viewport().scaling_3d_scale; var s := Shader.new(); s.code = "shader_type canvas_item;\nrender_mode unshaded;\n" + ("#define RICH\n" if not OS.has_feature("mobile") and Data.gfx > 0 else "") + FileAccess.get_file_as_string("res://shaders/overlay.txt"); over_mat.shader = s; fx.mat.set_shader_parameter("soft", not OS.has_feature("mobile") and Data.gfx > 0)

func _action(a: String) -> void:
	match a:
		"start": b.start(); _play()
		"resume": _play()
		"menu": paused = false; b.menu(); menu.open("menu"); cam_q = b.player.q; fade = 1
		"jet": var p := b.player.pos; var q := b.player.q; b.new_player(); b.player.q = q; b.player.pos = p; b.player.axes()
		"gfx": _quality()

func _play() -> void:
	if not paused: cam_q = b.player.q; fade = 1; view = view % 3
	paused = false; menu.hide(); touch.reset(); mouse = get_viewport().get_mouse_position(); anchor = mouse; mouse_on = false

func pause() -> void: if b.mode == "play" and not paused: paused = true; menu.open("pause"); touch.reset()

func _notification(w: int) -> void:
	if not menu: return
	if w in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]: pause()
	elif w == NOTIFICATION_WM_GO_BACK_REQUEST: _escape()

func _escape() -> void:
	if menu.visible and menu.page != "main": menu.back()
	elif paused: _play()
	elif b.mode == "play": pause()
	elif b.mode == "menu" and OS.has_feature("mobile"): get_tree().quit()

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION: return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k: Key = ev.physical_keycode
		if k == KEY_F11: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED else DisplayServer.WINDOW_MODE_FULLSCREEN)
		if k == KEY_ESCAPE or k == KEY_P: _escape(); return
		if b.mode != "play" or paused: return
		if k in STEER: mouse_on = false; anchor = mouse
		match k:
			KEY_F, KEY_ENTER: b.shoot()
			KEY_G: b.flare()
			KEY_R: b.swap()
			KEY_T, KEY_TAB: b.cycle()
			KEY_C: view = (view + 1) % 3
	elif ev is InputEventMouseMotion:
		mouse = ev.position
		if not mouse_on and mouse.distance_to(anchor) > 24: mouse_on = true
	elif ev is InputEventMouseButton and ev.pressed and b.mode == "play" and not paused:
		if ev.button_index == MOUSE_BUTTON_RIGHT: b.shoot()
		elif ev.button_index == MOUSE_BUTTON_MIDDLE: b.flare()

func _tap(k: String) -> void:
	if paused or b.mode != "play": return
	match k:
		"msl": b.shoot()
		"flr": b.flare()
		"tgt": b.cycle()
		"wpn": b.swap()
		"view": view = (view + 1) % 3
		"pause": pause()

static func _curve(v: float) -> float: var a := absf(v); return 0.0 if a < .06 else signf(v) * pow((a - .06) / .94, 1.5)
static func _key(a: Key, c: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(c) else 0.0

func _control(dt: float) -> void:
	var p := b.player; var pitch := _key(KEY_S, KEY_DOWN) - _key(KEY_W, KEY_UP); var roll := _key(KEY_D, KEY_RIGHT) - _key(KEY_A, KEY_LEFT); var sz := hud.size
	if mouse_on and not touch.used: var r := minf(sz.x, sz.y) * .42; roll += _curve(clampf((mouse.x - sz.x / 2) / r, -1, 1)) * Data.sens; pitch += _curve(clampf((sz.y / 2 - mouse.y) / r, -1, 1)) * Data.sens
	roll += _curve(touch.stick.x) * Data.sens; pitch += _curve(touch.stick.y) * Data.sens
	if Data.invert: pitch = -pitch
	if p.loc > 0: p.in_pitch = 0; p.in_roll = 0; p.in_yaw = 0; p.brake = false; p.ab = false; p.gun_t = 0; return
	p.in_pitch = clampf(pitch, -1, 1); p.in_roll = clampf(roll, -1, 1); p.in_yaw = _key(KEY_E, KEY_E) - _key(KEY_Q, KEY_Q)
	if roll == 0 and absf(p.fwd.y) < .75 and p.up.y > -.2: p.in_roll = clampf(p.right.y * .45, -.3, .3) # gentle auto-level
	var up := Input.is_physical_key_pressed(KEY_SHIFT) or touch.down("up"); var dn := Input.is_physical_key_pressed(KEY_X) or touch.down("dn")
	p.throttle = clampf(p.throttle + (float(up) - float(dn)) * dt * .8, 0, 1); p.ab = up and p.throttle >= 1; p.brake = dn
	if Input.is_physical_key_pressed(KEY_SPACE) or touch.down("gun") or (not touch.used and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)): b.fire_gun(p, dt, b.tgt, .0035 / p.pilot.aim, .04 * p.pilot.aim)
	else: p.gun_t = maxf(0, p.gun_t - dt)

func _process(raw: float) -> void:
	var dt := minf(raw, .05); var playing := b.mode == "play" and not paused
	if not paused:
		if playing and b.player.alive: _control(dt)
		b.update(dt); fx.step(dt); _camera(dt)
	snd.step(b, dt, not paused and b.mode in ["play", "dead"], view == 2); world.follow(cam, dt if not paused else 0.0)
	hud.visible = playing; hud.small = touch.used; hud.mouse = mouse if mouse_on and playing and not touch.used else Vector2.INF; touch.visible = touch.used and playing
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN if playing and not touch.used and not OS.has_feature("mobile") else Input.MOUSE_MODE_VISIBLE
	_overlay(dt)
	frames += 1; slow += raw # lower the resolution on slow devices
	if slow > 2.0: var fps := frames / slow; frames = 0; slow = 0; if fps < 36 and scale3d > .5 and playing: scale3d = maxf(.5, scale3d * .85); get_viewport().scaling_3d_scale = scale3d

func _overlay(dt: float) -> void:
	var p := b.player; var on := b.mode == "play" and p.alive; var out := on and p.loc > 0; fade = maxf(0, fade - dt * 1.4); b.flash = maxf(0, b.flash - dt * 1.6); black = lerpf(black, 1.0 if out else 0.0, Data.damp(5.0 if out else 1.6, dt)) if on else 0.0
	blur = lerpf(blur, smoothstep(250, 460, p.speed) * (1.0 if p.ab else .4) if on else 0.0, Data.damp(3, dt))
	for k in [["grey", smoothstep(.3, .95, p.gz) if on else 0.0], ["red", p.gn * .8 if on else 0.0], ["black", black], ["hurt", maxf(b.flash, .25 + .12 * sin(b.time * 5) if on and p.hp < 28 else 0.0)], ["blur", blur], ["fade", maxf(fade, 1 - b.next / .7 if b.won and b.next < .7 and b.mode == "play" else 0.0)], ["aspect", hud.size.x / maxf(hud.size.y, 1)]]: over_mat.set_shader_parameter(k[0], k[1])

func _camera(dt: float) -> void:
	var p := b.player
	if b.mode == "menu" or b.mode == "win":
		var a := -1.7 + sin(b.time * .12) * .9; cam.position = p.pos + Vector3(cos(a) * 21, 4 + sin(a * .7) * 5, sin(a) * 21); cam.look_at(p.pos); cam.translate_object_local(Vector3(6.5, 0, 0)); cam.fov = 50; p.show_body(true); return
	var cock := view == 2 and p.alive
	if p.alive: cam_q = cam_q.slerp(p.q, Data.damp(40.0 if cock else 6.5, dt)); p.show_body(not cock)
	if cock: cam.position = p.pos + p.q * (p.info.eye as Vector3); cam.quaternion = cam_q
	else:
		cam.position = p.pos + cam_q * (VIEWS[view % 2] + Vector3(0, 0, (p.speed - 240) * .016)); cam.position.y = maxf(cam.position.y, World.ground(cam.position.x, cam.position.z) + 4)
	if b.shake > 0: b.shake = maxf(0, b.shake - dt * 1.8); cam.position += Fx.rdir(b.shake * .9)
	elif p.alive and p.load > 5.5: cam.position += Fx.rdir((p.load - 5.5) * .012) # buffet
	if not cock: cam.look_at(p.pos + cam_q * Vector3(0, 1.5, -90), cam_q * Vector3.UP)
	ab_k += ((1.0 if p.ab and p.alive else 0.0) - ab_k) * Data.damp(2.2, dt); cam.fov = lerpf(cam.fov, 62.0 if cock else 58 + 15 * ab_k, Data.damp(4, dt))
