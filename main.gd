extends Node2D

@onready var host_button: Button = $local
@onready var join_button: Button = $multi
@onready var sandbox_button: Button = $sandbox

var join_dialog: ConfirmationDialog
var address_input: LineEdit


func _ready() -> void:
	host_button.text = "Host LAN"
	join_button.text = "Join LAN"
	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(_on_join_pressed)
	sandbox_button.pressed.connect(_on_sandbox_pressed)

	join_dialog = ConfirmationDialog.new()
	join_dialog.title = "Join LAN game"
	join_dialog.dialog_text = "Enter the host's IP address:"
	address_input = LineEdit.new()
	address_input.placeholder_text = "127.0.0.1"
	address_input.text = "127.0.0.1"
	join_dialog.add_child(address_input)
	join_dialog.confirmed.connect(_on_join_confirmed)
	add_child(join_dialog)


func _on_host_pressed() -> void:
	NetworkManager.host_game()


func _on_join_pressed() -> void:
	join_dialog.popup_centered()


func _on_join_confirmed() -> void:
	NetworkManager.join_game(address_input.text)


func _on_sandbox_pressed() -> void:
	NetworkManager.start_offline()


func _on_quit_pressed() -> void:
	get_tree().quit()
