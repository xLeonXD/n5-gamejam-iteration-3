extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://player.tscn")

@onready var player_spawner: MultiplayerSpawner = $MultiplayerSpawner


func _ready() -> void:
	player_spawner.spawn_function = _spawn_player

	if multiplayer.multiplayer_peer == null:
		# Offline sandbox: keep the player already placed in the scene.
		return

	# The multiplayer spawner creates all network players, so remove the
	# offline player instance that is embedded in the scene.
	var offline_player := get_node_or_null("Player")
	if offline_player:
		offline_player.queue_free()

	if multiplayer.is_server():
		_spawn_peer(1)
		for peer_id in multiplayer.get_peers():
			_spawn_peer(peer_id)


func _spawn_peer(peer_id: int) -> void:
	var node_name := "Player_%d" % peer_id
	if has_node(node_name):
		return
	player_spawner.spawn(peer_id)


func _spawn_player(data: Variant) -> Node:
	var peer_id := int(data)
	var player := PLAYER_SCENE.instantiate()
	player.name = "Player_%d" % peer_id
	player.set_multiplayer_authority(peer_id, true)
	player.position = Vector3(float(peer_id - 1) * 2.0, 1.65, 0.0)
	return player
