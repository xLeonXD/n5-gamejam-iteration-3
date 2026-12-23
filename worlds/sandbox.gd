extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://player.tscn")


func _ready() -> void:
	NetworkManager.register_scene_players()


func add_network_player(peer_id: int) -> void:
	var node_name := "Player_%d" % peer_id
	if has_node(node_name):
		return

	# Reuse the scene's existing Player as peer 1. This keeps offline
	# sandbox mode working and avoids creating a duplicate host player.
	if peer_id == 1 and has_node("Player"):
		var existing_player := get_node("Player")
		existing_player.name = node_name
		existing_player.set_multiplayer_authority(peer_id, true)
		return

	var player := PLAYER_SCENE.instantiate()
	player.name = node_name
	player.set_multiplayer_authority(peer_id, true)
	add_child(player)
	player.global_position = Vector3(float(peer_id - 1) * 2.0, 1.65, 0.0)
