extends Node

const PORT: int = 7000
const MAX_CLIENTS: int = 8

var peer: ENetMultiplayerPeer
var player_ids: Dictionary = {}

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
	player_ids.clear()
	status_changed.emit("Hosting LAN game on port %d" % PORT)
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
	player_ids.clear()
	status_changed.emit("Disconnected")


func register_scene_players() -> void:
	if multiplayer.multiplayer_peer == null:
		return

	if multiplayer.is_server():
		if not player_ids.has(1):
			player_ids[1] = true
		for id in player_ids.keys():
			_spawn_player_local(int(id))
	else:
		_request_player_list.rpc_id(1)


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return

	player_ids[id] = true
	_spawn_player_local(id)
	_spawn_player_remote.rpc(id)
	status_changed.emit("Player %d connected" % id)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return

	player_ids.erase(id)
	_remove_player_remote.rpc(id)
	_remove_player_local(id)
	status_changed.emit("Player %d disconnected" % id)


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


@rpc("any_peer", "call_remote", "reliable")
func _request_player_list() -> void:
	if not multiplayer.is_server():
		return

	var requester := multiplayer.get_remote_sender_id()
	for id in player_ids.keys():
		_spawn_player_remote.rpc_id(requester, int(id))


@rpc("authority", "call_remote", "reliable")
func _spawn_player_remote(id: int) -> void:
	_spawn_player_local(id)


@rpc("authority", "call_remote", "reliable")
func _remove_player_remote(id: int) -> void:
	_remove_player_local(id)


func _spawn_player_local(id: int) -> void:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("add_network_player"):
		return
	scene.add_network_player(id)


func _remove_player_local(id: int) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var player := scene.get_node_or_null("Player_%d" % id)
	if player:
		player.queue_free()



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
