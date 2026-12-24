extends Resource
class_name WeaponData

@export_group("Identity")
@export var weapon_id: StringName
var instance_id: StringName = &""
@export var display_name: String = "Unnamed Weapon"
@export var weapon_scene: PackedScene

@export_group("Combat")
@export_range(0.0, 1000.0, 0.1) var damage: float = 10.0
@export_range(0.01, 10.0, 0.01) var shooting_cooldown: float = 0.2
@export_range(1, 1000, 1) var magazine_size: int = 12
@export_range(0, 5000, 1) var starting_reserve_ammo: int = 36
@export_range(0.0, 30.0, 0.1) var reload_time: float = 1.5
@export_range(1.0, 1000.0, 1.0) var range: float = 100.0
@export_range(0.0, 20.0, 0.1) var recoil: float = 1.0
@export_range(0.0, 15.0, 0.05) var spread_degrees: float = 0.0

@export_group("Crosshair")
@export var crosshair_text: String = "+"
@export_range(8, 64, 1) var crosshair_font_size: int = 24
@export var crosshair_color: Color = Color.WHITE

@export_group("Visuals")
@export var tracer_color: Color = Color(1.0, 0.8, 0.35, 1.0)
