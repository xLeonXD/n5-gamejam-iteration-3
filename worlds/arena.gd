extends Node3D
class_name ArenaController

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const DROPPED_WEAPON_SCENE: PackedScene = preload("res://scenes/weapons/dropped_weapon.tscn")
const ANGRY_ORANGE_SCENE: PackedScene = preload("res://scenes/enemies/angry_orange.tscn")
const ENEMY_RESPAWN_DELAY: float = 5.0
const PICKUP_RANGE: float = 4.0

var next_dropped_weapon_id: int = 1


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

	if multiplayer.is_server():
		for child in get_children():
			var enemy := child as AngryOrangeEnemy
			if enemy != null:
				_register_angry_orange(enemy)
		spawn_player(multiplayer.get_unique_id())
		if NetworkManager.sandbox_mode:
			call_deferred("_spawn_sandbox_weapons")
	else:
		request_spawn.rpc_id(1)


func _register_angry_orange(enemy: AngryOrangeEnemy) -> void:
	if not enemy.died.is_connected(_on_angry_orange_died):
		enemy.died.connect(_on_angry_orange_died.bind(enemy.name, enemy.global_position))


func _on_angry_orange_died(enemy_name: String, spawn_position: Vector3) -> void:
	if not multiplayer.is_server():
		return
	await get_tree().create_timer(ENEMY_RESPAWN_DELAY).timeout
	respawn_angry_orange.rpc(enemy_name, spawn_position)


@rpc("authority", "call_local", "reliable")
func respawn_angry_orange(enemy_name: String, spawn_position: Vector3) -> void:
	if has_node(enemy_name):
		return
	var enemy := ANGRY_ORANGE_SCENE.instantiate() as AngryOrangeEnemy
	if enemy == null:
		return
	enemy.name = enemy_name
	add_child(enemy)
	enemy.global_position = spawn_position
	if multiplayer.is_server():
		_register_angry_orange(enemy)


@rpc("any_peer", "reliable")
func request_spawn() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	spawn_player.rpc(1)
	spawn_player.rpc(peer_id)


@rpc("authority", "call_local", "reliable")
func spawn_player(peer_id: int) -> void:
	var player_name: String = str(peer_id)
	if has_node(player_name):
		return

	var player: PlayerController = PLAYER_SCENE.instantiate()
	player.name = player_name
	player.set_multiplayer_authority(peer_id)
	add_child(player)
	if multiplayer.is_server():
		GameManager.register_player(peer_id)

	player.global_position = get_player_spawn_position(peer_id)

	# A joining client requests snapshots only after its player nodes exist.
	if not multiplayer.is_server() and peer_id == multiplayer.get_unique_id():
		call_deferred("_request_existing_player_states")


func _request_existing_player_states() -> void:
	if not multiplayer.is_server():
		_request_existing_player_states_from_server.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_existing_player_states_from_server() -> void:
	if not multiplayer.is_server():
		return

	var joining_peer_id: int = multiplayer.get_remote_sender_id()
	if joining_peer_id <= 1:
		return

	for child in get_children():
		var player: PlayerController = child as PlayerController
		if player == null:
			continue
		player.inventory.send_state_to_peer(joining_peer_id)


func get_player_spawn_position(peer_id: int) -> Vector3:
	if NetworkManager.sandbox_mode:
		return Vector3(0.0, 1.0, 2.5)

	var spawn_path: NodePath
	if peer_id == 1:
		spawn_path = NodePath("WorldTerrain/StaticBody3D/Player1SpawnPoint")
	else:
		spawn_path = NodePath("WorldTerrain/WholeBase2/Player2SpawnPoint")

	var spawn_point: Marker3D = get_node_or_null(spawn_path) as Marker3D
	if spawn_point == null:
		push_error("Player spawn point not found: %s" % spawn_path)
		return Vector3.ZERO
	return spawn_point.global_position


func _spawn_sandbox_weapons() -> void:
	var player: PlayerController = get_node_or_null("1") as PlayerController
	if player == null:
		return

	var weapon_ids: Array[StringName] = [
		&"g34",
		&"pistollo_77",
		&"franchi_spas_12",
		&"ks_23",
		&"sniper_hera_h6",
		&"melee_knife",
		&"melee_karambit",
		&"melee_hatchet"
	]
	var positions: Array[Vector3] = [
		Vector3(-7.0, 0.25, 0.0),
		Vector3(-5.0, 0.25, 0.0),
		Vector3(-3.0, 0.25, 0.0),
		Vector3(-1.0, 0.25, 0.0),
		Vector3(1.0, 0.25, 0.0),
		Vector3(3.0, 0.25, 0.0),
		Vector3(5.0, 0.25, 0.0),
		Vector3(7.0, 0.25, 0.0)
	]

	for index in range(weapon_ids.size()):
		var weapon: WeaponData = player.inventory.get_weapon_data(weapon_ids[index])
		if weapon == null:
			push_warning("Sandbox weapon template not found: %s" % weapon_ids[index])
			continue

		var pickup_id: String = "sandbox_%s" % weapon_ids[index]
		spawn_dropped_weapon(
			pickup_id,
			weapon.weapon_id,
			StringName(pickup_id),
			positions[index],
			weapon.magazine_size,
			weapon.starting_reserve_ammo
		)


@rpc("any_peer", "call_remote", "reliable")
func request_pickup(pickup_id: String) -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()
	if peer_id == 0:
		peer_id = multiplayer.get_unique_id()

	var player: PlayerController = get_node_or_null(str(peer_id)) as PlayerController
	var pickup: DroppedWeapon = get_node_or_null("DroppedWeapons/" + pickup_id) as DroppedWeapon
	if player == null or pickup == null:
		return
	var pickup_target: Vector3 = pickup.get_pickup_target_position()
	if player.is_dead or player.camera.global_position.distance_to(pickup_target) > PICKUP_RANGE:
		return
	if player.inventory.get_first_empty_slot() == -1:
		return

	var ray_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		player.camera.global_position,
		pickup_target
	)
	ray_query.collide_with_areas = true
	ray_query.exclude = [player.get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray_query)
	if hit.is_empty() or hit.get("collider") != pickup:
		return

	var weapon_id: StringName = pickup.weapon_data.weapon_id
	var instance_id: StringName = pickup.weapon_instance_id
	if peer_id == 1:
		var slot_index: int = player.inventory.add_weapon(pickup.weapon_data, instance_id)
		if slot_index != -1:
			player.get_node("WeaponController").set_ammo_for_weapon(
				player.inventory.slots[slot_index],
				pickup.magazine_ammo,
				pickup.reserve_ammo
			)
	else:
		player.inventory.confirm_pickup.rpc_id(
			peer_id,
			weapon_id,
			instance_id,
			pickup.magazine_ammo,
			pickup.reserve_ammo
		)

	remove_dropped_weapon.rpc(pickup_id)


@rpc("any_peer", "call_remote", "reliable")
func request_drop(slot_index: int, magazine: int, reserve: int) -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()
	if peer_id == 0:
		peer_id = multiplayer.get_unique_id()

	var player: PlayerController = get_node_or_null(str(peer_id)) as PlayerController
	if player == null or player.is_dead:
		return
	if slot_index < 0 or slot_index >= PlayerInventory.SLOT_COUNT:
		return

	var weapon: WeaponData = player.inventory.slots[slot_index]
	if weapon == null:
		return

	if peer_id == 1:
		player.inventory.remove_weapon(slot_index)
	else:
		player.inventory.confirm_drop.rpc_id(peer_id, slot_index)

	var pickup_id: String = "dropped_%d" % next_dropped_weapon_id
	next_dropped_weapon_id += 1
	var drop_position: Vector3 = player.global_position - player.global_basis.z * 1.2 + Vector3.DOWN * 0.35
	spawn_dropped_weapon.rpc(
		pickup_id,
		weapon.weapon_id,
		weapon.instance_id,
		drop_position,
		clampi(magazine, 0, weapon.magazine_size),
		maxi(reserve, 0)
	)


func spawn_shop_weapon(weapon_id: StringName, instance_id: StringName) -> void:
	if not multiplayer.is_server():
		return

	var weapon: WeaponData = _find_weapon_data(weapon_id)
	var container: Node3D = get_node_or_null("DroppedWeapons") as Node3D
	if weapon == null or container == null:
		return

	var pickup_id: String = "shop_%d" % next_dropped_weapon_id
	next_dropped_weapon_id += 1
	var drop_position: Vector3 = Vector3(1.7, 0.25, -5.2)
	spawn_dropped_weapon.rpc(
		pickup_id,
		weapon.weapon_id,
		instance_id,
		drop_position,
		weapon.magazine_size,
		weapon.starting_reserve_ammo
	)


@rpc("authority", "call_local", "reliable")
func spawn_dropped_weapon(
	pickup_id: String,
	weapon_id: StringName,
	instance_id: StringName,
	world_position: Vector3,
	magazine: int,
	reserve: int
) -> void:
	var container: Node3D = get_node_or_null("DroppedWeapons") as Node3D
	if container == null or container.has_node(pickup_id):
		return

	var weapon_data: WeaponData = _find_weapon_data(weapon_id)
	if weapon_data == null:
		push_warning("Could not resolve dropped weapon: %s" % weapon_id)
		return

	var dropped_weapon: DroppedWeapon = DROPPED_WEAPON_SCENE.instantiate() as DroppedWeapon
	if dropped_weapon == null:
		return

	dropped_weapon.name = pickup_id
	container.add_child(dropped_weapon)
	dropped_weapon.global_position = world_position
	dropped_weapon.setup(weapon_data, instance_id, magazine, reserve)


@rpc("authority", "call_local", "reliable")
func remove_dropped_weapon(pickup_id: String) -> void:
	var pickup: Node = get_node_or_null("DroppedWeapons/" + pickup_id)
	if pickup != null:
		pickup.queue_free()


func _find_weapon_data(weapon_id: StringName) -> WeaponData:
	for child in get_children():
		var player: PlayerController = child as PlayerController
		if player == null:
			continue

		var weapon: WeaponData = player.inventory.get_weapon_data(weapon_id)
		if weapon != null:
			return weapon

	return null


func _on_peer_disconnected(peer_id: int) -> void:
	if multiplayer.is_server():
		GameManager.unregister_player(peer_id)

	var player := get_node_or_null(str(peer_id))
	if player:
		player.queue_free()
