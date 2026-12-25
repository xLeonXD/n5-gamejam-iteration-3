extends Node

signal player_resources_changed(player_id: int)

const STARTING_MONEY: int = 250
const STARTING_ORANGE_JUICE: int = 0
const DEFAULT_ORANGE_JUICE_LIMIT: int = 100

# The server owns these dictionaries. Clients receive snapshots from the server.
var money: Dictionary[int, int] = {}
var orange_juice: Dictionary[int, int] = {}
var orange_juice_limit: Dictionary[int, int] = {}


func register_player(player_id: int) -> void:
	if not multiplayer.is_server() or money.has(player_id):
		return

	money[player_id] = STARTING_MONEY
	orange_juice[player_id] = STARTING_ORANGE_JUICE
	orange_juice_limit[player_id] = DEFAULT_ORANGE_JUICE_LIMIT
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()


func unregister_player(player_id: int) -> void:
	if not multiplayer.is_server() or not money.has(player_id):
		return

	money.erase(player_id)
	orange_juice.erase(player_id)
	orange_juice_limit.erase(player_id)
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()


func get_player_ids() -> Array[int]:
	var player_ids: Array[int] = []
	for player_id in money.keys():
		player_ids.append(int(player_id))
	player_ids.sort()
	return player_ids


func get_money(player_id: int) -> int:
	return money.get(player_id, 0)


func add_money(player_id: int, amount: int) -> void:
	if not multiplayer.is_server() or amount <= 0:
		return
	if not money.has(player_id):
		register_player(player_id)

	money[player_id] += amount
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()


func spend_money(player_id: int, amount: int) -> bool:
	if not multiplayer.is_server() or not money.has(player_id) or amount < 0 or get_money(player_id) < amount:
		return false

	money[player_id] -= amount
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()
	return true


func get_orange_juice(player_id: int) -> int:
	return orange_juice.get(player_id, 0)


func get_orange_juice_limit(player_id: int) -> int:
	return orange_juice_limit.get(player_id, DEFAULT_ORANGE_JUICE_LIMIT)


func add_orange_juice(player_id: int, amount: int) -> void:
	if not multiplayer.is_server() or amount <= 0:
		return
	if not orange_juice.has(player_id):
		register_player(player_id)

	orange_juice[player_id] = mini(
		orange_juice[player_id] + amount,
		orange_juice_limit[player_id]
	)
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()


func consume_orange_juice(player_id: int, amount: int) -> bool:
	if not multiplayer.is_server() or not orange_juice.has(player_id) or amount < 0 or get_orange_juice(player_id) < amount:
		return false

	orange_juice[player_id] -= amount
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()
	return true


func set_orange_juice_limit(player_id: int, new_limit: int) -> void:
	if not multiplayer.is_server() or new_limit < 0:
		return
	if not orange_juice.has(player_id):
		register_player(player_id)

	orange_juice_limit[player_id] = new_limit
	orange_juice[player_id] = mini(orange_juice[player_id], new_limit)
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()


func _broadcast_resource_snapshot() -> void:
	if multiplayer.is_server():
		_sync_resource_snapshot.rpc(
			money.duplicate(true),
			orange_juice.duplicate(true),
			orange_juice_limit.duplicate(true)
		)


@rpc("authority", "call_remote", "reliable")
func _sync_resource_snapshot(
	server_money: Dictionary,
	server_orange_juice: Dictionary,
	server_juice_limits: Dictionary
) -> void:
	var affected_ids: Array[int] = get_player_ids()
	for player_id in server_money.keys():
		var id: int = int(player_id)
		if not affected_ids.has(id):
			affected_ids.append(id)

	money.clear()
	orange_juice.clear()
	orange_juice_limit.clear()

	for player_id in server_money:
		money[int(player_id)] = int(server_money[player_id])
	for player_id in server_orange_juice:
		orange_juice[int(player_id)] = int(server_orange_juice[player_id])
	for player_id in server_juice_limits:
		orange_juice_limit[int(player_id)] = int(server_juice_limits[player_id])

	for player_id in affected_ids:
		player_resources_changed.emit(player_id)
