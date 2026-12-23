extends Node

signal player_resources_changed(player_id: int)

const STARTING_MONEY: int = 250
const STARTING_ORANGE_JUICE: int = 0
const DEFAULT_ORANGE_JUICE_LIMIT: int = 100

var money: Dictionary[int, int] = {}
var orange_juice: Dictionary[int, int] = {}
var orange_juice_limit: Dictionary[int, int] = {}


func register_player(player_id: int) -> void:
	if money.has(player_id):
		return

	money[player_id] = STARTING_MONEY
	orange_juice[player_id] = STARTING_ORANGE_JUICE
	orange_juice_limit[player_id] = DEFAULT_ORANGE_JUICE_LIMIT
	player_resources_changed.emit(player_id)


func unregister_player(player_id: int) -> void:
	money.erase(player_id)
	orange_juice.erase(player_id)
	orange_juice_limit.erase(player_id)


func get_money(player_id: int) -> int:
	return money.get(player_id, 0)


func add_money(player_id: int, amount: int) -> void:
	if not money.has(player_id):
		register_player(player_id)

	money[player_id] += amount
	player_resources_changed.emit(player_id)


func spend_money(player_id: int, amount: int) -> bool:
	if amount < 0 or get_money(player_id) < amount:
		return false

	money[player_id] -= amount
	player_resources_changed.emit(player_id)
	return true


func get_orange_juice(player_id: int) -> int:
	return orange_juice.get(player_id, 0)


func add_orange_juice(player_id: int, amount: int) -> void:
	if amount <= 0:
		return

	if not orange_juice.has(player_id):
		register_player(player_id)

	orange_juice[player_id] = mini(
		orange_juice[player_id] + amount,
		orange_juice_limit[player_id]
	)
	player_resources_changed.emit(player_id)


func consume_orange_juice(player_id: int, amount: int) -> bool:
	if amount < 0 or get_orange_juice(player_id) < amount:
		return false

	orange_juice[player_id] -= amount
	player_resources_changed.emit(player_id)
	return true


func set_orange_juice_limit(player_id: int, new_limit: int) -> void:
	if new_limit < 0:
		return

	if not orange_juice.has(player_id):
		register_player(player_id)

	orange_juice_limit[player_id] = new_limit
	orange_juice[player_id] = mini(orange_juice[player_id], new_limit)
	player_resources_changed.emit(player_id)
