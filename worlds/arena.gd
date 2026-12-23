extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const SPAWN_DISTANCE: float = 2.0


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if multiplayer.is_server():
		spawn_player(multiplayer.get_unique_id())
	else:
		request_spawn.rpc_id(1)


@rpc("any_peer", "reliable")
func request_spawn() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	spawn_player.rpc(1)
	spawn_player.rpc(peer_id)


@rpc("authority", "call_local", "reliable")
func spawn_player(peer_id: int) -> void:
	var player_name: String = str(peer_id)
	if has_node(player_name):
		return

	var player: PlayerController = PLAYER_SCENE.instantiate()
	player.name = player_name
	player.set_multiplayer_authority(peer_id)
	add_child(player)
	player.global_position = Vector3(float(get_child_count() - 1) * SPAWN_DISTANCE, 1.0, 0.0)


func _on_peer_disconnected(peer_id: int) -> void:
	var player := get_node_or_null(str(peer_id))
	if player:
		player.queue_free()
