extends Node
class_name PlayerInventory

signal inventory_changed
signal active_slot_changed(slot_index: int)

const SLOT_COUNT: int = 4

var slots: Array[WeaponData] = []
var active_slot: int = 0


func _ready() -> void:
	slots.resize(SLOT_COUNT)


func add_weapon(weapon: WeaponData) -> int:
	if weapon == null:
		return -1

	for index in range(SLOT_COUNT):
		if slots[index] == null:
			slots[index] = weapon
			inventory_changed.emit()
			return index

	return -1


func set_slot(slot_index: int, weapon: WeaponData) -> bool:
	if not _is_valid_slot(slot_index):
		return false

	slots[slot_index] = weapon
	inventory_changed.emit()
	return true


func select_slot(slot_index: int) -> bool:
	if not _is_valid_slot(slot_index):
		return false

	if active_slot == slot_index:
		return true

	active_slot = slot_index
	active_slot_changed.emit(active_slot)
	return true


func get_active_weapon() -> WeaponData:
	if not _is_valid_slot(active_slot):
		return null

	return slots[active_slot]


func remove_weapon(slot_index: int) -> WeaponData:
	if not _is_valid_slot(slot_index):
		return null

	var removed_weapon: WeaponData = slots[slot_index]
	if removed_weapon == null:
		return null

	slots[slot_index] = null
	inventory_changed.emit()
	return removed_weapon


func _is_valid_slot(slot_index: int) -> bool:
	return slot_index >= 0 and slot_index < SLOT_COUNT
