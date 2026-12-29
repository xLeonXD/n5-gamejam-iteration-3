extends CharacterBody3D
class_name AngryOrangeEnemy

signal health_changed(current_health: float, maximum_health: float)
signal died

@export_group("Health")
@export_range(1.0, 5000.0, 1.0) var max_health: float = 100.0

@export_group("Movement")
@export_range(0.1, 20.0, 0.1) var move_speed: float = 3.5
@export_range(0.1, 50.0, 0.1) var acceleration: float = 12.0
@export_range(0.1, 10.0, 0.1) var hover_height: float = 0.9
@export_range(0.0, 2.0, 0.05) var hover_amplitude: float = 0.18
@export_range(0.1, 10.0, 0.1) var hover_frequency: float = 2.0
@export_range(1.0, 100.0, 1.0) var detection_radius: float = 30.0

@export_group("Attack")
@export_range(0.1, 5.0, 0.1) var attack_range: float = 1.8
@export_range(0.0, 200.0, 1.0) var attack_damage: float = 15.0
@export_range(0.1, 10.0, 0.1) var attack_cooldown: float = 1.2

@export_group("Networking")
@export_range(1.0, 60.0, 1.0) var network_update_rate: float = 20.0

var current_health: float
var attack_timer: float = 0.0
var network_timer: float = 0.0
var hover_time: float = 0.0
var is_dead: bool = false
var target: PlayerController


func _ready() -> void:
	current_health = max_health
	add_to_group("enemies")
	if not multiplayer.is_server():
		set_physics_process(false)


func _physics_process(delta: float) -> void:
	if is_dead or not multiplayer.is_server():
		return

	hover_time += delta * hover_frequency
	attack_timer = maxf(attack_timer - delta, 0.0)
	target = _find_target()

	if target == null:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
	else:
		var to_target: Vector3 = target.global_position - global_position
		var flat_direction := Vector3(to_target.x, 0.0, to_target.z)
		var distance := flat_direction.length()

		if distance > attack_range:
			var direction := flat_direction.normalized()
			velocity.x = move_toward(velocity.x, direction.x * move_speed, acceleration * delta)
			velocity.z = move_toward(velocity.z, direction.z * move_speed, acceleration * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
			velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
			if attack_timer <= 0.0 and not target.is_dead:
				target.apply_damage(attack_damage, 0)
				attack_timer = attack_cooldown

	var desired_y := hover_height + sin(hover_time) * hover_amplitude
	velocity.y = (desired_y - global_position.y) * acceleration
	move_and_slide()

	if target != null:
		var look_target := target.global_position
		look_target.y = global_position.y
		if global_position.distance_squared_to(look_target) > 0.01:
			look_at(look_target, Vector3.UP)

	network_timer += delta
	if network_timer >= 1.0 / network_update_rate:
		network_timer = 0.0
		sync_transform.rpc(global_position, rotation)


func _find_target() -> PlayerController:
	var closest: PlayerController
	var closest_distance := detection_radius

	for node in get_parent().get_children():
		var candidate := node as PlayerController
		if candidate == null or candidate.is_dead:
			continue
		var distance := global_position.distance_to(candidate.global_position)
		if distance < closest_distance:
			closest = candidate
			closest_distance = distance

	return closest


func take_damage(amount: float, attacker_id: int = 0) -> void:
	if not multiplayer.is_server() or is_dead or amount <= 0.0:
		return

	current_health = maxf(current_health - amount, 0.0)
	health_changed.emit(current_health, max_health)
	if current_health <= 0.0:
		if attacker_id > 0:
			GameManager.add_orange_juice(attacker_id, 50)
		die.rpc()


@rpc("authority", "call_local", "reliable")
func die() -> void:
	if is_dead:
		return
	is_dead = true
	died.emit()
	queue_free()


@rpc("authority", "call_remote", "unreliable_ordered")
func sync_transform(new_position: Vector3, new_rotation: Vector3) -> void:
	if multiplayer.is_server():
		return
	global_position = new_position
	rotation = new_rotation
