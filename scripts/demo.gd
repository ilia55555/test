extends Node3D
## WASD move, Shift run, Space jump, C crouch, left mouse fire / fist, right mouse aim, T suppressor, R new score,
## 1-9 items, 0 empty hands, F turn empty hands, Esc free the mouse (again: quit).
## Render check: godot --path . -- --shots=DIR [--only=pistol,m4@1.5,m4+] [--view=x,y,z]
##   "m4@1.5" = that moment of the suppressor animation, "+" = aiming, view = extra camera in player space looking at the item

@onready var player: Player = $Player
@onready var cam: Camera3D = $Player/Camera
@onready var arms: FpsArms = $Player/Camera/Arms
@onready var target: ShootingTarget = $Target
@onready var hud: Hud = $UI/Hud
@onready var label: Label = $UI/Label
@onready var score: Label = $UI/Score
var _items := {}

func _ready() -> void:
	target.scored.connect(_on_scored); target.reset()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): _shots(a.get_slice("=", 1)); return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_select("m4")
	await get_tree().create_timer(1.2).timeout
	if arms.item is M4 and not arms.item.fitted: arms.item.toggle_suppressor()

func _select(kind: String) -> void:
	if kind == "": arms.release()
	else:
		if not _items.has(kind): _items[kind] = DemoItems.create(kind)
		if arms.item != _items[kind]: arms.hold(_items[kind])

func _on_scored(points: int, total: int, shots: int) -> void:
	score.text = "Score %d   Hits %d   Average %.1f" % [total, shots, float(total) / maxi(shots, 1)]
	if points >= 0: hud.hit(points)

func _process(_d: float) -> void:
	hud.show_cross = arms.aim_amount() < 0.5 and not arms.running and arms.item != null and arms.item.shoots
	hud.gap = 11.0 + player.speed() * 4.0

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: player.look(e.relative)
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: Key = e.physical_keycode
		if k == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else: get_tree().quit()
		elif k == KEY_0: _select("")
		elif k == KEY_F: arms.show_palms = not arms.show_palms
		elif k == KEY_R: target.reset(); player.shooter.clear_holes()
		elif k == KEY_T:
			if arms.item is M4: arms.item.toggle_suppressor()
		elif k >= KEY_1 and k <= KEY_9: _select(DemoItems.names()[k - KEY_1])

func _shots(dir: String) -> void:
	$UI.hide(); arms.sway = 0.0; set_process(false); arms.set_process(false); player.set_physics_process(false); cam.fov = player.hip_fov
	var list: Array = ["", "palms", "fist"] + DemoItems.names()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): list = Array(a.get_slice("=", 1).split(","))
	var eye: Camera3D
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			var v := a.get_slice("=", 1).split_floats(","); eye = Camera3D.new(); eye.fov = 40; eye.near = 0.02
			cam.add_child(eye); eye.position = Vector3(v[0], v[1], v[2]); eye.current = true
	for k: String in list:
		var at := -1.0                             
		var file := k
		var aimed := k.ends_with("+"); k = k.trim_suffix("+")
		if "@" in k: at = float(k.get_slice("@", 1)); k = k.get_slice("@", 0)
		_select("" if k in ["", "open", "palms", "fist"] else k)
		arms.trigger = 1.0 if k == "fist" else 0.0
		arms.show_palms = k == "palms"
		arms.snap()
		if arms.item is M4: arms.item.fitted = at > 0.0; arms.item.seek(maxf(at, 0.0)); arms.snap()
		arms.aiming = aimed; arms.snap(); cam.fov = player.aim_fov if aimed else player.hip_fov
		if eye and arms.item: eye.look_at(arms.item.global_position)
		for i in 3: await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, file if file else "open"])
		for s: String in arms.grip_info(): print(k, " ", s, " contacts=", arms.grip_info()[s].touch, " ", arms.grip_info()[s].pose.angles)
	get_tree().quit()
