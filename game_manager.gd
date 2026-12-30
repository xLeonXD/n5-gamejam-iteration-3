extends Node

signal player_resources_changed(player_id: int)

const STARTING_MONEY: int = 75
const STARTING_ORANGE_JUICE: int = 0
const DEFAULT_ORANGE_JUICE_LIMIT: int = 100

# The server owns these dictionaries. Clients receive snapshots from the server.
var money: Dictionary[int, int] = {}
var orange_juice: Dictionary[int, int] = {}
var orange_juice_limit: Dictionary[int, int] = {}
var purchased_upgrades: Dictionary[int, Array] = {}
var orange_juice_sell_rate: Dictionary[int, int] = {}
var oranges_sold: Dictionary[int, int] = {}
var kills: Dictionary[int, int] = {}
var deaths: Dictionary[int, int] = {}
var display_names: Dictionary[int, String] = {}
var next_player_number: int = 1


func reset_session() -> void:
	money.clear()
	orange_juice.clear()
	orange_juice_limit.clear()
	purchased_upgrades.clear()
	orange_juice_sell_rate.clear()
	oranges_sold.clear()
	kills.clear()
	deaths.clear()
	display_names.clear()
	next_player_number = 1
	player_resources_changed.emit(-1)


func register_player(player_id: int) -> void:
	if not multiplayer.is_server() or money.has(player_id):
		return

	money[player_id] = STARTING_MONEY
	orange_juice[player_id] = STARTING_ORANGE_JUICE
	orange_juice_limit[player_id] = DEFAULT_ORANGE_JUICE_LIMIT
	purchased_upgrades[player_id] = []
	orange_juice_sell_rate[player_id] = 1
	oranges_sold[player_id] = 0
	kills[player_id] = 0
	deaths[player_id] = 0
	display_names[player_id] = "Player %d" % next_player_number
	next_player_number += 1
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()


func unregister_player(player_id: int) -> void:
	if not multiplayer.is_server() or not money.has(player_id):
		return

	money.erase(player_id)
	orange_juice.erase(player_id)
	orange_juice_limit.erase(player_id)
	purchased_upgrades.erase(player_id)
	orange_juice_sell_rate.erase(player_id)
	oranges_sold.erase(player_id)
	kills.erase(player_id)
	deaths.erase(player_id)
	display_names.erase(player_id)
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


func get_kills(player_id: int) -> int:
	return kills.get(player_id, 0)


func get_oranges_sold(player_id: int) -> int:
	return oranges_sold.get(player_id, 0)


func record_enemy_kill(killer_id: int) -> void:
	if not multiplayer.is_server() or not kills.has(killer_id):
		return
	kills[killer_id] += 1
	player_resources_changed.emit(killer_id)
	_broadcast_resource_snapshot()


func get_deaths(player_id: int) -> int:
	return deaths.get(player_id, 0)


func get_player_display_name(player_id: int) -> String:
	return display_names.get(player_id, "Player")


func record_player_death(victim_id: int, killer_id: int = 0) -> void:
	if not multiplayer.is_server() or not money.has(victim_id):
		return

	deaths[victim_id] = deaths.get(victim_id, 0) + 1
	var transferred_money: int = int(floor(float(money[victim_id]) * 0.5))
	money[victim_id] -= transferred_money

	if killer_id != 0 and killer_id != victim_id and money.has(killer_id):
		kills[killer_id] = kills.get(killer_id, 0) + 1
		money[killer_id] += transferred_money

	player_resources_changed.emit(victim_id)
	if killer_id != 0 and killer_id != victim_id and money.has(killer_id):
		player_resources_changed.emit(killer_id)
	_broadcast_resource_snapshot()


func add_money(player_id: int, amount: int) -> void:
	if not multiplayer.is_server() or amount <= 0:
		return
	if not money.has(player_id):
		register_player(player_id)

	money[player_id] += amount
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()


func set_money(player_id: int, amount: int) -> void:
	if not multiplayer.is_server() or amount < 0:
		return
	if not money.has(player_id):
		register_player(player_id)

	money[player_id] = amount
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


func set_orange_juice(player_id: int, amount: int) -> void:
	if not multiplayer.is_server() or amount < 0:
		return
	if not orange_juice.has(player_id):
		register_player(player_id)

	orange_juice[player_id] = mini(amount, orange_juice_limit[player_id])
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()


func consume_orange_juice(player_id: int, amount: int) -> bool:
	if not multiplayer.is_server() or not orange_juice.has(player_id) or amount < 0 or get_orange_juice(player_id) < amount:
		return false

	orange_juice[player_id] -= amount
	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()
	return true


func get_orange_juice_sell_rate(player_id: int) -> int:
	return orange_juice_sell_rate.get(player_id, 1)


func has_upgrade(player_id: int, upgrade_id: StringName) -> bool:
	return purchased_upgrades.get(player_id, []).has(upgrade_id)


func purchase_upgrade(
	player_id: int,
	upgrade_id: StringName,
	price: int,
	effect_type: StringName,
	effect_value: int
) -> bool:
	if not multiplayer.is_server() or not money.has(player_id):
		return false
	if has_upgrade(player_id, upgrade_id) or not spend_money(player_id, price):
		return false

	if not purchased_upgrades.has(player_id):
		purchased_upgrades[player_id] = []
	purchased_upgrades[player_id].append(upgrade_id)

	match effect_type:
		&"juice_capacity":
			orange_juice_limit[player_id] = orange_juice_limit.get(player_id, DEFAULT_ORANGE_JUICE_LIMIT) + effect_value
		&"sell_rate":
			orange_juice_sell_rate[player_id] = maxi(
				orange_juice_sell_rate.get(player_id, 1),
				effect_value
			)

	player_resources_changed.emit(player_id)
	_broadcast_resource_snapshot()
	return true


func sell_orange_juice(player_id: int) -> bool:
	const JUICE_PER_SALE: int = 10
	if not multiplayer.is_server() or not orange_juice.has(player_id):
		return false
	if orange_juice[player_id] < JUICE_PER_SALE:
		return false

	orange_juice[player_id] -= JUICE_PER_SALE
	money[player_id] += get_orange_juice_sell_rate(player_id)
	oranges_sold[player_id] = oranges_sold.get(player_id, 0) + JUICE_PER_SALE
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
			orange_juice_limit.duplicate(true),
			purchased_upgrades.duplicate(true),
			orange_juice_sell_rate.duplicate(true),
			oranges_sold.duplicate(true),
			kills.duplicate(true),
			deaths.duplicate(true),
			display_names.duplicate(true)
		)


@rpc("authority", "call_remote", "reliable")
func _sync_resource_snapshot(
	server_money: Dictionary,
	server_orange_juice: Dictionary,
	server_juice_limits: Dictionary,
	server_purchased_upgrades: Dictionary,
	server_juice_sell_rates: Dictionary,
	server_oranges_sold: Dictionary,
	server_kills: Dictionary,
	server_deaths: Dictionary,
	server_display_names: Dictionary
) -> void:
	var affected_ids: Array[int] = get_player_ids()
	for player_id in server_money.keys():
		var id: int = int(player_id)
		if not affected_ids.has(id):
			affected_ids.append(id)

	money.clear()
	orange_juice.clear()
	orange_juice_limit.clear()
	purchased_upgrades.clear()
	orange_juice_sell_rate.clear()
	oranges_sold.clear()

	for player_id in server_money:
		money[int(player_id)] = int(server_money[player_id])
	for player_id in server_orange_juice:
		orange_juice[int(player_id)] = int(server_orange_juice[player_id])
	for player_id in server_juice_limits:
		orange_juice_limit[int(player_id)] = int(server_juice_limits[player_id])
	for player_id in server_purchased_upgrades:
		purchased_upgrades[int(player_id)] = server_purchased_upgrades[player_id]
	for player_id in server_juice_sell_rates:
		orange_juice_sell_rate[int(player_id)] = int(server_juice_sell_rates[player_id])
	for player_id in server_oranges_sold:
		oranges_sold[int(player_id)] = int(server_oranges_sold[player_id])
	kills.clear()
	deaths.clear()
	display_names.clear()
	for player_id in server_kills:
		kills[int(player_id)] = int(server_kills[player_id])
	for player_id in server_deaths:
		deaths[int(player_id)] = int(server_deaths[player_id])
	for player_id in server_display_names:
		display_names[int(player_id)] = str(server_display_names[player_id])

	for player_id in affected_ids:
		player_resources_changed.emit(player_id)
