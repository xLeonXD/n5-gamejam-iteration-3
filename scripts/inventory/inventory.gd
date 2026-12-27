extends Node
class_name PlayerInventory

signal inventory_changed
signal active_slot_changed(slot_index: int)

const SLOT_COUNT: int = 4

@export var initial_weapon: WeaponData
@export var secondary_weapon: WeaponData
@export var tertiary_weapon: WeaponData
@export var quaternary_weapon: WeaponData
@export var melee_knife: WeaponData
@export var melee_karambit: WeaponData
@export var melee_hatchet: WeaponData
@export var g34_weapon: WeaponData
@export var pistollo_77_weapon: WeaponData
@export var shotgun_franchi_weapon: WeaponData
@export var shotgun_ks23_weapon: WeaponData
@export var sniper_hera_h6_weapon: WeaponData
@export var healing_orange_juice_can: WeaponData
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

	var owner_id: int = get_multiplayer_authority()
	if initial_weapon != null:
		slots[0] = _create_weapon_instance(initial_weapon, StringName("%d_initial_0" % owner_id))
	if secondary_weapon != null:
		slots[1] = _create_weapon_instance(secondary_weapon, StringName("%d_initial_1" % owner_id))
	if tertiary_weapon != null:
		slots[2] = _create_weapon_instance(tertiary_weapon, StringName("%d_initial_2" % owner_id))
	if quaternary_weapon != null:
		slots[3] = _create_weapon_instance(quaternary_weapon, StringName("%d_initial_3" % owner_id))

	active_slot_changed.connect(_on_active_slot_changed)
	_equip_active_weapon()
	inventory_changed.emit()

	if is_multiplayer_authority():
		call_deferred("_broadcast_inventory_state")


func get_first_empty_slot() -> int:
	for index in range(SLOT_COUNT):
		if slots[index] == null:
			return index
	return -1


func add_weapon(weapon: WeaponData, instance_id: StringName = &"") -> int:
	if weapon == null:
		return -1

	var empty_slot: int = get_first_empty_slot()
	if empty_slot == -1:
		return -1

	var unique_id: StringName = instance_id
	if unique_id.is_empty():
		unique_id = StringName("%d_pickup_%d" % [get_multiplayer_authority(), Time.get_ticks_usec()])
	slots[empty_slot] = _create_weapon_instance(weapon, unique_id)
	if empty_slot == active_slot:
		_equip_active_weapon()
	_broadcast_inventory_state()
	inventory_changed.emit()
	return empty_slot


func _create_weapon_instance(template: WeaponData, unique_id: StringName) -> WeaponData:
	var instance: WeaponData = template.duplicate(true) as WeaponData
	instance.instance_id = unique_id
	return instance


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

	if multiplayer.is_server():
		_server_set_active_slot(slot_index)
	else:
		_request_select_slot.rpc_id(1, slot_index)

	return true


@rpc("any_peer", "call_remote", "reliable")
func _request_select_slot(slot_index: int) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	if not _is_valid_slot(slot_index):
		return

	_server_set_active_slot(slot_index)


func _server_set_active_slot(slot_index: int) -> void:
	if not multiplayer.is_server() or not _is_valid_slot(slot_index):
		return

	active_slot = slot_index
	active_slot_changed.emit(active_slot)

	var slot_weapon_ids := PackedStringArray()
	var slot_instance_ids := PackedStringArray()
	for weapon in slots:
		slot_weapon_ids.append(str(weapon.weapon_id) if weapon != null else "")
		slot_instance_ids.append(str(weapon.instance_id) if weapon != null else "")

	_receive_inventory_state_from_server.rpc(active_slot, slot_weapon_ids, slot_instance_ids)


@rpc("any_peer", "call_local", "reliable")
func _receive_inventory_state_from_server(remote_active_slot: int, slot_weapon_ids: PackedStringArray, slot_instance_ids: PackedStringArray) -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return
	if slot_weapon_ids.size() != SLOT_COUNT or slot_instance_ids.size() != SLOT_COUNT or not _is_valid_slot(remote_active_slot):
		return

	for index in range(SLOT_COUNT):
		if slot_weapon_ids[index].is_empty():
			slots[index] = null
		else:
			var weapon_template: WeaponData = get_weapon_data(StringName(slot_weapon_ids[index]))
			if weapon_template == null:
				slots[index] = null
			else:
				slots[index] = _create_weapon_instance(weapon_template, StringName(slot_instance_ids[index]))

	active_slot = remote_active_slot
	_equip_active_weapon()
	inventory_changed.emit()


@rpc("any_peer", "call_local", "reliable")
func reset_to_starting_loadout() -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return

	for index in range(SLOT_COUNT):
		slots[index] = null

	var knife: WeaponData = get_weapon_data(&"melee_knife")
	if knife != null:
		slots[0] = _create_weapon_instance(knife, StringName("%d_respawn_knife" % get_multiplayer_authority()))

	active_slot = 0
	active_slot_changed.emit(active_slot)
	_equip_active_weapon()
	inventory_changed.emit()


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


func get_weapon_data(weapon_id: StringName) -> WeaponData:
	if initial_weapon != null and initial_weapon.weapon_id == weapon_id:
		return initial_weapon
	if secondary_weapon != null and secondary_weapon.weapon_id == weapon_id:
		return secondary_weapon
	if tertiary_weapon != null and tertiary_weapon.weapon_id == weapon_id:
		return tertiary_weapon
	if melee_knife != null and melee_knife.weapon_id == weapon_id:
		return melee_knife
	if melee_karambit != null and melee_karambit.weapon_id == weapon_id:
		return melee_karambit
	if melee_hatchet != null and melee_hatchet.weapon_id == weapon_id:
		return melee_hatchet
	if g34_weapon != null and g34_weapon.weapon_id == weapon_id:
		return g34_weapon
	if pistollo_77_weapon != null and pistollo_77_weapon.weapon_id == weapon_id:
		return pistollo_77_weapon
	if shotgun_franchi_weapon != null and shotgun_franchi_weapon.weapon_id == weapon_id:
		return shotgun_franchi_weapon
	if shotgun_ks23_weapon != null and shotgun_ks23_weapon.weapon_id == weapon_id:
		return shotgun_ks23_weapon
	if sniper_hera_h6_weapon != null and sniper_hera_h6_weapon.weapon_id == weapon_id:
		return sniper_hera_h6_weapon
	if healing_orange_juice_can != null and healing_orange_juice_can.weapon_id == weapon_id:
		return healing_orange_juice_can

	for weapon in slots:
		if weapon != null and weapon.weapon_id == weapon_id:
			return weapon
	return null


@rpc("any_peer", "call_local", "reliable")
func sync_purchased_weapon(slot_index: int, weapon_id: StringName, instance_id: StringName) -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return
	if not _is_valid_slot(slot_index):
		return

	var weapon_template: WeaponData = get_weapon_data(weapon_id)
	if weapon_template == null:
		return

	slots[slot_index] = _create_weapon_instance(weapon_template, instance_id)
	if slot_index == active_slot:
		_equip_active_weapon()
	inventory_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func confirm_pickup(weapon_id: StringName, instance_id: StringName, magazine: int, reserve: int) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return

	var weapon: WeaponData = get_weapon_data(weapon_id)
	if weapon != null:
		var slot_index: int = add_weapon(weapon, instance_id)
		if slot_index != -1:
			get_parent().get_node("WeaponController").set_ammo_for_weapon(slots[slot_index], magazine, reserve)


@rpc("any_peer", "call_remote", "reliable")
func confirm_drop(slot_index: int) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return

	remove_weapon(slot_index)


func send_state_to_peer(peer_id: int) -> void:
	if not multiplayer.is_server() or peer_id <= 1:
		return

	var slot_weapon_ids := PackedStringArray()
	var slot_instance_ids := PackedStringArray()
	for weapon in slots:
		slot_weapon_ids.append(str(weapon.weapon_id) if weapon != null else "")
		slot_instance_ids.append(str(weapon.instance_id) if weapon != null else "")

	_receive_inventory_state_from_server.rpc_id(
		peer_id,
		active_slot,
		slot_weapon_ids,
		slot_instance_ids
	)


func _broadcast_inventory_state() -> void:
	if not is_multiplayer_authority():
		return

	var slot_weapon_ids := PackedStringArray()
	var slot_instance_ids := PackedStringArray()
	for weapon in slots:
		slot_weapon_ids.append(str(weapon.weapon_id) if weapon != null else "")
		slot_instance_ids.append(str(weapon.instance_id) if weapon != null else "")

	_receive_inventory_state(active_slot, slot_weapon_ids, slot_instance_ids)
	_receive_inventory_state.rpc(active_slot, slot_weapon_ids, slot_instance_ids)


@rpc("any_peer", "call_remote", "reliable")
func _receive_inventory_state(remote_active_slot: int, slot_weapon_ids: PackedStringArray, slot_instance_ids: PackedStringArray) -> void:
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != get_multiplayer_authority() and sender_id != 1:
		return
	if is_multiplayer_authority() and sender_id != 1:
		return
	if slot_weapon_ids.size() != SLOT_COUNT or slot_instance_ids.size() != SLOT_COUNT or not _is_valid_slot(remote_active_slot):
		return

	for index in range(SLOT_COUNT):
		if slot_weapon_ids[index].is_empty():
			slots[index] = null
		else:
			var weapon_template: WeaponData = get_weapon_data(StringName(slot_weapon_ids[index]))
			if weapon_template == null:
				slots[index] = null
			else:
				slots[index] = _create_weapon_instance(weapon_template, StringName(slot_instance_ids[index]))

	active_slot = remote_active_slot
	_equip_active_weapon()
	inventory_changed.emit()


func _on_active_slot_changed(_slot_index: int) -> void:
	_equip_active_weapon()


func _equip_active_weapon() -> void:
	var weapon: WeaponData = get_active_weapon()
	var weapon_scene: PackedScene = weapon.weapon_scene if weapon != null else null

	_replace_weapon_in_holder(weapon_holder, weapon_scene, weapon.weapon_id if weapon != null else &"")
	_replace_weapon_in_holder(world_weapon_holder, weapon_scene, weapon.weapon_id if weapon != null else &"")


func _replace_weapon_in_holder(holder: Node3D, weapon_scene: PackedScene, weapon_id: StringName) -> void:
	if not is_instance_valid(holder):
		return

	for child in holder.get_children():
		holder.remove_child(child)
		child.queue_free()

	if weapon_scene == null:
		return

	var weapon_instance: Node3D = weapon_scene.instantiate() as Node3D
	if weapon_instance == null:
		push_warning("Weapon scene root must be a Node3D.")
		return

	holder.add_child(weapon_instance)

	if weapon_id == &"healing_orange_juice_can":
		_center_healing_model(weapon_instance)


func _center_healing_model(weapon_instance: Node3D) -> void:
	var can_model: Node3D = weapon_instance.get_node_or_null("Model") as Node3D
	if can_model == null:
		return

	var weapon_inverse: Transform3D = weapon_instance.global_transform.affine_inverse()
	var has_bounds: bool = false
	var model_bounds: AABB = AABB()

	for node in weapon_instance.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue

		var mesh_transform: Transform3D = weapon_inverse * mesh_instance.global_transform
		var mesh_bounds: AABB = mesh_transform * mesh_instance.get_aabb()

		if has_bounds:
			model_bounds = model_bounds.merge(mesh_bounds)
		else:
			model_bounds = mesh_bounds
			has_bounds = true

	if has_bounds:
		# Center the actual imported mesh, accounting for offsets baked into the GLB.
		can_model.position -= model_bounds.get_center()


func _is_valid_slot(slot_index: int) -> bool:
	return slot_index >= 0 and slot_index < SLOT_COUNT
