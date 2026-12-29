extends Node2D

@onready var ip_input: LineEdit = $IPInput
@onready var status_label: Label = $Status


func _ready() -> void:
	$local.pressed.connect(_on_host_pressed)
	$multi.pressed.connect(_on_join_pressed)
	NetworkManager.connected_to_server.connect(_on_connected)
	NetworkManager.connection_failed.connect(_on_connection_failed)


func _on_host_pressed() -> void:
	GameManager.reset_session()
	NetworkManager.sandbox_mode = false
	var error: Error = NetworkManager.host_game()
	if error != OK:
		status_label.text = "Host failed: " + error_string(error)
		return
	get_tree().change_scene_to_file("res://worlds/arena.tscn")


func _on_join_pressed() -> void:
	GameManager.reset_session()
	NetworkManager.sandbox_mode = false
	var address: String = ip_input.text.strip_edges()
	if address.is_empty():
		status_label.text = "Enter the host's IP address."
		return
	var error: Error = NetworkManager.join_game(address)
	if error != OK:
		status_label.text = "Join failed: " + error_string(error)


func _on_connected() -> void:
	get_tree().change_scene_to_file("res://worlds/arena.tscn")


func _on_connection_failed() -> void:
	status_label.text = "Connection failed. Check the IP and firewall."


func _on_sandbox_pressed() -> void:
	GameManager.reset_session()
	NetworkManager.sandbox_mode = true
	NetworkManager.disconnect_game()
	get_tree().change_scene_to_file("res://worlds/sandbox_arena.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
