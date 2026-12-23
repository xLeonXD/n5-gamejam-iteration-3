extends Node3D


func _ready() -> void:
	NetworkManager.game_scene_ready()


func is_game_world() -> bool:
	return true
