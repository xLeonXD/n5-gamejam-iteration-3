extends Node

const PORT: int = 7000
const MAX_CLIENTS: int = 8

var peer: ENetMultiplayerPeer

signal status_changed(message: String)


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game() -> Error:
	peer = ENetMultiplayerPeer.new()
	var error := peer.create_server(PORT, MAX_CLIENTS)
	if error != OK:
		status_changed.emit("Could not host: %s" % error_string(error))
		return error

	multiplayer.multiplayer_peer = peer
	status_changed.emit("Hosting on port %d" % PORT)
	get_tree().change_scene_to_file("res://worlds/sandbox.tscn")
	return OK


func join_game(address: String) -> Error:
	var clean_address := address.strip_edges()
	if clean_address.is_empty():
		return ERR_INVALID_PARAMETER

	peer = ENetMultiplayerPeer.new()
	var error := peer.create_client(clean_address, PORT)
	if error != OK:
		status_changed.emit("Could not join: %s" % error_string(error))
		return error

	multiplayer.multiplayer_peer = peer
	status_changed.emit("Connecting to %s..." % clean_address)
	return OK


func leave_game() -> void:
	multiplayer.multiplayer_peer = null
	peer = null
	status_changed.emit("Disconnected")


func _on_peer_connected(id: int) -> void:
	status_changed.emit("Player %d connected" % id)
	if not multiplayer.is_server():
		return

	var scene := get_tree().current_scene
	if scene and scene.has_method("_spawn_peer"):
		scene._spawn_peer(id)


func _on_peer_disconnected(id: int) -> void:
	status_changed.emit("Player %d disconnected" % id)
	if not multiplayer.is_server():
		return

	var scene := get_tree().current_scene
	if scene:
		var player := scene.get_node_or_null("Player_%d" % id)
		if player:
			player.queue_free()


func _on_connected_to_server() -> void:
	status_changed.emit("Connected to host")
	get_tree().change_scene_to_file("res://worlds/sandbox.tscn")


func _on_connection_failed() -> void:
	status_changed.emit("Connection failed")
	leave_game()


func _on_server_disconnected() -> void:
	status_changed.emit("Host disconnected")
	leave_game()
	get_tree().change_scene_to_file("res://main.tscn")


@rpc("any_peer", "unreliable")
func sync_player_transform(peer_id: int, position: Vector3, yaw: float, player_pitch: float) -> void:
	if peer_id == multiplayer.get_unique_id():
		return

	var scene := get_tree().current_scene
	if scene == null:
		return

	var player := scene.get_node_or_null("Player_%d" % peer_id)
	if player == null:
		return

	var body := player.get_node_or_null("player_body")
	if body and body.has_method("apply_remote_transform"):
		body.apply_remote_transform(position, yaw, player_pitch)
