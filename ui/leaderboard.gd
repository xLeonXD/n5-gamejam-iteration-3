extends Control

const PANEL_WIDTH: float = 430.0

var rows_container: VBoxContainer


func _ready() -> void:
	_build_interface()
	GameManager.player_resources_changed.connect(_refresh)
	_refresh(-1)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		visible = not visible
		get_viewport().set_input_as_handled()


func _build_interface() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.045, 0.06, 0.9)
	panel_style.border_color = Color(1.0, 0.48, 0.12, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	margin.add_child(content)

	var title := Label.new()
	title.text = "SERVER LEADERBOARD"
	title.add_theme_color_override("font_color", Color(1.0, 0.55, 0.2))
	title.add_theme_font_size_override("font_size", 28)
	content.add_child(title)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	content.add_child(header)
	_add_column(header, "PLAYER", 0.25, Color(0.72, 0.76, 0.82), 18)
	_add_column(header, "MONEY", 0.20, Color(0.72, 0.76, 0.82), 16)
	_add_column(header, "ORANGE JUICE", 0.35, Color(0.72, 0.76, 0.82), 16)
	_add_column(header, "KILLS", 0.15, Color(0.72, 0.76, 0.82), 16)

	var separator := HSeparator.new()
	content.add_child(separator)

	rows_container = VBoxContainer.new()
	rows_container.add_theme_constant_override("separation", 5)
	content.add_child(rows_container)


func _add_column(
	parent: HBoxContainer,
	text_value: String,
	width_ratio: float,
	color: Color,
	font_size: int = 18
) -> void:
	var label := Label.new()
	label.text = text_value
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = PANEL_WIDTH * width_ratio
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)


func _refresh(_player_id: int) -> void:
	if rows_container == null:
		return

	for child in rows_container.get_children():
		child.queue_free()

	var player_ids: Array[int] = GameManager.get_player_ids()
	if player_ids.is_empty():
		var empty_label := Label.new()
		empty_label.text = "Waiting for players..."
		empty_label.add_theme_color_override("font_color", Color(0.7, 0.73, 0.78))
		empty_label.add_theme_font_size_override("font_size", 18)
		rows_container.add_child(empty_label)
		return

	for player_id in player_ids:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		rows_container.add_child(row)

		_add_column(row, GameManager.get_player_display_name(player_id), 0.25, Color(0.92, 0.94, 0.97))
		_add_column(row, "$%d" % GameManager.get_money(player_id), 0.20, Color(0.55, 0.86, 0.58))
		_add_column(
			row,
			"%d / %d" % [
				GameManager.get_orange_juice(player_id),
				GameManager.get_orange_juice_limit(player_id)
			],
			0.35,
			Color(1.0, 0.68, 0.3)
		)
		_add_column(row, "%d" % GameManager.get_kills(player_id), 0.15, Color(1.0, 0.55, 0.2))
