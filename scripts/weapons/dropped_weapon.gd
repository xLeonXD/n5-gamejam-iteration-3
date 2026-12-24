extends Area3D
class_name DroppedWeapon

var weapon_data: WeaponData


func setup(data: WeaponData) -> void:
	weapon_data = data

	if weapon_data == null or weapon_data.weapon_scene == null:
		return

	var visual: Node3D = weapon_data.weapon_scene.instantiate() as Node3D
	if visual == null:
		return

	add_child(visual)
	visual.position = Vector3(0.0, -0.15, 0.0)
	visual.rotation = Vector3(0.0, 0.0, deg_to_rad(-90.0))
