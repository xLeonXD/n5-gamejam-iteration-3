extends Node2D

@onready var ip_input: LineEdit = $IPInput
@onready var status_label: Label = $Status

var info_canvas: CanvasLayer
var info_overlay: Control
var info_content: VBoxContainer


func _ready() -> void:
	$local.pressed.connect(_on_host_pressed)
	$multi.pressed.connect(_on_join_pressed)
	$Button.pressed.connect(_open_info_menu)
	NetworkManager.connected_to_server.connect(_on_connected)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	_build_info_menu()


func _build_info_menu() -> void:
	info_canvas = CanvasLayer.new()
	info_canvas.layer = 10
	add_child(info_canvas)

	info_overlay = Control.new()
	info_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	info_overlay.visible = false
	info_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	info_canvas.add_child(info_overlay)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.0, 0.0, 0.0, 0.82)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	info_overlay.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	info_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520.0, 460.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	layout.add_child(tabs)

	_add_info_tab(tabs, "STORY", _show_story_tab)
	_add_info_tab(tabs, "HOW TO PLAY", _show_how_to_play_tab)
	_add_info_tab(tabs, "KEYBINDS", _show_keybinds_tab)

	info_content = VBoxContainer.new()
	info_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_content.alignment = BoxContainer.ALIGNMENT_CENTER
	info_content.add_theme_constant_override("separation", 7)
	layout.add_child(info_content)

	var close_button := Button.new()
	close_button.text = "CLOSE"
	close_button.custom_minimum_size = Vector2(160.0, 42.0)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.add_theme_font_size_override("font_size", 18)
	close_button.pressed.connect(_close_info_menu)
	layout.add_child(close_button)


func _add_info_tab(parent: HBoxContainer, label_text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(0.0, 44.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(callback)
	parent.add_child(button)


func _open_info_menu() -> void:
	_show_story_tab()
	info_overlay.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_info_menu() -> void:
	info_overlay.visible = false


func _clear_info_content() -> void:
	for child in info_content.get_children():
		info_content.remove_child(child)
		child.queue_free()


func _show_story_tab() -> void:
	_clear_info_content()


func _show_how_to_play_tab() -> void:
	_clear_info_content()


func _show_keybinds_tab() -> void:
	_clear_info_content()
	_add_info_label("CONTROLS", 27)
	_add_info_label("WASD  -  Move", 20)
	_add_info_label("Mouse  -  Look around", 20)
	_add_info_label("Space  -  Jump", 20)
	_add_info_label("Shift  -  Sprint", 20)
	_add_info_label("1-4  -  Select weapon slot", 20)
	_add_info_label("E  -  Pick up weapon", 20)
	_add_info_label("G  -  Drop weapon", 20)
	_add_info_label("F  -  Interact with shop", 20)
	_add_info_label("Esc  -  Resume / pause", 20)


func _add_info_label(value: String, font_size: int) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	info_content.add_child(label)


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
