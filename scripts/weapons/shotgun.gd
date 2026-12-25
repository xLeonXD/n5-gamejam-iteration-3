extends WeaponData
class_name ShotgunWeaponData

@export_range(1, 32, 1) var pellet_count: int = 10


func _init() -> void:
	crosshair_text = "(      )"
	crosshair_font_size = 28
	crosshair_color = Color(1.0, 0.82, 0.55, 1.0)
