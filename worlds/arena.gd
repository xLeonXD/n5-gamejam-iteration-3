extends Node3D
class_name ArenaController

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const DROPPED_WEAPON_SCENE: PackedScene = preload("res://scenes/weapons/dropped_weapon.tscn")
const ANGRY_ORANGE_SCENE: PackedScene = preload("res://scenes/enemies/angry_orange.tscn")
const ENEMY_RESPAWN_DELAY: float = 5.0
const ENEMIES_PER_CIRCLE_BASE: int = 2
const ENEMY_SPAWN_MIN_RADIUS: float = 28.0
const ENEMY_SPAWN_MAX_RADIUS: float = 42.0
const MIN_ENEMY_SPAWN_DISTANCE: float = 20.0
const ENEMY_SPAWN_ATTEMPTS: int = 40
const CIRCLE_BASE_PATHS: Array[NodePath] = [
	NodePath("WorldTerrain/CircleBase"),
	NodePath("WorldTerrain/CircleBase2"),
	NodePath("WorldTerrain/CircleBase3")
]
const PICKUP_RANGE: float = 4.0

var next_dropped_weapon_id: int = 1
const MATCH_DURATION: float = 600.0

var match_time_left: float = MATCH_DURATION
var match_update_timer: float = 0.0
var match_ended: bool = false
var background_music: AudioStreamPlayer


func _process(delta: float) -> void:
	if not multiplayer.is_server() or match_ended:
		return

	match_time_left = maxf(match_time_left - delta, 0.0)
	match_update_timer += delta
	if match_update_timer >= 1.0:
		match_update_timer = 0.0
		update_match_timer.rpc(int(ceil(match_time_left)))

	if match_time_left <= 0.0:
		_finish_match()


@rpc("authority", "call_local", "reliable")
func update_match_timer(seconds_left: int) -> void:
	var player: PlayerController = get_node_or_null(str(multiplayer.get_unique_id())) as PlayerController
	if player == null:
		return
	var hud: Control = player.get_node_or_null("AmmoHUD/MatchHUD") as Control
	if hud != null:
		hud.call("set_time_left", seconds_left)


func _finish_match() -> void:
	if not multiplayer.is_server() or match_ended:
		return
	match_ended = true

	var money_winners: Array[int] = _get_category_winners("money")
	var kill_winners: Array[int] = _get_category_winners("kills")
	var orange_winners: Array[int] = _get_category_winners("oranges")
	var points: Dictionary[int, int] = {}
	for player_id in GameManager.get_player_ids():
		points[player_id] = 0
	for player_id in money_winners:
		points[player_id] += 1
	for player_id in kill_winners:
		points[player_id] += 1
	for player_id in orange_winners:
		points[player_id] += 1

	var overall_winners: Array[int] = []
	for player_id in points:
		if points[player_id] >= 2:
			overall_winners.append(int(player_id))

	var results := {
		"money": _format_category_winners(money_winners),
		"kills": _format_category_winners(kill_winners),
		"oranges": _format_category_winners(orange_winners),
		"overall": _format_overall_winners(overall_winners)
	}
	finish_match.rpc(results)


func _get_category_winners(category: String) -> Array[int]:
	var winners: Array[int] = []
	var best_value: int = -1
	for player_id in GameManager.get_player_ids():
		var value: int = 0
		match category:
			"money":
				value = GameManager.get_money(player_id)
			"kills":
				value = GameManager.get_kills(player_id)
			"oranges":
				value = GameManager.get_oranges_sold(player_id)

		if value > best_value:
			best_value = value
			winners.clear()
			winners.append(player_id)
		elif value == best_value:
			winners.append(player_id)
	return winners


func _format_category_winners(winners: Array[int]) -> String:
	if winners.is_empty():
		return "No winner"
	var names: PackedStringArray = []
	for player_id in winners:
		names.append(GameManager.get_player_display_name(player_id))
	return ", ".join(names)


func _format_overall_winners(winners: Array[int]) -> String:
	if winners.is_empty():
		return "No overall winner (no player won 2 categories)"
	if winners.size() > 1:
		return "Tie: " + _format_category_winners(winners)
	return GameManager.get_player_display_name(winners[0])


@rpc("authority", "call_local", "reliable")
func finish_match(results: Dictionary) -> void:
	_play_victory_music()
	var player: PlayerController = get_node_or_null(str(multiplayer.get_unique_id())) as PlayerController
	if player == null:
		return
	var hud: Control = player.get_node_or_null("AmmoHUD/MatchHUD") as Control
	if hud != null:
		hud.call("show_results", results)


func _play_victory_music() -> void:
	var music := ResourceLoader.load("res://assets/sound/Victory Screen Music.wav") as AudioStreamWAV
	if music == null:
		push_warning("Could not load victory music.")
		return

	if background_music != null:
		background_music.stop()
		background_music.stream = music
		background_music.volume_db = -18.0
		background_music.play()
	else:
		var victory_player := AudioStreamPlayer.new()
		victory_player.name = "VictoryMusic"
		victory_player.stream = music
		victory_player.volume_db = -18.0
		add_child(victory_player)
		victory_player.play()


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_start_background_music()

	if multiplayer.is_server():
		_spawn_circle_base_angry_oranges()
		spawn_player(multiplayer.get_unique_id())
		update_match_timer.rpc(int(ceil(match_time_left)))
		if NetworkManager.sandbox_mode:
			call_deferred("_spawn_sandbox_weapons")
	else:
		request_spawn.rpc_id(1)


func _start_background_music() -> void:
	var music := ResourceLoader.load("res://assets/sound/Kill the Orange game macket 2.mp3") as AudioStreamMP3
	if music == null:
		push_warning("Could not load background music.")
		return
	music.loop = true
	background_music = AudioStreamPlayer.new()
	background_music.name = "BackgroundMusic"
	background_music.stream = music
	background_music.volume_db = -18.0
	add_child(background_music)
	background_music.play()


func _spawn_circle_base_angry_oranges() -> void:
	for base_index in range(CIRCLE_BASE_PATHS.size()):
		var circle_base: Node3D = get_node_or_null(CIRCLE_BASE_PATHS[base_index]) as Node3D
		if circle_base == null:
			push_warning("Circle base not found: %s" % CIRCLE_BASE_PATHS[base_index])
			continue

		for enemy_index in range(ENEMIES_PER_CIRCLE_BASE):
			var enemy_name: String = "AngryOrangeBase%d_%d" % [base_index + 1, enemy_index + 1]
			var spawn_position: Vector3 = _get_random_enemy_spawn_position(circle_base.global_position)
			spawn_initial_angry_orange.rpc(enemy_name, spawn_position, circle_base.global_position)


func _get_random_enemy_spawn_position(base_position: Vector3) -> Vector3:
	for attempt in range(ENEMY_SPAWN_ATTEMPTS):
		var angle: float = randf_range(0.0, TAU)
		var radius: float = sqrt(randf_range(
			ENEMY_SPAWN_MIN_RADIUS * ENEMY_SPAWN_MIN_RADIUS,
			ENEMY_SPAWN_MAX_RADIUS * ENEMY_SPAWN_MAX_RADIUS
		))
		var candidate: Vector3 = base_position + Vector3(
			cos(angle) * radius,
			-base_position.y,
			sin(angle) * radius
		)

		var too_close: bool = false
		for child in get_children():
			var other_enemy: AngryOrangeEnemy = child as AngryOrangeEnemy
			if other_enemy == null:
				continue
			if Vector2(candidate.x, candidate.z).distance_to(
				Vector2(other_enemy.global_position.x, other_enemy.global_position.z)
			) < MIN_ENEMY_SPAWN_DISTANCE:
				too_close = true
				break

		if not too_close:
			return candidate

	# If random attempts fail, place it on the opposite side of the base.
	for child in get_children():
		var other_enemy: AngryOrangeEnemy = child as AngryOrangeEnemy
		if other_enemy == null:
			continue
		var away_direction: Vector3 = Vector3(
			base_position.x - other_enemy.global_position.x,
			0.0,
			base_position.z - other_enemy.global_position.z
		).normalized()
		if away_direction.length_squared() > 0.0:
			return base_position + away_direction * ENEMY_SPAWN_MAX_RADIUS + Vector3.DOWN * base_position.y

	return base_position + Vector3(ENEMY_SPAWN_MAX_RADIUS, -base_position.y, 0.0)


@rpc("authority", "call_local", "reliable")
func spawn_initial_angry_orange(
	enemy_name: String,
	spawn_position: Vector3,
	base_position: Vector3
) -> void:
	if has_node(enemy_name):
		return
	var enemy := ANGRY_ORANGE_SCENE.instantiate() as AngryOrangeEnemy
	if enemy == null:
		return
	enemy.name = enemy_name
	add_child(enemy)
	enemy.global_position = spawn_position
	if multiplayer.is_server():
		_register_angry_orange(enemy, base_position)


func _register_angry_orange(enemy: AngryOrangeEnemy, base_position: Vector3) -> void:
	if not enemy.died.is_connected(_on_angry_orange_died):
		enemy.died.connect(_on_angry_orange_died.bind(enemy.name, base_position))


func _on_angry_orange_died(enemy_name: String, base_position: Vector3) -> void:
	if not multiplayer.is_server():
		return
	await get_tree().create_timer(ENEMY_RESPAWN_DELAY).timeout
	respawn_angry_orange.rpc(enemy_name, _get_random_enemy_spawn_position(base_position), base_position)


@rpc("authority", "call_local", "reliable")
func respawn_angry_orange(enemy_name: String, spawn_position: Vector3, base_position: Vector3) -> void:
	if has_node(enemy_name):
		return
	var enemy := ANGRY_ORANGE_SCENE.instantiate() as AngryOrangeEnemy
	if enemy == null:
		return
	enemy.name = enemy_name
	add_child(enemy)
	enemy.global_position = spawn_position
	if multiplayer.is_server():
		_register_angry_orange(enemy, base_position)


@rpc("any_peer", "reliable")
func request_spawn() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	spawn_player.rpc(1)
	spawn_player.rpc(peer_id)
	_send_angry_orange_snapshot(peer_id)


func _send_angry_orange_snapshot(peer_id: int) -> void:
	for child in get_children():
		var enemy := child as AngryOrangeEnemy
		if enemy == null:
			continue
		var base_position: Vector3 = _get_circle_base_position_for_enemy(enemy.name)
		spawn_initial_angry_orange.rpc_id(peer_id, enemy.name, enemy.global_position, base_position)


func _get_circle_base_position_for_enemy(enemy_name: String) -> Vector3:
	var base_index: int = int(enemy_name.trim_prefix("AngryOrangeBase").split("_")[0]) - 1
	if base_index < 0 or base_index >= CIRCLE_BASE_PATHS.size():
		return Vector3.ZERO
	var circle_base := get_node_or_null(CIRCLE_BASE_PATHS[base_index]) as Node3D
	return circle_base.global_position if circle_base != null else Vector3.ZERO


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

		var player_position: Vector3 = player.global_position
		var player_yaw: float = player.rotation.y
		var player_pitch: float = player.head.rotation.x

		# Remote players are represented on the server by their latest received snapshot.
		if not player.is_multiplayer_authority() and not player.remote_snapshots.is_empty():
			var latest: Dictionary = player.remote_snapshots.back()
			player_position = latest["position"]
			player_yaw = float(latest["yaw"])
			player_pitch = float(latest["pitch"])

		player.sync_initial_state.rpc_id(
			joining_peer_id,
			player_position,
			player_yaw,
			player_pitch
		)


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
	var drop_position: Vector3 = player.global_position - player.global_basis.z * 1.2 + Vector3.UP * 1.0
	spawn_dropped_weapon.rpc(
		pickup_id,
		weapon.weapon_id,
		weapon.instance_id,
		drop_position,
		clampi(magazine, 0, weapon.magazine_size),
		maxi(reserve, 0)
	)


func spawn_shop_weapon(weapon_id: StringName, instance_id: StringName, buyer_position: Vector3) -> void:
	if not multiplayer.is_server():
		return

	var weapon: WeaponData = _find_weapon_data(weapon_id)
	var container: Node3D = get_node_or_null("DroppedWeapons") as Node3D
	if weapon == null or container == null:
		return

	var nearest_shop: Node3D
	var nearest_distance: float = INF
	for interactable: Node in get_tree().get_nodes_in_group("shop_interactable"):
		if not interactable is Node3D:
			continue
		var shop_root: Node3D = (interactable as Node3D).get_parent() as Node3D
		if shop_root == null:
			continue
		var distance: float = buyer_position.distance_squared_to(shop_root.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_shop = shop_root

	if nearest_shop == null:
		return

	var drop_position: Vector3 = nearest_shop.to_global(Vector3(10.0, 2.5, 0.0))
	var pickup_id: String = "shop_%d" % next_dropped_weapon_id
	next_dropped_weapon_id += 1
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
