extends Node3D
## 1-9: grab an item, 0: empty hands, F: turn empty hands, T: suppressor on / off, left mouse: trigger / fist, right mouse: look, Esc: quit.
## Render check: godot --path . -- --shots=DIR [--only=pistol,m4@1.5] [--view=x,y,z] (extra camera there, in player space, looking at the item)

@onready var cam: Camera3D = $Camera
@onready var arms: FpsArms = $Camera/Arms
@onready var label: Label = $UI/Label
var _items := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): _shots(a.get_slice("=", 1)); return
	_select("m4")
	await get_tree().create_timer(1.2).timeout
	if arms.item is M4 and not arms.item.fitted: arms.item.toggle_suppressor()

func _select(kind: String) -> void:
	if kind == "": arms.release()
	else:
		if not _items.has(kind): _items[kind] = DemoItems.create(kind)
		if arms.item != _items[kind]: arms.hold(_items[kind])

func _process(_d: float) -> void:
	arms.trigger = 1.0 if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0.0

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		arms.add_look(e.relative)
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			cam.rotation.y -= e.relative.x * 0.003; cam.rotation.x = clampf(cam.rotation.x - e.relative.y * 0.003, -1.4, 1.4)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if arms.item and not arms.item.busy() and arms.item.right_style == HandSolver.Style.TRIGGER: arms.kick()
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE: get_tree().quit()
		elif e.keycode == KEY_0: _select("")
		elif e.keycode == KEY_F: arms.show_palms = not arms.show_palms
		elif e.keycode == KEY_T:
			if arms.item is M4: arms.item.toggle_suppressor()
		elif e.keycode >= KEY_1 and e.keycode <= KEY_9: _select(DemoItems.names()[e.keycode - KEY_1])

func _shots(dir: String) -> void:
	label.hide(); arms.sway = 0.0; set_process(false); arms.set_process(false)
	var list: Array = ["", "palms", "fist"] + DemoItems.names()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): list = Array(a.get_slice("=", 1).split(","))
	var eye: Camera3D
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			var v := a.get_slice("=", 1).split_floats(","); eye = Camera3D.new(); eye.fov = 40; eye.near = 0.02
			cam.add_child(eye); eye.position = Vector3(v[0], v[1], v[2]); eye.current = true
	for k: String in list:
		var at := -1.0                               # "m4@1.5" = that moment of the suppressor animation
		var file := k
		if "@" in k: at = float(k.get_slice("@", 1)); k = k.get_slice("@", 0)
		_select("" if k in ["", "open", "palms", "fist"] else k)
		arms.trigger = 1.0 if k == "fist" else 0.0
		arms.show_palms = k == "palms"
		arms.snap()
		if arms.item is M4: arms.item.fitted = at > 0.0; arms.item.seek(maxf(at, 0.0)); arms.snap()
		if eye and arms.item: eye.look_at(arms.item.global_position)
		for i in 3: await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, file if file else "open"])
		for s: String in arms.grip_info(): print(k, " ", s, " contacts=", arms.grip_info()[s].touch, " ", arms.grip_info()[s].pose.angles)
	get_tree().quit()
