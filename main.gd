extends Node2D

@onready var ip_input: LineEdit = $IPInput
@onready var status_label: Label = $Status

var info_canvas: CanvasLayer
var info_overlay: Control
var info_content: VBoxContainer
var story_language_button: Button
var story_label: Label
var how_to_play_language_button: Button
var how_to_play_label: Label
var story_is_farsi := false
var how_to_play_is_farsi := false


const STORY_ENGLISH := "The humans have become obsessed with 'apple juice,' drinking it every hour of the day—even while they sleep.\n\nTo fight back, the Apple Kingdom has taken matters into its own hands. It has gathered armies of Applings (young apples) and sent them to the Orange Kingdom to extract its juice.\n\nThey believe that if they sell enough orange juice, they might be able to save their kind. The Appling who collects the most orange juice gets promoted.\n\nYou play as a young Appling, but be careful: both foe and ally are dangerous. One is trying to survive; the other is trying to eliminate the competition."

const STORY_FARSI := "انسان‌ها به «آب‌سیب» اعتیاد پیدا کرده‌اند و هر ساعت از شبانه‌روز آن را می‌نوشند؛ حتی وقتی خواب هستند.\\n\\nبرای مقابله با این وضعیت، پادشاهی سیب دست به کار شده است. آن‌ها ارتش‌هایی از اپلینگ‌ها (سیب‌های جوان) گردآوری کرده و به پادشاهی پرتقال فرستاده‌اند تا آب‌پرتقال آن‌ها را استخراج کنند.\\n\\nآن‌ها فکر می‌کنند اگر به‌اندازهٔ کافی آب‌پرتقال بفروشند، شاید بتوانند نسل خود را نجات دهند. اپلینگی که بیشترین مقدار آب‌پرتقال را جمع‌آوری کند، ترفیع می‌گیرد.\\n\\nشما در نقش یک اپلینگ جوان بازی می‌کنید؛ اما مراقب باشید، چون هم دشمن و هم متحد خطرناک‌اند. یکی برای زنده ماندن تلاش می‌کند و دیگری برای حذف رقیب."

const HOW_TO_PLAY_ENGLISH := "PLAYING WITH FRIENDS\\nTo play with your friends: \\n1. Make sure everyone is connected to the same network.\\n2. One player clicks \\"Play local\\" to host the game.\\n3. Once the host is in the game, the other player clicks \\"Join LAN\\" and connects using the host's IP address.\\n\\nThat's it! Follow these steps in order. If something goes wrong, both players should close the game and reopen it.\\n\\nWHAT TO DO\\nYou start with some money and have 5 minutes to play.\\n\\nThere is a shop in your base. Use it to buy weapons and upgrades. You can also kill oranges to collect orange juice, then sell it at the shop to earn money.\\n\\nGOALS\\nThere are three objectives: \\n1. Get more kills than the other player.\\n2. Sell more orange juice than the other player.\\n3. Have more money than the other player when the game ends.\\n\\nGAME MECHANICS\\nYou can drop your weapons and pick them up again.\\n\\nWhen you die, you lose half your money and drop your items. If another player kills you, they receive the money you lose."

const HOW_TO_PLAY_FARSI := "بازی با دوستان\\nبرای بازی کردن با دوستانتان: \\n۱. مطمئن شوید همه به یک شبکهٔ اینترنتی متصل هستید.\\n۲. یکی از بازیکنان روی گزینهٔ \\"Play local\\" کلیک می‌کند تا میزبان بازی شود.\\n۳. وقتی بازیکن میزبان وارد بازی شد، بازیکن دیگر روی گزینهٔ \\"Join LAN\\" کلیک می‌کند و با وارد کردن آدرس IP میزبان به بازی متصل می‌شود.\\n\\nتمام شد! این مراحل را دقیقاً به همین ترتیب انجام دهید. اگر مشکلی پیش آمد، هر دو بازیکن باید بازی را ببندند و دوباره باز کنند.\\n\\nچه کاری باید انجام دهید؟\\nشما بازی را با مقداری پول شروع می‌کنید و ۵ دقیقه فرصت دارید.\\n\\nدر پایگاه شما یک فروشگاه وجود دارد. از آن برای خرید سلاح و ارتقاها استفاده کنید. همچنین می‌توانید پرتقال‌ها را از بین ببرید تا آب‌پرتقال به دست آورید و سپس آن را در فروشگاه بفروشید تا پول کسب کنید.\\n\\nاهداف بازی\\nسه هدف وجود دارد: \\n۱. تعداد کشتارهای شما از بازیکن دیگر بیشتر باشد.\\n۲. بیشتر از بازیکن دیگر آب‌پرتقال بفروشید.\\n۳. در پایان بازی پول بیشتری از بازیکن دیگر داشته باشید.\\n\\nمکانیک‌های بازی\\nمی‌توانید سلاح‌هایتان را روی زمین بیندازید و دوباره بردارید.\\n\\nوقتی می‌میرید، نیمی از پولتان را از دست می‌دهید و آیتم‌هایتان روی زمین می‌افتند. اگر بازیکن دیگری شما را بکشد، پولی را که از دست داده‌اید دریافت می‌کند."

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

	story_language_button = Button.new()
	story_language_button.text = "فارسی"
	story_language_button.custom_minimum_size = Vector2(110.0, 38.0)
	story_language_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	story_language_button.add_theme_font_size_override("font_size", 17)
	story_language_button.pressed.connect(_toggle_story_language)
	info_content.add_child(story_language_button)

	story_label = Label.new()
	story_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	story_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_label.add_theme_font_size_override("font_size", 17)
	info_content.add_child(story_label)

	_update_story_language()


func _toggle_story_language() -> void:
	story_is_farsi = not story_is_farsi
	_update_story_language()


func _update_story_language() -> void:
	if story_label == null or story_language_button == null:
		return

	if story_is_farsi:
		story_language_button.text = "English"
		story_label.text = STORY_FARSI
		story_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		story_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	else:
		story_language_button.text = "فارسی"
		story_label.text = STORY_ENGLISH
		story_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		story_label.layout_direction = Control.LAYOUT_DIRECTION_LTR


func _show_how_to_play_tab() -> void:
	_clear_info_content()

	how_to_play_language_button = Button.new()
	how_to_play_language_button.text = "فارسی"
	how_to_play_language_button.custom_minimum_size = Vector2(110.0, 38.0)
	how_to_play_language_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	how_to_play_language_button.add_theme_font_size_override("font_size", 17)
	how_to_play_language_button.pressed.connect(_toggle_how_to_play_language)
	info_content.add_child(how_to_play_language_button)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	info_content.add_child(scroll)

	how_to_play_label = Label.new()
	how_to_play_label.custom_minimum_size = Vector2(0.0, 700.0)
	how_to_play_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	how_to_play_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how_to_play_label.add_theme_font_size_override("font_size", 16)
	scroll.add_child(how_to_play_label)

	_update_how_to_play_language()


func _toggle_how_to_play_language() -> void:
	how_to_play_is_farsi = not how_to_play_is_farsi
	_update_how_to_play_language()


func _update_how_to_play_language() -> void:
	if how_to_play_label == null or how_to_play_language_button == null:
		return

	if how_to_play_is_farsi:
		how_to_play_language_button.text = "English"
		how_to_play_label.text = HOW_TO_PLAY_FARSI
		how_to_play_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		how_to_play_label.layout_direction = Control.LAYOUT_DIRECTION_RTL
	else:
		how_to_play_language_button.text = "فارسی"
		how_to_play_label.text = HOW_TO_PLAY_ENGLISH
		how_to_play_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		how_to_play_label.layout_direction = Control.LAYOUT_DIRECTION_LTR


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
