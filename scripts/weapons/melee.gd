extends WeaponData
class_name MeleeWeaponData

@export_group("Melee")
@export_range(0.5, 5.0, 0.1) var melee_range: float = 2.2
@export_range(1.0, 180.0, 1.0) var hit_angle_degrees: float = 100.0

func _init() -> void:
	crosshair_text = "+"
	crosshair_font_size = 24
	crosshair_color = Color(1.0, 1.0, 1.0, 1.0)
