class_name Player
extends CharacterBody3D
## First-person movement, look, aiming, recoil, leaning and health.

const WALK := 3.2
const RUN := 5.6
const AIM := 1.7
const CROUCH := 1.6
const JUMP := 3.8
const STAND_EYE := 1.65
const CROUCH_EYE := 1.05
const SENS := 0.0022                             ## radians per mouse count at sensitivity 1

const LAYER := 4                                 ## physics: 1 world, 2 enemies, 4 player, 8 bodies on the ground

signal hurt(from: Vector3)
signal died

@export var hip_fov := 60.0
@export var aim_fov := 42.0
var sensitivity := 1.0
var invert_y := false
var pad_sens := 1.0
var aim_toggle := false                          ## one press switches aiming instead of holding it
var crouch_toggle := false
var health := 100.0
var toughness := 1.0                             ## divides the damage taken
var lean := 0.0                                  ## wanted, -1 left ... 1 right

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
var _lean := 0.0
var _healed := 0.0                               # time until the health comes back
var _fall := 0.0
var light := SpotLight3D.new()
var _yaw := 0.0
var _pitch := 0.0
var _recoil := Vector2.ZERO                      # pitch, yaw that swings back
var _eye := STAND_EYE
var _dip := 0.0
var _steps := 0
var _sounds: Array = [preload("res://assets/sounds/step1.wav"), preload("res://assets/sounds/step2.wav")]
var _feet := AudioStreamPlayer.new()

func _ready() -> void:
	add_child(_feet); _feet.volume_db = -10.0; _feet.bus = "Effects"; collision_layer = LAYER; collision_mask = 3; add_to_group("player")
	light.spot_range = 28.0; light.spot_angle = 24.0; light.spot_angle_attenuation = 0.7; light.light_energy = 7.0; light.light_color = Color(0.93, 0.97, 1.0); light.light_cull_mask = 0xFFFFFFFD; light.shadow_enabled = true; light.position = Vector3(0.12, -0.12, -0.25); light.hide(); cam.add_child(light)

## Start of a stage.
func place(at: Vector3, yaw: float) -> void:
	position = at; velocity = Vector3.ZERO; _yaw = yaw; _pitch = 0.0; _recoil = Vector2.ZERO; rotation.y = yaw; health = 100.0; _fall = 0.0; _lean = 0.0; crouch = false; aim = false; light.hide(); cam.rotation = Vector3.ZERO; reset_physics_interpolation()

func alive() -> bool: return health > 0.0

func eye() -> Vector3: return cam.global_position

func wound(amount: float, from: Vector3) -> void:
	if health <= 0.0: return
	health = maxf(health - amount / toughness, 0.0); _healed = 5.0; _recoil += Vector2(randf_range(0.01, 0.025), randf_range(-0.02, 0.02)); hurt.emit(from)
	if health <= 0.0: fire = false; aim = false; died.emit()

func toggle_light() -> void: light.visible = not light.visible

func speed() -> float: return Vector2(velocity.x, velocity.z).length()

func look(relative: Vector2) -> void:
	var k := SENS * sensitivity * lerpf(1.0, 0.55, arms.aim_amount())
	_yaw -= relative.x * k; _pitch = clampf(_pitch - relative.y * k * (-1.0 if invert_y else 1.0), -1.45, 1.45); arms.add_look(relative)

func add_recoil(strength: float) -> void:
	var up := deg_to_rad(0.85) * strength * (0.75 if crouch else 1.0); var side := deg_to_rad(randf_range(-0.35, 0.35)) * strength
	_recoil += Vector2(up * 0.7, side * 0.7); _pitch = minf(_pitch + up * 0.3, 1.45); _yaw += side * 0.3

func _read_keys(delta: float) -> void:
	wish = Input.get_vector("left", "right", "backward", "forward", 0.15); run = Input.is_action_pressed("sprint"); fire = Input.is_action_pressed("fire")
	if not aim_toggle: aim = Input.is_action_pressed("aim")
	elif Input.is_action_just_pressed("aim"): aim = not aim
	if not crouch_toggle: crouch = Input.is_action_pressed("crouch")
	elif Input.is_action_just_pressed("crouch"): crouch = not crouch
	lean = Input.get_axis("lean_left", "lean_right")
	if Input.is_action_pressed("jump"): jump()
	var stick := Vector2(Input.get_joy_axis(Keys.pad_id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(Keys.pad_id, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.14: look(stick.normalized() * pow(inverse_lerp(0.14, 1.0, minf(stick.length(), 1.0)), 1.7) * 1350.0 * pad_sens / maxf(sensitivity, 0.05) * delta)

func jump() -> void:
	if is_on_floor() and not crouch: velocity.y = JUMP

func _physics_process(delta: float) -> void:
	if health <= 0.0: _lie(delta); return
	if controls: _read_keys(delta)
	_healed -= delta
	if _healed <= 0.0: health = minf(health + 14.0 * delta, 100.0)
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
	_lean = lerpf(_lean, _side_room(lean if not running else 0.0), 1.0 - exp(-9.0 * delta))
	cam.position = Vector3(0.42 * _lean, _eye - _dip - 0.07 * absf(_lean), 0); cam.rotation.z = -0.20 * _lean
	cam.fov = lerpf(hip_fov, aim_fov, arms.aim_amount())

	arms.aiming = aiming; arms.running = running and speed() > WALK
	arms.trigger = 1.0 if fire else 0.0
	arms.walk_speed = speed() if is_on_floor() else 0.0
	arms.blocked = _wall_ahead()
	if arms.steps != _steps:
		_steps = arms.steps
		if speed() > 0.8 and is_on_floor(): _step()
	shooter.step(delta, fire and not arms.running)

## Dead: the view sinks to the ground.
func _lie(delta: float) -> void:
	_fall = move_toward(_fall, 1.0, delta * 1.3); var w := _fall * _fall * (3.0 - 2.0 * _fall)
	velocity = Vector3(0, velocity.y - 9.8 * delta, 0); move_and_slide(); cam.position.y = lerpf(cam.position.y, 0.22, w); cam.rotation.z = lerpf(cam.rotation.z, 1.15, w)
	arms.trigger = 0.0; arms.aiming = false; arms.walk_speed = 0.0; shooter.step(delta, false)

## How far a lean can go before the head touches a wall.
func _side_room(want: float) -> float:
	if absf(want) < 0.05: return 0.0
	var from := global_position + Vector3(0, _eye, 0); var side := global_basis.x * signf(want)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + side * 0.68, 1))
	return want * (clampf((from.distance_to(hit.position) - 0.26) / 0.42, 0.0, 1.0) if hit else 1.0)

signal stepped(loud: float)                      ## a footstep that others can hear within this many metres

func _step() -> void:
	stepped.emit(0.0 if crouch else 9.0 if arms.running else 3.5)
	_feet.stream = _sounds[_steps % 2]; _feet.pitch_scale = randf_range(0.92, 1.08); _feet.play()

## 0..1: how far a wall pushes the gun back.
func _wall_ahead() -> float:
	if arms.item == null: return 0.0
	var reach := arms.item.length_ahead()
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * reach, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return clampf((reach - cam.global_position.distance_to(hit.position)) / 0.35, 0.0, 1.0) if hit else 0.0
