extends Node3D
## Shooting range: ties player, target, HUD and menu together. The key list is in menu.gd.
## Render check: godot --path . -- --shots=DIR [--only=pistol,m4@1.5,m4+] [--view=x,y,z]
##   "m4@r1.5" = that moment of the reload, "m4@1.5" = that moment of the suppressor animation, "+" = aiming, view = extra camera in player space looking at the item

@onready var player: Player = $Player
@onready var cam: Camera3D = $Player/Camera
@onready var arms: FpsArms = $Player/Camera/Arms
@onready var target: ShootingTarget = $Target
@onready var hud: Hud = $UI/Hud
@onready var menu: GameMenu = $Menu
var _items := {}

func _ready() -> void:
	target.scored.connect(_on_scored); target.reset()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): _shots(a.get_slice("=", 1)); return
	menu.setup(self); menu.new_score.connect(_new_score)
	for k: String in ["glock", "m4", "pistol"]: _item(k)         # load now, not at the first key press
	for k: String in ["pistol", "glock", "m4"]:
		if _item(k): _select(k)
	arms.snap(); menu.open()
	if Models.missing(): hud.notice = ["این فایل‌ها در پوشهٔ assets نیستند:"] + Models.missing()

func _new_score() -> void:
	target.reset(); player.shooter.clear_holes()

func _select(kind: String) -> void:
	if kind == "": arms.release()
	elif _item(kind) and arms.item != _item(kind): arms.hold(_item(kind))

func _item(kind: String) -> Grippable:
	if not _items.has(kind):
		_items[kind] = DemoItems.create(kind)
		if _items[kind]: _items[kind].cue.connect(player.shooter.cue)
	return _items[kind]

## Next or previous item with the mouse wheel.
func _cycle(by: int) -> void:
	var list := DemoItems.names().filter(func(k: String) -> bool: return _item(k) != null)
	_select(list[posmod(list.find(_items.find_key(arms.upcoming())) + by, list.size())])

func _on_scored(points: int, total: int, shots: int) -> void:
	hud.score = Hud.fa("امتیاز %d    تیر %d    میانگین %.1f" % [total, shots, float(total) / maxi(shots, 1)])
	if points >= 0: hud.hit(points)

func _process(_d: float) -> void:
	hud.show_cross = arms.aim_amount() < 0.5 and not arms.running and arms.item != null and arms.item.shoots
	hud.gap = 11.0 + player.speed() * 4.0
	var it := arms.item; var gun := it != null and it.capacity > 0
	hud.ammo = Hud.fa("%d / %d" % [it.rounds, it.capacity]) if gun else ""
	hud.ammo_low = gun and it.rounds <= it.capacity / 5
	hud.hint_lines = []
	if gun and it.rounds < it.capacity: hud.hint_lines.append(["R", "در حال تعویض خشاب" if it.reloading() else "تعویض خشاب"])
	if it and it.can_suppress(): hud.hint_lines.append(["T", "باز کردن صداخفه‌کن" if it.get("fitted") else "بستن صداخفه‌کن"])
	hud.hint_lines.append(["Esc", "منو و تنظیمات"])

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: player.look(e.relative)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: _cycle(1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: Key = e.physical_keycode
		if k == KEY_0: _select("")
		elif k == KEY_F: arms.show_palms = not arms.show_palms
		elif k == KEY_N: _new_score()
		elif k == KEY_R:
			if arms.item and arms.is_ready(): arms.item.reload()
		elif k == KEY_T:
			if arms.item and not arms.is_busy() or arms.item is Gun: arms.item.toggle_suppressor()
		elif k == KEY_V:
			if arms.item and arms.is_ready(): arms.item.inspect()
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
		var tail := k.get_slice("@", 1) if "@" in k else ""; k = k.get_slice("@", 0)
		if tail != "" and tail.is_valid_float(): at = float(tail)
		_select("" if k in ["", "open", "palms", "fist"] else k)
		arms.trigger = 1.0 if k == "fist" else 0.0
		arms.show_palms = k == "palms"
		arms.snap()
		if arms.item: arms.item.finish_action()
		if arms.item is Gun: arms.item.fitted = at > 0.0; arms.item.seek(maxf(at, 0.0)); arms.snap()
		if arms.item is AnimatedPistol and at > 0.0: arms.item.fitted = true; arms.item._sup.show()
		if tail.begins_with("i"): arms.item._look_t = float(tail.substr(1)); arms.snap()
		if tail.begins_with("r"): arms.item.seek_reload(float(tail.substr(1))); arms.snap()
		arms.aiming = aimed; arms.snap(); cam.fov = player.aim_fov if aimed else player.hip_fov
		if tail.begins_with("w") or tail.begins_with("u"): arms.pose_walk(float(tail.substr(1)), tail.begins_with("u"))
		if eye and arms.item: eye.look_at(arms.item.global_position)
		for i in 3: await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, file if file else "open"])
		for s: String in arms.grip_info(): print(k, " ", s, " contacts=", arms.grip_info()[s].touch, " ", arms.grip_info()[s].pose.angles)
	get_tree().quit()
