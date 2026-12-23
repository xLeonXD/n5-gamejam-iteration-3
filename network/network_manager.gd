extends Node

const PORT := 7000
const MAX_CLIENTS := 8
const PLAYER_SCENE: PackedScene = preload("res://player.tscn")

var peer: ENetMultiplayerPeer
var connected_players: Dictionary = {}
var pending_spawns: Array[int] = []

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
		status_changed.emit("Host failed: %s" % error_string(error))
		return error

	multiplayer.multiplayer_peer = peer
	connected_players.clear()
	get_tree().change_scene_to_file("res://worlds/sandbox.tscn")
	status_changed.emit("Hosting on UDP port %d" % PORT)
	return OK


func join_game(address: String) -> Error:
	var clean_address := address.strip_edges()
	if clean_address.is_empty():
		return ERR_INVALID_PARAMETER

	peer = ENetMultiplayerPeer.new()
	var error := peer.create_client(clean_address, PORT)
	if error != OK:
		status_changed.emit("Join failed: %s" % error_string(error))
		return error

	multiplayer.multiplayer_peer = peer
	status_changed.emit("Connecting to %s..." % clean_address)
	return OK


func start_offline() -> void:
	leave_game()
	get_tree().change_scene_to_file("res://worlds/sandbox.tscn")


func leave_game() -> void:
	multiplayer.multiplayer_peer = null
	peer = null
	connected_players.clear()
	pending_spawns.clear()


func game_scene_ready() -> void:
	if multiplayer.multiplayer_peer == null:
		_spawn_local_player(1)
		return

	if multiplayer.is_server():
		connected_players[1] = true
		_spawn_local_player(1)
		for id in multiplayer.get_peers():
			_spawn_local_player(id)
			spawn_player.rpc(id)
	else:
		for id in pending_spawns:
			_spawn_local_player(id)
		pending_spawns.clear()
		request_player_list.rpc_id(1)


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	connected_players[id] = true
	_spawn_local_player(id)
	spawn_player.rpc(id)
	status_changed.emit("Peer %d connected" % id)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	connected_players.erase(id)
	_remove_local_player(id)
	remove_player.rpc(id)
	status_changed.emit("Peer %d disconnected" % id)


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
func request_player_list() -> void:
	if not multiplayer.is_server():
		return
	var requester := multiplayer.get_remote_sender_id()
	for id in connected_players:
		spawn_player.rpc_id(requester, int(id))


@rpc("authority", "call_remote", "reliable")
func spawn_player(peer_id: int) -> void:
	if get_tree().current_scene == null or not get_tree().current_scene.has_method("is_game_world"):
		if not pending_spawns.has(peer_id):
			pending_spawns.append(peer_id)
		return
	_spawn_local_player(peer_id)


@rpc("authority", "call_remote", "reliable")
func remove_player(peer_id: int) -> void:
	_remove_local_player(peer_id)


func _spawn_local_player(peer_id: int) -> void:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("is_game_world"):
		return
	var node_name := "Player_%d" % peer_id
	if scene.has_node(node_name):
		return

	var player := PLAYER_SCENE.instantiate()
	player.name = node_name
	player.set_multiplayer_authority(peer_id, true)
	player.position = Vector3(float(peer_id - 1) * 2.0, 1.65, 0.0)
	scene.add_child(player)


func _remove_local_player(peer_id: int) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var player := scene.get_node_or_null("Player_%d" % peer_id)
	if player:
		player.queue_free()


func send_player_state(peer_id: int, position: Vector3, yaw: float, pitch: float) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server():
		apply_player_state.rpc(peer_id, position, yaw, pitch)
	else:
		receive_player_state.rpc_id(1, peer_id, position, yaw, pitch)


@rpc("any_peer", "call_remote", "unreliable")
func receive_player_state(peer_id: int, position: Vector3, yaw: float, pitch: float) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != peer_id:
		return
	_apply_state_locally(peer_id, position, yaw, pitch)
	apply_player_state.rpc(peer_id, position, yaw, pitch)


@rpc("authority", "call_remote", "unreliable")
func apply_player_state(peer_id: int, position: Vector3, yaw: float, pitch: float) -> void:
	_apply_state_locally(peer_id, position, yaw, pitch)


func _apply_state_locally(peer_id: int, position: Vector3, yaw: float, pitch: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var player := scene.get_node_or_null("Player_%d" % peer_id)
	if player == null:
		return
	var body := player.get_node_or_null("player_body")
	if body and body.has_method("set_network_state"):
		body.set_network_state(position, yaw, pitch)
