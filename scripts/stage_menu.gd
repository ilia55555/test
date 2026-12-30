extends Stage
## The scene behind the main menu.
var _t := 0.0
var cam := Camera3D.new()
var _man: Soldier = Hero.new() if Models.has("hero") else Soldier.new()

func build() -> void:
	lights("dusk", 118.0, 40.0); ground(Surfaces.mat("asphalt")); container(Vector3(-5.5, 0, -7), 12, Color(0.12, 0.22, 0.30)); container(Vector3(4.5, 0, -10), -8, Color(0.30, 0.12, 0.08)); container(Vector3(14, 0, -5), 80, Color(0.20, 0.25, 0.16)); fence(Vector2(-30, -16), Vector2(30, -16))
	house(Rect2(-22, -14, 11, 9), 3.4, Surfaces.mat("stucco"), {"e": [[2, 1.1, 0, 2.1], [5, 1.8, 0.95, 2.1]]}); lamp(Vector3(-16, 3.1, -9), 9, 2.5); crate(Vector3(-2.6, 0, -4.2), 1.1, 14); crate(Vector3(-3.7, 0, -3.9), 0.8, 30); barrel(Vector3(-1.5, 0, -5.0)); barrel(Vector3(1.6, 0, -6.0), Color(0.35, 0.10, 0.06)); barrier(Vector3(4.2, 0, -3.6), 12, 2); sandbags(Vector3(-6.5, 0, -2.0), 3.2, 20)
	_man.position = Vector3(-0.75, 0, -2.0); _man.rotation_degrees.y = 180 - 24; add_child(_man); var fill := OmniLight3D.new(); fill.position = Vector3(0.9, 2.1, 0.4); fill.omni_range = 5.0; fill.light_energy = 1.6; fill.light_color = Color(1.0, 0.86, 0.72); fill.shadow_enabled = true; add_child(fill); cam.fov = 38; add_child(cam); _physics_process(0.0)

func _physics_process(delta: float) -> void:
	_t += delta; cam.position = Vector3(sin(_t * 0.13) * 0.35, 1.45 + sin(_t * 0.17) * 0.06, 1.4); cam.look_at(Vector3(0.30, 1.22, -2.0)); _man.look_yaw = sin(_t * 0.31) * 0.45; _man.ready_w = smoothstep(0.55, 0.8, sin(_t * 0.21))
