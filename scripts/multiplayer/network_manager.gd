extends Node

signal connected_to_server
signal connection_failed
signal server_disconnected

const PORT: int = 8910
const MAX_CLIENTS: int = 8

var sandbox_mode: bool = false

func host_game() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(PORT, MAX_CLIENTS)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	return OK


func join_game(address: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address.strip_edges(), PORT)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	return OK


func _ready() -> void:
	multiplayer.connected_to_server.connect(func(): connected_to_server.emit())
	multiplayer.connection_failed.connect(func(): connection_failed.emit())
	multiplayer.server_disconnected.connect(func(): server_disconnected.emit())


func disconnect_game() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
