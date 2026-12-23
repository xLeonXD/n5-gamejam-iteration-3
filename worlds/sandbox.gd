extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://player.tscn")


func _ready() -> void:
	NetworkManager.register_scene_players()


func add_network_player(peer_id: int) -> void:
	var node_name := "Player_%d" % peer_id
	if has_node(node_name):
		return

	var player: Node3D

	# Reuse the scene's original player for the host.
	if peer_id == 1 and has_node("Player"):
		player = get_node("Player")
		player.name = node_name
		player.set_multiplayer_authority(peer_id, true)
	else:
		player = PLAYER_SCENE.instantiate()
		player.name = node_name
		player.set_multiplayer_authority(peer_id, true)
		add_child(player)

		# Keep player spawns separated so the capsules are easy to see.
		player.global_position = Vector3(float(peer_id - 1) * 2.0, 1.65, 0.0)

	# The original player may have run _ready() before its authority was changed.
	# Explicitly select the camera after assigning authority.
	var body := player.get_node_or_null("player_body")
	if body:
		var camera := body.get_node_or_null("Head/Camera3D") as Camera3D
		if camera:
			camera.current = peer_id == multiplayer.get_unique_id()
