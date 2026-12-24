extends CharacterBody3D

@export_group("Movement")
@export var walk_speed: float = 6.0
@export var sprint_speed: float = 10.0
@export var acceleration: float = 20.0
@export var deceleration: float = 25.0
@export var jump_velocity: float = 5.5

@export_group("Mouse")
@export var mouse_sensitivity: float = 0.002
@export var min_pitch: float = -85.0
@export var max_pitch: float = 85.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var pitch: float = 0.0
var remote_position: Vector3
var remote_yaw: float = 0.0
var remote_pitch: float = 0.0


func _ready() -> void:
	camera.current = is_multiplayer_authority()
	if is_multiplayer_authority():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	remote_position = global_position
	remote_yaw = rotation.y
	remote_pitch = head.rotation.x


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return

	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		pitch -= event.relative.y * mouse_sensitivity
		pitch = clampf(pitch, deg_to_rad(min_pitch), deg_to_rad(max_pitch))
		head.rotation.x = pitch

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		global_position = global_position.lerp(remote_position, minf(1.0, delta * 14.0))
		rotation.y = lerp_angle(rotation.y, remote_yaw, minf(1.0, delta * 14.0))
		head.rotation.x = lerp_angle(head.rotation.x, remote_pitch, minf(1.0, delta * 14.0))
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("left", "right", "forward", "backward")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var current_speed := sprint_speed if Input.is_action_pressed("run") else walk_speed
	var target_velocity := direction * current_speed
	var rate := acceleration if direction else deceleration

	velocity.x = move_toward(velocity.x, target_velocity.x, rate * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, rate * delta)
	move_and_slide()

	# Send transforms through the always-present autoload, not this dynamic player node.
	NetworkManager.sync_player_transform.rpc(
		multiplayer.get_unique_id(),
		global_position,
		rotation.y,
		head.rotation.x
	)


func apply_remote_transform(position: Vector3, yaw: float, player_pitch: float) -> void:
	if is_multiplayer_authority():
		return
	remote_position = position
	remote_yaw = yaw
	remote_pitch = player_pitch
