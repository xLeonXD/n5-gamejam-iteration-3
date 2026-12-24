extends Resource
class_name WeaponData

@export var weapon_id: StringName
@export var display_name: String = "Unnamed Weapon"
@export var weapon_scene: PackedScene
@export_range(0.0, 1000.0, 0.1) var damage: float = 10.0
@export_range(0.01, 20.0, 0.01) var fire_rate: float = 2.0
@export_range(1, 1000, 1) var magazine_size: int = 12
@export_range(0.0, 30.0, 0.1) var reload_time: float = 1.5
