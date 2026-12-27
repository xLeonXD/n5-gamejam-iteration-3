extends WeaponData
class_name HealingWeaponData

@export_group("Healing")
@export_range(1, 100, 1) var heal_amount: int = 25

func _init() -> void:
	crosshair_text = "+"
	crosshair_font_size = 24
	crosshair_color = Color(0.0, 1.0, 0.0, 1.0)
