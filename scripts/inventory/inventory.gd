extends Node
class_name PlayerInventory

signal inventory_changed
signal active_slot_changed(slot_index: int)

const SLOT_COUNT: int = 4

@export var initial_weapon: WeaponData
@export var secondary_weapon: WeaponData
@export_node_path("Node3D") var weapon_holder_path: NodePath = NodePath("../Head/Camera3D/WeaponHolder")
@export_node_path("Node3D") var world_weapon_holder_path: NodePath = NodePath("../Head/WorldWeaponHolder")

var slots: Array[WeaponData] = []
var active_slot: int = 0
var weapon_holder: Node3D
var world_weapon_holder: Node3D


func _ready() -> void:
	slots.resize(SLOT_COUNT)
	weapon_holder = get_node_or_null(weapon_holder_path) as Node3D
	world_weapon_holder = get_node_or_null(world_weapon_holder_path) as Node3D

	if initial_weapon != null:
		slots[0] = initial_weapon
	if secondary_weapon != null:
		slots[1] = secondary_weapon

	active_slot_changed.connect(_on_active_slot_changed)
	_equip_active_weapon()
	inventory_changed.emit()

	if is_multiplayer_authority():
		call_deferred("_broadcast_inventory_state")


func add_weapon(weapon: WeaponData) -> int:
	if weapon == null:
		return -1

	for index in range(SLOT_COUNT):
		if slots[index] == null:
			slots[index] = weapon
			_broadcast_inventory_state()
			inventory_changed.emit()
			return index

	return -1


func set_slot(slot_index: int, weapon: WeaponData) -> bool:
	if not _is_valid_slot(slot_index):
		return false

	slots[slot_index] = weapon
	if slot_index == active_slot:
		_equip_active_weapon()
	_broadcast_inventory_state()
	inventory_changed.emit()
	return true


func select_slot(slot_index: int) -> bool:
	if not _is_valid_slot(slot_index):
		return false

	if active_slot == slot_index:
		return true

	active_slot = slot_index
	active_slot_changed.emit(active_slot)
	_broadcast_inventory_state()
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
	if slot_index == active_slot:
		_equip_active_weapon()
	_broadcast_inventory_state()
	inventory_changed.emit()
	return removed_weapon


func _broadcast_inventory_state() -> void:
	if not is_multiplayer_authority():
		return

	var occupied_slots := PackedByteArray()
	for weapon in slots:
		occupied_slots.append(1 if weapon != null else 0)

	_receive_inventory_state(active_slot, occupied_slots)
	_receive_inventory_state.rpc(active_slot, occupied_slots)


@rpc("authority", "call_remote", "reliable")
func _receive_inventory_state(remote_active_slot: int, occupied_slots: PackedByteArray) -> void:
	if is_multiplayer_authority():
		return
	if occupied_slots.size() != SLOT_COUNT or not _is_valid_slot(remote_active_slot):
		return

	# The current starting loadout has G34 in slot 1 and Pistollo 77 in slot 2.
	# Rebuild those known slots from this player's local WeaponData resources.
	for index in range(SLOT_COUNT):
		if occupied_slots[index] == 0:
			slots[index] = null
		elif index == 0:
			slots[index] = initial_weapon
		elif index == 1:
			slots[index] = secondary_weapon

	active_slot = remote_active_slot
	_equip_active_weapon()
	inventory_changed.emit()


func _on_active_slot_changed(_slot_index: int) -> void:
	_equip_active_weapon()


func _equip_active_weapon() -> void:
	var weapon: WeaponData = get_active_weapon()
	var weapon_scene: PackedScene = weapon.weapon_scene if weapon != null else null

	_replace_weapon_in_holder(weapon_holder, weapon_scene)
	_replace_weapon_in_holder(world_weapon_holder, weapon_scene)


func _replace_weapon_in_holder(holder: Node3D, weapon_scene: PackedScene) -> void:
	if not is_instance_valid(holder):
		return

	for child in holder.get_children():
		child.queue_free()

	if weapon_scene == null:
		return

	var weapon_instance: Node3D = weapon_scene.instantiate() as Node3D
	if weapon_instance == null:
		push_warning("Weapon scene root must be a Node3D.")
		return

	holder.add_child(weapon_instance)


func _is_valid_slot(slot_index: int) -> bool:
	return slot_index >= 0 and slot_index < SLOT_COUNT
