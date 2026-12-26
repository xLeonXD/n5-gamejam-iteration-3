extends Area3D
class_name DroppedWeapon

var weapon_data: WeaponData
var weapon_instance_id: StringName = &""
var magazine_ammo: int = 0
var reserve_ammo: int = 0
var visual: Node3D
var float_time: float = 0.0
var base_visual_position: Vector3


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
	visual.position = Vector3(0.0, 0.8, 0.0)
	visual.rotation = Vector3(0.0, 0.0, deg_to_rad(-90.0))
	base_visual_position = visual.position


func _process(delta: float) -> void:
	if visual == null:
		return

	float_time += delta
	visual.position.y = base_visual_position.y + sin(float_time * 2.5) * 0.06
	visual.rotate_y(delta * 0.7)
