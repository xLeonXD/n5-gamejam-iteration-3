extends Area3D
class_name DroppedWeapon

var weapon_data: WeaponData
var weapon_instance_id: StringName = &""
var magazine_ammo: int = 0
var reserve_ammo: int = 0
var visual: Node3D
var float_time: float = 0.0
var base_visual_position: Vector3
var healing_collision_shape: CollisionShape3D
var healing_collision_center: Vector3 = Vector3.ZERO


func _ready() -> void:
	if multiplayer.is_server():
		_expire_after_timeout()


func _expire_after_timeout() -> void:
	await get_tree().create_timer(100.0).timeout
	if not is_instance_valid(self) or not multiplayer.is_server():
		return

	var arena: Node = get_tree().current_scene
	if arena != null and arena.has_method("remove_dropped_weapon"):
		arena.remove_dropped_weapon.rpc(name)


func setup(data: WeaponData, instance_id: StringName, magazine: int, reserve: int) -> void:
	weapon_data = data
	weapon_instance_id = instance_id
	magazine_ammo = magazine
	reserve_ammo = reserve

	if weapon_data == null or weapon_data.weapon_scene == null:
		return

	visual = weapon_data.weapon_scene.instantiate() as Node3D
	if visual == null:
		return

	add_child(visual)

	if weapon_data.weapon_id == &"healing_orange_juice_can":
		_center_healing_visual()

	visual.position = Vector3(0.0, 0.8, 0.0)
	visual.rotation = Vector3(0.0, 0.0, deg_to_rad(-90.0))
	base_visual_position = visual.position

	if weapon_data.weapon_id == &"healing_orange_juice_can":
		call_deferred("_fit_healing_pickup_collision")


func _center_healing_visual() -> void:
	var can_model: Node3D = visual.get_node_or_null("Model") as Node3D
	if can_model == null:
		return

	var visual_inverse: Transform3D = visual.global_transform.affine_inverse()
	var has_bounds: bool = false
	var model_bounds: AABB = AABB()

	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue

		var mesh_transform: Transform3D = visual_inverse * mesh_instance.global_transform
		var mesh_bounds: AABB = mesh_transform * mesh_instance.get_aabb()

		if has_bounds:
			model_bounds = model_bounds.merge(mesh_bounds)
		else:
			model_bounds = mesh_bounds
			has_bounds = true

	if has_bounds:
		can_model.position -= model_bounds.get_center()


func _fit_healing_pickup_collision() -> void:
	if not is_instance_valid(visual):
		return

	healing_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if healing_collision_shape == null:
		push_warning("Healing pickup is missing its CollisionShape3D.")
		return

	var visual_inverse: Transform3D = visual.global_transform.affine_inverse()
	var has_bounds: bool = false
	var visual_bounds: AABB = AABB()

	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue

		var mesh_transform: Transform3D = visual_inverse * mesh_instance.global_transform
		var mesh_bounds: AABB = mesh_transform * mesh_instance.get_aabb()

		if has_bounds:
			visual_bounds = visual_bounds.merge(mesh_bounds)
		else:
			visual_bounds = mesh_bounds
			has_bounds = true

	if not has_bounds:
		push_warning("Could not find mesh bounds for the healing pickup.")
		return

	var box_shape := BoxShape3D.new()
	box_shape.size = visual_bounds.size
	box_shape.margin = 0.02
	healing_collision_shape.shape = box_shape
	healing_collision_center = visual_bounds.get_center()
	_update_healing_collision_transform()


func _update_healing_collision_transform() -> void:
	if healing_collision_shape == null or visual == null:
		return

	healing_collision_shape.transform = visual.transform * Transform3D(
		Basis.IDENTITY,
		healing_collision_center
	)


func _process(delta: float) -> void:
	if visual == null:
		return

	float_time += delta
	visual.position.y = base_visual_position.y + sin(float_time * 2.5) * 0.06
	visual.rotate_y(delta * 0.7)

	if healing_collision_shape != null:
		_update_healing_collision_transform()


func get_pickup_target_position() -> Vector3:
	if healing_collision_shape != null:
		return healing_collision_shape.global_position
	var pickup_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if pickup_shape != null:
		return pickup_shape.global_position
	return global_position
