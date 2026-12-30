class_name Player
extends CharacterBody3D
## First-person movement, look, aiming and recoil. Uses physical keys, so any keyboard layout works.

const WALK := 3.2
const RUN := 5.6
const AIM := 1.7
const CROUCH := 1.6
const JUMP := 3.8
const STAND_EYE := 1.65
const CROUCH_EYE := 1.05
const SENS := 0.0022                             ## radians per mouse count at sensitivity 1

@export var hip_fov := 60.0
@export var aim_fov := 42.0
var sensitivity := 1.0
var invert_y := false
var aim_toggle := false                          ## right click switches aiming instead of holding it

@onready var cam: Camera3D = $Camera
@onready var arms: FpsArms = $Camera/Arms
@onready var shooter: Shooter = $Shooter
@onready var body: CollisionShape3D = $Body

var controls := true                             ## false: ignore keyboard and mouse
var wish := Vector2.ZERO                         ## x right, y forward; filled from the keys
var fire := false
var aim := false
var run := false
var crouch := false
var _held := false
var _yaw := 0.0
var _pitch := 0.0
var _recoil := Vector2.ZERO                      # pitch, yaw that swings back
var _eye := STAND_EYE
var _dip := 0.0
var _steps := 0
var _sounds: Array = [preload("res://assets/sounds/step1.wav"), preload("res://assets/sounds/step2.wav")]
var _feet := AudioStreamPlayer.new()

func _ready() -> void:
	_yaw = rotation.y; add_child(_feet); _feet.volume_db = -10.0

func speed() -> float: return Vector2(velocity.x, velocity.z).length()

func look(relative: Vector2) -> void:
	var k := SENS * sensitivity * lerpf(1.0, 0.55, arms.aim_amount())
	_yaw -= relative.x * k; _pitch = clampf(_pitch - relative.y * k * (-1.0 if invert_y else 1.0), -1.45, 1.45); arms.add_look(relative)

func add_recoil(strength: float) -> void:
	var up := deg_to_rad(0.85) * strength * (0.75 if crouch else 1.0); var side := deg_to_rad(randf_range(-0.35, 0.35)) * strength
	_recoil += Vector2(up * 0.7, side * 0.7); _pitch = minf(_pitch + up * 0.3, 1.45); _yaw += side * 0.3

func _read_keys() -> void:
	var live := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var k := func(c: Key) -> float: return 1.0 if Input.is_physical_key_pressed(c) else 0.0
	wish = Vector2(k.call(KEY_D) - k.call(KEY_A), k.call(KEY_W) - k.call(KEY_S))
	run = Input.is_physical_key_pressed(KEY_SHIFT); crouch = Input.is_physical_key_pressed(KEY_C) or Input.is_physical_key_pressed(KEY_CTRL)
	fire = live and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT); var held := live and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if not aim_toggle: aim = held
	elif held and not _held: aim = not aim
	_held = held
	if Input.is_physical_key_pressed(KEY_SPACE): jump()

func jump() -> void:
	if is_on_floor() and not crouch: velocity.y = JUMP

func _physics_process(delta: float) -> void:
	if controls: _read_keys()
	var aiming := aim and arms.can_aim()
	var running := run and wish.y > 0.1 and not aiming and not crouch and not (fire and arms.item and arms.item.shoots) and not arms.is_busy()
	var top := AIM if aiming else CROUCH if crouch else RUN if running else WALK
	var dir := Basis(Vector3.UP, _yaw) * Vector3(wish.x, 0, -wish.y).limit_length(1.0)
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(dir * top, (26.0 if is_on_floor() else 6.0) * delta)
	var fall := velocity.y
	velocity = Vector3(flat.x, velocity.y - 9.8 * delta, flat.z)
	var air := not is_on_floor()
	move_and_slide()
	if air and is_on_floor() and fall < -1.0: _dip = minf(-fall * 0.012, 0.09); _step()

	_eye = lerpf(_eye, CROUCH_EYE if crouch else STAND_EYE, 1.0 - exp(-11.0 * delta))
	var cap: CapsuleShape3D = body.shape; cap.height = _eye + 0.12; body.position.y = cap.height / 2.0
	_dip = lerpf(_dip, 0.0, 1.0 - exp(-9.0 * delta)); _recoil = _recoil.lerp(Vector2.ZERO, 1.0 - exp(-7.0 * delta))
	rotation.y = _yaw + _recoil.y; cam.rotation.x = clampf(_pitch + _recoil.x, -1.5, 1.5)
	cam.position.y = _eye - _dip
	cam.fov = lerpf(hip_fov, aim_fov, arms.aim_amount())

	arms.aiming = aiming; arms.running = running and speed() > WALK
	arms.trigger = 1.0 if fire else 0.0
	arms.walk_speed = speed() if is_on_floor() else 0.0
	arms.blocked = _wall_ahead()
	if arms.steps != _steps:
		_steps = arms.steps
		if speed() > 0.8 and is_on_floor(): _step()
	shooter.step(delta, fire and not arms.running)

func _step() -> void:
	_feet.stream = _sounds[_steps % 2]; _feet.pitch_scale = randf_range(0.92, 1.08); _feet.play()

## 0..1: how far a wall pushes the gun back.
func _wall_ahead() -> float:
	if arms.item == null: return 0.0
	var reach := arms.item.length_ahead()
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * reach); q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return clampf((reach - cam.global_position.distance_to(hit.position)) / 0.35, 0.0, 1.0) if hit else 0.0
