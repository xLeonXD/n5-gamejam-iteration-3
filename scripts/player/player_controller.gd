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
@export var network_update_rate: float = 1.0 / 30.0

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
@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var look_pitch: float = 0.0
var network_timer: float = 0.0
const REMOTE_INTERPOLATION_DELAY: float = 0.1
const MAX_REMOTE_EXTRAPOLATION: float = 0.05
var remote_snapshots: Array[Dictionary] = []
var current_health: int = 100
var is_dead: bool = false
var death_screen: Control
var death_message: Label
var computer_open: bool = false
var computer_screen: Control


func _ready() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)
	_update_health_hud()

	var is_local_player: bool = is_multiplayer_authority()
	camera.current = is_local_player
	weapon_holder.visible = is_local_player
	world_weapon_holder.visible = not is_local_player
	ammo_hud.visible = is_local_player
	_set_dead_visuals(false)

	if is_local_player:
		_build_death_screen()
		_build_computer_screen()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	if is_multiplayer_authority() or remote_snapshots.is_empty():
		return

	_update_remote_transform()


func _update_remote_transform() -> void:
	var render_time: float = float(Time.get_ticks_usec()) / 1000000.0 - REMOTE_INTERPOLATION_DELAY

	while remote_snapshots.size() > 2 and float(remote_snapshots[1]["time"]) <= render_time:
		remote_snapshots.pop_front()

	if remote_snapshots.size() == 1:
		_apply_remote_snapshot(remote_snapshots[0])
		return

	var older: Dictionary = remote_snapshots[0]
	var newer: Dictionary = remote_snapshots[1]
	var older_time: float = float(older["time"])
	var newer_time: float = float(newer["time"])
	var sample_duration: float = maxf(newer_time - older_time, 0.0001)
	var older_position: Vector3 = older["position"]
	var newer_position: Vector3 = newer["position"]
	var older_yaw: float = float(older["yaw"])
	var newer_yaw: float = float(newer["yaw"])
	var older_pitch: float = float(older["pitch"])
	var newer_pitch: float = float(newer["pitch"])

	if render_time <= newer_time:
		var weight: float = clampf((render_time - older_time) / sample_duration, 0.0, 1.0)
		global_position = older_position.lerp(newer_position, weight)
		rotation.y = lerp_angle(older_yaw, newer_yaw, weight)
		head.rotation.x = lerpf(older_pitch, newer_pitch, weight)
		return

	# Briefly extrapolate through small packet gaps instead of freezing in place.
	var extrapolation: float = minf(render_time - newer_time, MAX_REMOTE_EXTRAPOLATION)
	var position_velocity: Vector3 = (newer_position - older_position) / sample_duration
	var yaw_velocity: float = angle_difference(older_yaw, newer_yaw) / sample_duration
	var pitch_velocity: float = (newer_pitch - older_pitch) / sample_duration
	global_position = newer_position + position_velocity * extrapolation
	rotation.y = newer_yaw + yaw_velocity * extrapolation
	head.rotation.x = clampf(newer_pitch + pitch_velocity * extrapolation, deg_to_rad(-85.0), deg_to_rad(85.0))


func _apply_remote_snapshot(snapshot: Dictionary) -> void:
	global_position = snapshot["position"]
	rotation.y = float(snapshot["yaw"])
	head.rotation.x = float(snapshot["pitch"])


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or is_dead:
		return

	if computer_open:
		if event.is_action_pressed("ui_cancel"):
			_close_computer()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			inventory.select_slot(event.keycode - KEY_1)
		elif event.keycode == KEY_E:
			_request_pickup()
		elif event.keycode == KEY_G:
			_request_drop()
		elif event.keycode == KEY_F:
			_try_open_computer()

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


func _try_open_computer() -> void:
	var ray_start: Vector3 = camera.global_position
	var ray_end: Vector3 = ray_start - camera.global_basis.z * 5.0
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_start, ray_end)
	query.collide_with_areas = true
	query.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return

	var target: Area3D = hit.get("collider") as Area3D
	if target != null and target.is_in_group("computer_interactable"):
		_open_computer()


func _build_computer_screen() -> void:
	computer_screen = Control.new()
	computer_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	computer_screen.visible = false
	computer_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	ammo_hud.add_child(computer_screen)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.005, 0.01, 0.02, 0.88)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	computer_screen.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	computer_screen.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620.0, 400.0)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)

	var heading := Label.new()
	heading.text = "WORKSTATION"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 28)
	content.add_child(heading)

	var divider := HSeparator.new()
	content.add_child(divider)

	var desktop_text := Label.new()
	desktop_text.text = "DESKTOP TERMINAL\n\nSystem online. No applications available yet."
	desktop_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desktop_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desktop_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desktop_text.add_theme_font_size_override("font_size", 20)
	content.add_child(desktop_text)

	var close_button := Button.new()
	close_button.text = "CLOSE"
	close_button.custom_minimum_size = Vector2(140.0, 42.0)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(_close_computer)
	content.add_child(close_button)


func _open_computer() -> void:
	computer_open = true
	velocity = Vector3.ZERO
	computer_screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_computer() -> void:
	computer_open = false
	computer_screen.visible = false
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
	if not is_multiplayer_authority() or is_dead or computer_open:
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


func apply_damage(amount: float, attacker_id: int = 0) -> void:
	if not multiplayer.is_server() or is_dead or amount <= 0.0:
		return

	current_health = maxi(current_health - int(ceil(amount)), 0)
	is_dead = current_health <= 0
	_update_health_hud()
	health_changed.emit(current_health, max_health)
	_set_dead_visuals(is_dead)

	if is_dead:
		GameManager.record_player_death(get_multiplayer_authority(), attacker_id)
		_show_death_screen(attacker_id)

	_sync_health.rpc(current_health, attacker_id)


func _update_health_hud() -> void:
	if not is_instance_valid(health_bar) or not is_instance_valid(health_label):
		return

	health_bar.max_value = max_health
	health_bar.value = current_health
	health_label.text = "HEALTH  %d / %d" % [current_health, max_health]


@rpc("any_peer", "call_remote", "reliable")
func _sync_health(new_health: int, attacker_id: int = 0) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return

	current_health = clampi(new_health, 0, max_health)
	is_dead = current_health <= 0
	_update_health_hud()
	health_changed.emit(current_health, max_health)
	_set_dead_visuals(is_dead)
	if is_dead:
		_show_death_screen(attacker_id)


func _build_death_screen() -> void:
	death_screen = Control.new()
	death_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_screen.visible = false
	death_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	ammo_hud.add_child(death_screen)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.0, 0.0, 0.0, 0.72)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	death_screen.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_screen.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360.0, 190.0)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)

	death_message = Label.new()
	death_message.text = "YOU DIED"
	death_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_message.add_theme_font_size_override("font_size", 30)
	death_message.add_theme_color_override("font_color", Color(1.0, 0.45, 0.25))
	content.add_child(death_message)

	var respawn_button := Button.new()
	respawn_button.text = "RESPAWN"
	respawn_button.custom_minimum_size = Vector2(180.0, 44.0)
	respawn_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	respawn_button.pressed.connect(_request_respawn)
	content.add_child(respawn_button)


func _set_dead_visuals(dead: bool) -> void:
	body_mesh.visible = not dead
	world_weapon_holder.visible = not dead and not is_multiplayer_authority()
	weapon_holder.visible = not dead and is_multiplayer_authority()
	collision_shape.set_deferred("disabled", dead)


func _show_death_screen(attacker_id: int) -> void:
	if not is_multiplayer_authority() or death_screen == null:
		return

	if attacker_id > 0 and attacker_id != get_multiplayer_authority():
		death_message.text = "YOU DIED\nKilled by %s" % GameManager.get_player_display_name(attacker_id)
	else:
		death_message.text = "YOU DIED"

	death_screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _request_respawn() -> void:
	if not is_dead:
		return

	if multiplayer.is_server():
		_server_respawn()
	else:
		request_respawn.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func request_respawn() -> void:
	if not multiplayer.is_server():
		return

	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != get_multiplayer_authority():
		return
	_server_respawn()


func _server_respawn() -> void:
	if not multiplayer.is_server() or not is_dead:
		return

	var arena: Node = get_tree().current_scene
	if arena == null or not arena.has_method("get_player_spawn_position"):
		return

	var spawn_position: Vector3 = arena.call("get_player_spawn_position", get_multiplayer_authority())
	_sync_respawn.rpc(spawn_position)


@rpc("any_peer", "call_local", "reliable")
func _sync_respawn(spawn_position: Vector3) -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return

	global_position = spawn_position
	velocity = Vector3.ZERO
	current_health = max_health
	is_dead = false
	remote_snapshots.clear()
	_set_dead_visuals(false)
	_update_health_hud()
	health_changed.emit(current_health, max_health)

	if is_multiplayer_authority():
		if death_screen != null:
			death_screen.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


@rpc("any_peer", "call_remote", "unreliable_ordered")
func sync_state(remote_position: Vector3, yaw: float, pitch: float) -> void:
	var sender_id: int = multiplayer.get_remote_sender_id()

	if multiplayer.is_server():
		# Only accept movement from the peer that owns this player.
		if sender_id != get_multiplayer_authority():
			return

		_store_remote_snapshot(remote_position, yaw, pitch)
		# Clients only send to the server; relay the validated state to everyone.
		sync_state.rpc(remote_position, yaw, pitch)
		return

	# All client replicas receive movement updates from the server.
	if sender_id != 1 or is_multiplayer_authority():
		return

	_store_remote_snapshot(remote_position, yaw, pitch)


func _store_remote_snapshot(remote_position: Vector3, yaw: float, pitch: float) -> void:
	var received_at: float = float(Time.get_ticks_usec()) / 1000000.0
	remote_snapshots.append({
		"time": received_at,
		"position": remote_position,
		"yaw": yaw,
		"pitch": pitch
	})

	while remote_snapshots.size() > 8:
		remote_snapshots.pop_front()
	look_pitch = pitch
