extends CharacterBody3D
class_name PlayerController

signal health_changed(current_health: int, maximum_health: int)

@export_group("Movement")
@export var walk_speed: float = 6.0
@export var sprint_speed: float = 9.0
@export var acceleration: float = 20.0
@export var deceleration: float = 25.0
@export var jump_velocity: float = 5.0
@export var mouse_sensitivity: float = 0.002
@export var gravity: float = 18.0
@export var network_update_rate: float = 0.05

@export_group("Health")
@export_range(1, 1000, 1) var max_health: int = 100

@export_group("Recoil")
@export_range(0.1, 30.0, 0.1) var recoil_recovery_speed: float = 8.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var weapon_holder: Node3D = $Head/Camera3D/WeaponHolder
@onready var world_weapon_holder: Node3D = $Head/WorldWeaponHolder
@onready var inventory: PlayerInventory = $Inventory

var look_pitch: float = 0.0
var network_timer: float = 0.0
var current_health: int = 100
var is_dead: bool = false
var recoil_offset: float = 0.0


func _ready() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)

	var is_local_player: bool = is_multiplayer_authority()
	camera.current = is_local_player
	weapon_holder.visible = is_local_player
	world_weapon_holder.visible = not is_local_player

	if is_local_player:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or is_dead:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			inventory.select_slot(event.keycode - KEY_1)

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		look_pitch = clampf(
			look_pitch - event.relative.y * mouse_sensitivity,
			deg_to_rad(-85.0),
			deg_to_rad(85.0)
		)
		head.rotation.x = clampf(look_pitch + recoil_offset, deg_to_rad(-85.0), deg_to_rad(85.0))

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority() or is_dead:
		return

	var recovery_step: float = deg_to_rad(recoil_recovery_speed) * delta
	recoil_offset = maxf(recoil_offset - recovery_step, 0.0)
	head.rotation.x = clampf(look_pitch + recoil_offset, deg_to_rad(-85.0), deg_to_rad(85.0))

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input_vector: Vector2 = Input.get_vector(
		"left",
		"right",
		"forward",
		"backward"
	)
	var move_direction: Vector3 = (transform.basis * Vector3(
		input_vector.x,
		0.0,
		input_vector.y
	)).normalized()

	var target_speed: float = sprint_speed if Input.is_action_pressed("run") else walk_speed
	var target_velocity: Vector3 = move_direction * target_speed
	var horizontal_velocity: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var rate: float = acceleration if move_direction != Vector3.ZERO else deceleration
	horizontal_velocity = horizontal_velocity.move_toward(target_velocity, rate * delta)

	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z
	move_and_slide()

	network_timer += delta
	if network_timer >= network_update_rate and not multiplayer.get_peers().is_empty():
		network_timer = 0.0
		sync_state.rpc(global_position, rotation.y, head.rotation.x)


func apply_weapon_recoil(recoil_degrees: float) -> void:
	if not is_multiplayer_authority() or is_dead:
		return

	recoil_offset += deg_to_rad(recoil_degrees)
	head.rotation.x = clampf(look_pitch + recoil_offset, deg_to_rad(-85.0), deg_to_rad(85.0))


func apply_damage(amount: float) -> void:
	if not multiplayer.is_server() or is_dead or amount <= 0.0:
		return

	current_health = maxi(current_health - int(ceil(amount)), 0)
	is_dead = current_health <= 0
	health_changed.emit(current_health, max_health)
	_sync_health.rpc(current_health)


@rpc("any_peer", "call_remote", "reliable")
func _sync_health(new_health: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return

	current_health = clampi(new_health, 0, max_health)
	is_dead = current_health <= 0
	health_changed.emit(current_health, max_health)


@rpc("any_peer", "unreliable")
func sync_state(remote_position: Vector3, yaw: float, pitch: float) -> void:
	if multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	if is_multiplayer_authority():
		return
	global_position = remote_position
	rotation.y = yaw
	head.rotation.x = pitch
	look_pitch = pitch
	recoil_offset = 0.0
