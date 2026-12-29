extends Control

var timer_label: Label
var results_screen: Control
var results_content: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_timer()
	_build_results()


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
	timer_label.add_theme_font_size_override("font_size", 34)
	timer_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	add_child(timer_label)
	set_time_left(300)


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
	panel.custom_minimum_size = Vector2(560.0, 390.0)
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
	timer_label.visible = false
	for child in results_content.get_children():
		child.queue_free()

	_add_result_label("MATCH OVER", 34, Color(1.0, 0.62, 0.25))
	_add_result_label("Money: " + str(results.get("money", "No winner")), 20, Color(0.9, 0.92, 0.96))
	_add_result_label("Kills: " + str(results.get("kills", "No winner")), 20, Color(0.9, 0.92, 0.96))
	_add_result_label("Oranges sold: " + str(results.get("oranges", "No winner")), 20, Color(0.9, 0.92, 0.96))
	_add_result_label("WINNER: " + str(results.get("overall", "No overall winner")), 27, Color(1.0, 0.82, 0.3))
	results_screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _add_result_label(value: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	results_content.add_child(label)
