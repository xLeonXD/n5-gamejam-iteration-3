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

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var weapon_holder: Node3D = $Head/Camera3D/WeaponHolder
@onready var world_weapon_holder: Node3D = $Head/WorldWeaponHolder
@onready var inventory: PlayerInventory = $Inventory
@onready var ammo_hud: CanvasLayer = $AmmoHUD
@onready var health_bar: ProgressBar = $AmmoHUD/HealthBar
@onready var health_label: Label = $AmmoHUD/HealthLabel

var look_pitch: float = 0.0
var network_timer: float = 0.0
var current_health: int = 100
var is_dead: bool = false


func _ready() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)
	_update_health_hud()

	var is_local_player: bool = is_multiplayer_authority()
	camera.current = is_local_player
	weapon_holder.visible = is_local_player
	world_weapon_holder.visible = not is_local_player
	ammo_hud.visible = is_local_player

	if is_local_player:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or is_dead:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			inventory.select_slot(event.keycode - KEY_1)
		elif event.keycode == KEY_E:
			_request_pickup()
		elif event.keycode == KEY_G:
			_request_drop()

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		look_pitch = clampf(
			look_pitch - event.relative.y * mouse_sensitivity,
			deg_to_rad(-85.0),
			deg_to_rad(85.0)
		)
		head.rotation.x = look_pitch

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _request_pickup() -> void:
	var from: Vector3 = camera.global_position
	var to: Vector3 = from - camera.global_basis.z * 3.5
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.exclude = [get_rid()]

	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return

	var dropped_weapon: DroppedWeapon = hit.get("collider") as DroppedWeapon
	if dropped_weapon == null:
		return

	var arena: Node = get_tree().current_scene
	if arena == null:
		return

	if multiplayer.is_server():
		arena.call("request_pickup", dropped_weapon.name)
	else:
		arena.rpc_id(1, "request_pickup", dropped_weapon.name)


func _request_drop() -> void:
	var arena: Node = get_tree().current_scene
	if arena == null:
		return

	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null:
		return

	var ammo: Vector2i = $WeaponController.get_ammo_for_weapon(weapon)
	if multiplayer.is_server():
		arena.call("request_drop", inventory.active_slot, ammo.x, ammo.y)
	else:
		arena.rpc_id(1, "request_drop", inventory.active_slot, ammo.x, ammo.y)


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority() or is_dead:
		return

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


func apply_damage(amount: float) -> void:
	if not multiplayer.is_server() or is_dead or amount <= 0.0:
		return

	current_health = maxi(current_health - int(ceil(amount)), 0)
	is_dead = current_health <= 0
	_update_health_hud()
	health_changed.emit(current_health, max_health)
	_sync_health.rpc(current_health)


func _update_health_hud() -> void:
	if not is_instance_valid(health_bar) or not is_instance_valid(health_label):
		return

	health_bar.max_value = max_health
	health_bar.value = current_health
	health_label.text = "HEALTH  %d / %d" % [current_health, max_health]


@rpc("any_peer", "call_remote", "reliable")
func _sync_health(new_health: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return

	current_health = clampi(new_health, 0, max_health)
	is_dead = current_health <= 0
	_update_health_hud()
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
