extends Node2D

@onready var host_button: Button = $local
@onready var join_button: Button = $multi

var join_dialog: ConfirmationDialog
var address_input: LineEdit


func _ready() -> void:
	host_button.text = "Host LAN"
	join_button.text = "Join LAN"
	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(_on_join_pressed)

	join_dialog = ConfirmationDialog.new()
	join_dialog.title = "Join LAN game"
	join_dialog.dialog_text = "Enter the host's local IP address:"
	address_input = LineEdit.new()
	address_input.placeholder_text = "e.g. 192.168.1.25"
	address_input.text = "127.0.0.1"
	join_dialog.add_child(address_input)
	join_dialog.confirmed.connect(_on_join_confirmed)
	add_child(join_dialog)

	NetworkManager.status_changed.connect(_on_network_status)


func _on_host_pressed() -> void:
	NetworkManager.host_game()


func _on_join_pressed() -> void:
	join_dialog.popup_centered()


func _on_join_confirmed() -> void:
	NetworkManager.join_game(address_input.text)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_sandbox_pressed() -> void:
	get_tree().change_scene_to_file("res://worlds/sandbox.tscn")


func _on_network_status(message: String) -> void:
	print("[LAN] ", message)
