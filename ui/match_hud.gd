extends Control

var timer_label: Label
var results_screen: Control
var results_content: VBoxContainer
var pause_screen: Control
var pause_content: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_timer()
	_build_results()
	_build_pause_menu()


func _build_timer() -> void:
	timer_label = Label.new()
	timer_label.anchor_left = 0.5
	timer_label.anchor_right = 0.5
	timer_label.offset_left = -100.0
	timer_label.offset_right = 100.0
	timer_label.offset_top = 24.0
	timer_label.offset_bottom = 76.0
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer_label.add_theme_font_size_override("font_size", 42)
	timer_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	add_child(timer_label)
	set_time_left(600)


func _build_results() -> void:
	results_screen = Control.new()
	results_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	results_screen.visible = false
	results_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(results_screen)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.0, 0.0, 0.0, 0.82)
	results_screen.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	results_screen.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680.0, 470.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	results_content = VBoxContainer.new()
	results_content.alignment = BoxContainer.ALIGNMENT_CENTER
	results_content.add_theme_constant_override("separation", 14)
	margin.add_child(results_content)


func set_time_left(seconds: int) -> void:
	if timer_label == null:
		return
	var safe_seconds: int = maxi(seconds, 0)
	timer_label.text = "%02d:%02d" % [safe_seconds / 60, safe_seconds % 60]


func show_results(results: Dictionary) -> void:
	pause_screen.visible = false
	timer_label.visible = false
	for child in results_content.get_children():
		child.queue_free()

	_add_result_label("MATCH OVER", 42, Color(1.0, 0.62, 0.25))
	_add_result_label("Money: " + str(results.get("money", "No winner")), 25, Color(0.9, 0.92, 0.96))
	_add_result_label("Kills: " + str(results.get("kills", "No winner")), 25, Color(0.9, 0.92, 0.96))
	_add_result_label("Oranges sold: " + str(results.get("oranges", "No winner")), 25, Color(0.9, 0.92, 0.96))
	_add_result_label("WINNER: " + str(results.get("overall", "No overall winner")), 34, Color(1.0, 0.82, 0.3))
	var menu_button := Button.new()
	menu_button.text = "QUIT TO MENU"
	menu_button.custom_minimum_size = Vector2(280.0, 54.0)
	menu_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu_button.pressed.connect(_exit_to_main_menu)
	results_content.add_child(menu_button)
	results_screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _add_result_label(value: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	results_content.add_child(label)


func _build_pause_menu() -> void:
	pause_screen = Control.new()
	pause_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_screen.visible = false
	pause_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(pause_screen)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.0, 0.0, 0.0, 0.78)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_screen.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_screen.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(580.0, 650.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)

	pause_content = VBoxContainer.new()
	pause_content.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_content.add_theme_constant_override("separation", 17)
	margin.add_child(pause_content)
	_show_pause_options()


func _show_pause_options() -> void:
	for child in pause_content.get_children():
		child.queue_free()

	_add_pause_label("PAUSED", 48)
	_add_pause_button("RESUME", close_pause_menu)
	_add_pause_button("CONTROLS", _show_controls)
	_add_pause_button("EXIT TO MAIN MENU", _exit_to_main_menu)


func _show_controls() -> void:
	for child in pause_content.get_children():
		child.queue_free()

	_add_pause_label("CONTROLS", 44)
	_add_pause_label("WASD  -  Move", 27)
	_add_pause_label("Mouse  -  Look around", 27)
	_add_pause_label("Space  -  Jump", 27)
	_add_pause_label("Shift  -  Sprint", 27)
	_add_pause_label("1-4  -  Select weapon slot", 27)
	_add_pause_label("E  -  Pick up weapon", 27)
	_add_pause_label("G  -  Drop weapon", 27)
	_add_pause_label("F  -  Interact with shop", 27)
	_add_pause_label("Esc  -  Resume / pause", 27)
	_add_pause_button("BACK", _show_pause_options)


func _add_pause_label(value: String, font_size: int) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	pause_content.add_child(label)


func _add_pause_button(value: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(380.0, 62.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 25)
	button.pressed.connect(callback)
	pause_content.add_child(button)


func open_pause_menu() -> void:
	if results_screen.visible:
		return
	_show_pause_options()
	pause_screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_pause_menu() -> void:
	pause_screen.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_pause_menu_open() -> bool:
	return pause_screen != null and pause_screen.visible


func _exit_to_main_menu() -> void:
	NetworkManager.disconnect_game()
	NetworkManager.sandbox_mode = false
	get_tree().change_scene_to_file("res://main.tscn")
