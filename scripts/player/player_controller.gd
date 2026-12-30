extends CharacterBody3D
class_name PlayerController

signal health_changed(current_health: int, maximum_health: int)

@export_group("Movement")
@export var walk_speed: float = 6.0
@export var sprint_speed: float = 9.0
@export var acceleration: float = 20.0
@export var deceleration: float = 25.0
@export var jump_velocity: float = 5.0
@export var mouse_sensitivity: float = 0.002
@export var gravity: float = 18.0
@export var network_update_rate: float = 1.0 / 30.0

@export_group("Health")
@export_range(1, 1000, 1) var max_health: int = 100

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var weapon_holder: Node3D = $Head/Camera3D/WeaponHolder
@onready var world_weapon_holder: Node3D = $Head/WorldWeaponHolder
@onready var inventory: PlayerInventory = $Inventory
@onready var ammo_hud: CanvasLayer = $AmmoHUD
@onready var match_hud: Control = $AmmoHUD/MatchHUD
@onready var health_bar: ProgressBar = $AmmoHUD/HealthBar
@onready var health_label: Label = $AmmoHUD/HealthLabel
@onready var body_mesh: Node3D = $BodyMesh
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var look_pitch: float = 0.0
var network_timer: float = 0.0
const REMOTE_INTERPOLATION_DELAY: float = 0.1
const MAX_REMOTE_EXTRAPOLATION: float = 0.05
var remote_snapshots: Array[Dictionary] = []
var current_health: int = 100
var is_dead: bool = false
var death_screen: Control
var death_message: Label
var computer_open: bool = false
var computer_screen: Control
var computer_money_label: Label
var computer_juice_label: Label
var sell_juice_button: Button
var sell_description_label: Label
var shop_status_label: Label
var shop_buttons: Dictionary = {}
var upgrade_buttons: Dictionary = {}
var sandbox_health_input: SpinBox
var sandbox_money_input: SpinBox
var sandbox_juice_input: SpinBox

const SHOP_WEAPONS: Array[Dictionary] = [
	{"id": &"g34", "name": "Handgun", "category": "G34", "price": 10},
	{"id": &"melee_knife", "name": "Knife", "category": "Melee", "price": 5},
	{"id": &"melee_karambit", "name": "Karambit", "category": "Melee", "price": 15},
	{"id": &"melee_hatchet", "name": "Hatchet", "category": "Melee", "price": 15},
	{"id": &"pistollo_77", "name": "Pistollo", "category": "Assault rifle", "price": 50},
	{"id": &"franchi_spas_12", "name": "SPAS-12", "category": "Shotgun", "price": 30},
	{"id": &"ks_23", "name": "KS-23", "category": "Shotgun", "price": 75},
	{"id": &"sniper_hera_h6", "name": "Sniper", "category": "Sniper rifle", "price": 75},
	{"id": &"healing_orange_juice_can", "name": "Healing Orange Juice Can", "category": "Healing", "price": 20}
]


const SHOP_UPGRADES: Array[Dictionary] = [
	{"id": &"health_50", "name": "+50 Maximum HP", "description": "Adds 50 to maximum and current HP.", "price": 30, "type": &"health", "value": 50},
	{"id": &"juice_capacity_100", "name": "+100 Orange Juice Capacity", "description": "Adds 100 to your orange juice capacity.", "price": 20, "type": &"juice_capacity", "value": 100},
	{"id": &"juice_sell_2", "name": "Orange Juice Sale: $2 / 10", "description": "Sell each 10 orange juice for $2.", "price": 20, "type": &"sell_rate", "value": 2},
	{"id": &"health_25_a", "name": "+25 Maximum HP", "description": "Adds 25 to maximum and current HP.", "price": 200, "type": &"health", "value": 25},
	{"id": &"juice_capacity_200", "name": "+200 Orange Juice Capacity", "description": "Adds 200 to your orange juice capacity.", "price": 60, "type": &"juice_capacity", "value": 200},
	{"id": &"juice_sell_5", "name": "Orange Juice Sale: $5 / 10", "description": "Sell each 10 orange juice for $5.", "price": 80, "type": &"sell_rate", "value": 5},
	{"id": &"health_25_b", "name": "+25 Maximum HP", "description": "Adds 25 to maximum and current HP.", "price": 400, "type": &"health", "value": 25},
	{"id": &"juice_capacity_300", "name": "+300 Orange Juice Capacity", "description": "Adds 300 to your orange juice capacity.", "price": 200, "type": &"juice_capacity", "value": 300},
	{"id": &"juice_sell_8", "name": "Orange Juice Sale: $8 / 10", "description": "Sell each 10 orange juice for $8.", "price": 130, "type": &"sell_rate", "value": 8}
]


func _ready() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)
	_update_health_hud()

	var is_local_player: bool = is_multiplayer_authority()
	camera.current = is_local_player
	weapon_holder.visible = is_local_player
	world_weapon_holder.visible = not is_local_player
	ammo_hud.visible = is_local_player
	_set_dead_visuals(false)

	if is_local_player:
		_build_death_screen()
		_build_computer_screen()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	if is_multiplayer_authority() or remote_snapshots.is_empty():
		return

	_update_remote_transform()


func _update_remote_transform() -> void:
	var render_time: float = float(Time.get_ticks_usec()) / 1000000.0 - REMOTE_INTERPOLATION_DELAY

	while remote_snapshots.size() > 2 and float(remote_snapshots[1]["time"]) <= render_time:
		remote_snapshots.pop_front()

	if remote_snapshots.size() == 1:
		_apply_remote_snapshot(remote_snapshots[0])
		return

	var older: Dictionary = remote_snapshots[0]
	var newer: Dictionary = remote_snapshots[1]
	var older_time: float = float(older["time"])
	var newer_time: float = float(newer["time"])
	var sample_duration: float = maxf(newer_time - older_time, 0.0001)
	var older_position: Vector3 = older["position"]
	var newer_position: Vector3 = newer["position"]
	var older_yaw: float = float(older["yaw"])
	var newer_yaw: float = float(newer["yaw"])
	var older_pitch: float = float(older["pitch"])
	var newer_pitch: float = float(newer["pitch"])

	if render_time <= newer_time:
		var weight: float = clampf((render_time - older_time) / sample_duration, 0.0, 1.0)
		global_position = older_position.lerp(newer_position, weight)
		rotation.y = lerp_angle(older_yaw, newer_yaw, weight)
		head.rotation.x = lerpf(older_pitch, newer_pitch, weight)
		return

	# Briefly extrapolate through small packet gaps instead of freezing in place.
	var extrapolation: float = minf(render_time - newer_time, MAX_REMOTE_EXTRAPOLATION)
	var position_velocity: Vector3 = (newer_position - older_position) / sample_duration
	var yaw_velocity: float = angle_difference(older_yaw, newer_yaw) / sample_duration
	var pitch_velocity: float = (newer_pitch - older_pitch) / sample_duration
	global_position = newer_position + position_velocity * extrapolation
	rotation.y = newer_yaw + yaw_velocity * extrapolation
	head.rotation.x = clampf(newer_pitch + pitch_velocity * extrapolation, deg_to_rad(-85.0), deg_to_rad(85.0))


func _apply_remote_snapshot(snapshot: Dictionary) -> void:
	global_position = snapshot["position"]
	rotation.y = float(snapshot["yaw"])
	head.rotation.x = float(snapshot["pitch"])


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return

	if computer_open:
		if event.is_action_pressed("ui_cancel"):
			_close_computer()
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_cancel"):
		if bool(match_hud.call("is_pause_menu_open")):
			match_hud.call("close_pause_menu")
		else:
			match_hud.call("open_pause_menu")
		velocity = Vector3.ZERO
		get_viewport().set_input_as_handled()
		return

	if is_dead or bool(match_hud.call("is_pause_menu_open")):
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			inventory.select_slot(event.keycode - KEY_1)
		elif event.keycode == KEY_E:
			_request_pickup()
		elif event.keycode == KEY_G:
			_request_drop()
		elif event.keycode == KEY_F:
			_try_open_computer()

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		look_pitch = clampf(
			look_pitch - event.relative.y * mouse_sensitivity,
			deg_to_rad(-85.0),
			deg_to_rad(85.0)
		)
		head.rotation.x = look_pitch

	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _try_open_computer() -> void:
	if _is_near_computer():
		_open_computer()


func _build_computer_screen() -> void:
	computer_screen = Control.new()
	computer_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	computer_screen.visible = false
	computer_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	ammo_hud.add_child(computer_screen)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.005, 0.01, 0.02, 0.88)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	computer_screen.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	computer_screen.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1200.0, 820.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	margin.add_child(content)

	var heading := Label.new()
	heading.text = "SHOP"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 48)
	content.add_child(heading)

	var wallet_row := HBoxContainer.new()
	wallet_row.alignment = BoxContainer.ALIGNMENT_CENTER
	wallet_row.add_theme_constant_override("separation", 48)
	content.add_child(wallet_row)

	computer_money_label = Label.new()
	computer_money_label.add_theme_font_size_override("font_size", 28)
	wallet_row.add_child(computer_money_label)
	computer_juice_label = Label.new()
	computer_juice_label.add_theme_font_size_override("font_size", 28)
	wallet_row.add_child(computer_juice_label)

	var tabs := TabContainer.new()
	tabs.add_theme_font_size_override("font_size", 24)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(tabs)

	var sell_tab := VBoxContainer.new()
	sell_tab.name = "Sell Orange Juice"
	sell_tab.add_theme_constant_override("separation", 16)
	tabs.add_child(sell_tab)

	sell_description_label = Label.new()
	sell_description_label.text = "Sell orange juice in batches of 10. Current payout: $%d per batch." % GameManager.get_orange_juice_sell_rate(get_multiplayer_authority())
	sell_description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sell_description_label.add_theme_font_size_override("font_size", 24)
	sell_tab.add_child(sell_description_label)

	sell_juice_button = Button.new()
	sell_juice_button.text = "SELL 10 ORANGE JUICE  —  $%d" % GameManager.get_orange_juice_sell_rate(get_multiplayer_authority())
	sell_juice_button.custom_minimum_size = Vector2(430.0, 76.0)
	sell_juice_button.add_theme_font_size_override("font_size", 24)
	sell_juice_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sell_juice_button.pressed.connect(_request_sell_juice)
	sell_tab.add_child(sell_juice_button)

	var shop_tab := VBoxContainer.new()
	shop_tab.name = "Buy Weapons"
	shop_tab.add_theme_constant_override("separation", 8)
	tabs.add_child(shop_tab)

	var shop_hint := Label.new()
	shop_hint.text = "Purchased weapons spawn on the ground beside the shop. Press E to pick one up."
	shop_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_hint.add_theme_font_size_override("font_size", 20)
	shop_tab.add_child(shop_hint)

	var weapon_scroll := ScrollContainer.new()
	weapon_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop_tab.add_child(weapon_scroll)

	var weapon_list := VBoxContainer.new()
	weapon_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapon_list.add_theme_constant_override("separation", 6)
	weapon_scroll.add_child(weapon_list)

	var sorted_weapons: Array[Dictionary] = SHOP_WEAPONS.duplicate()
	sorted_weapons.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["price"]) < int(b["price"])
	)
	for weapon_info: Dictionary in sorted_weapons:
		var weapon_id: StringName = StringName(weapon_info["id"])
		var entry := HBoxContainer.new()
		entry.custom_minimum_size = Vector2(0.0, 82.0)
		weapon_list.add_child(entry)

		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_child(details)

		var weapon_name := Label.new()
		weapon_name.text = str(weapon_info["name"])
		weapon_name.add_theme_font_size_override("font_size", 28)
		details.add_child(weapon_name)

		var weapon_category := Label.new()
		weapon_category.text = "%s  •  $%d" % [str(weapon_info["category"]), int(weapon_info["price"])]
		weapon_category.add_theme_font_size_override("font_size", 22)
		details.add_child(weapon_category)

		var buy_button := Button.new()
		buy_button.text = "BUY"
		buy_button.custom_minimum_size = Vector2(160.0, 62.0)
		buy_button.add_theme_font_size_override("font_size", 22)
		buy_button.pressed.connect(_request_weapon_purchase.bind(weapon_id))
		entry.add_child(buy_button)
		shop_buttons[weapon_id] = buy_button

	shop_status_label = Label.new()
	shop_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_tab.add_child(shop_status_label)

	var upgrades_tab := VBoxContainer.new()
	upgrades_tab.name = "Upgrades"
	upgrades_tab.add_theme_constant_override("separation", 6)
	tabs.add_child(upgrades_tab)

	var upgrade_scroll := ScrollContainer.new()
	upgrade_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	upgrades_tab.add_child(upgrade_scroll)

	var upgrade_list := VBoxContainer.new()
	upgrade_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upgrade_list.add_theme_constant_override("separation", 8)
	upgrade_scroll.add_child(upgrade_list)

	for upgrade_info: Dictionary in SHOP_UPGRADES:
		var upgrade_entry := HBoxContainer.new()
		upgrade_entry.custom_minimum_size = Vector2(0.0, 88.0)
		upgrade_list.add_child(upgrade_entry)

		var upgrade_details := VBoxContainer.new()
		upgrade_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		upgrade_entry.add_child(upgrade_details)

		var upgrade_name := Label.new()
		upgrade_name.text = str(upgrade_info["name"])
		upgrade_name.add_theme_font_size_override("font_size", 27)
		upgrade_details.add_child(upgrade_name)

		var upgrade_description := Label.new()
		upgrade_description.text = "%s  •  $%d" % [str(upgrade_info["description"]), int(upgrade_info["price"])]
		upgrade_description.add_theme_font_size_override("font_size", 20)
		upgrade_details.add_child(upgrade_description)

		var upgrade_button := Button.new()
		upgrade_button.text = "BUY"
		upgrade_button.custom_minimum_size = Vector2(160.0, 62.0)
		upgrade_button.add_theme_font_size_override("font_size", 22)
		upgrade_button.pressed.connect(_request_upgrade_purchase.bind(StringName(upgrade_info["id"])))
		upgrade_entry.add_child(upgrade_button)
		upgrade_buttons[StringName(upgrade_info["id"])] = upgrade_button

	if NetworkManager.sandbox_mode:
		_build_sandbox_tab(tabs)

	var close_button := Button.new()
	close_button.text = "CLOSE"
	close_button.custom_minimum_size = Vector2(210.0, 64.0)
	close_button.add_theme_font_size_override("font_size", 22)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(_close_computer)
	content.add_child(close_button)

	GameManager.player_resources_changed.connect(_on_computer_resources_changed)
	_refresh_computer_ui()


func _build_sandbox_tab(tabs: TabContainer) -> void:
	var sandbox_tab := VBoxContainer.new()
	sandbox_tab.name = "Sandbox"
	sandbox_tab.add_theme_constant_override("separation", 18)
	tabs.add_child(sandbox_tab)

	var description := Label.new()
	description.text = "Change your sandbox player values directly."
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sandbox_tab.add_child(description)
	health_changed.connect(_on_sandbox_health_changed)

	sandbox_health_input = _add_sandbox_value_row(
		sandbox_tab, "Health", current_health, float(max_health), _set_sandbox_health, 1.0
	)
	sandbox_money_input = _add_sandbox_value_row(
		sandbox_tab, "Money", GameManager.get_money(get_multiplayer_authority()),
		1000000.0, _set_sandbox_money
	)
	sandbox_juice_input = _add_sandbox_value_row(
		sandbox_tab, "Orange Juice", GameManager.get_orange_juice(get_multiplayer_authority()),
		float(GameManager.get_orange_juice_limit(get_multiplayer_authority())), _set_sandbox_juice
	)


func _add_sandbox_value_row(
	parent: VBoxContainer,
	label_text: String,
	initial_value: int,
	maximum: float,
	setter: Callable,
	minimum: float = 0.0
) -> SpinBox:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0.0, 68.0)
	parent.add_child(row)

	var value_label := Label.new()
	value_label.text = label_text
	value_label.custom_minimum_size = Vector2(225.0, 0.0)
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value_label)

	var value_input := SpinBox.new()
	value_input.min_value = minimum
	value_input.max_value = maxf(maximum, minimum)
	value_input.step = 1.0
	value_input.value = clampf(float(initial_value), minimum, value_input.max_value)
	value_input.custom_minimum_size = Vector2(190.0, 0.0)
	row.add_child(value_input)

	var set_button := Button.new()
	set_button.text = "SET"
	set_button.custom_minimum_size = Vector2(115.0, 48.0)
	set_button.pressed.connect(setter.bind(value_input))
	row.add_child(set_button)

	return value_input


func _on_sandbox_health_changed(_new_health: int, _new_max_health: int) -> void:
	_refresh_sandbox_controls()


func _refresh_sandbox_controls() -> void:
	if not NetworkManager.sandbox_mode:
		return

	if is_instance_valid(sandbox_health_input):
		sandbox_health_input.max_value = float(max_health)
		sandbox_health_input.value = clampf(float(current_health), 1.0, float(max_health))
	if is_instance_valid(sandbox_money_input):
		sandbox_money_input.value = float(GameManager.get_money(get_multiplayer_authority()))
	if is_instance_valid(sandbox_juice_input):
		sandbox_juice_input.max_value = float(GameManager.get_orange_juice_limit(get_multiplayer_authority()))
		sandbox_juice_input.value = float(GameManager.get_orange_juice(get_multiplayer_authority()))


func _set_sandbox_health(value_input: SpinBox) -> void:
	if not NetworkManager.sandbox_mode or not multiplayer.is_server() or is_dead:
		return

	current_health = clampi(int(value_input.value), 1, max_health)
	_update_health_hud()
	health_changed.emit(current_health, max_health)
	_refresh_sandbox_controls()


func _set_sandbox_money(value_input: SpinBox) -> void:
	if not NetworkManager.sandbox_mode or not multiplayer.is_server():
		return
	GameManager.set_money(get_multiplayer_authority(), int(value_input.value))


func _set_sandbox_juice(value_input: SpinBox) -> void:
	if not NetworkManager.sandbox_mode or not multiplayer.is_server():
		return
	GameManager.set_orange_juice(get_multiplayer_authority(), int(value_input.value))


func _refresh_computer_ui() -> void:
	var player_id: int = get_multiplayer_authority()
	computer_money_label.text = "MONEY: $%d" % GameManager.get_money(player_id)
	computer_juice_label.text = "ORANGE JUICE: %d / %d" % [
		GameManager.get_orange_juice(player_id),
		GameManager.get_orange_juice_limit(player_id)
	]
	sell_description_label.text = "Sell orange juice in batches of 10. Current payout: $%d per batch." % GameManager.get_orange_juice_sell_rate(player_id)
	sell_juice_button.text = "SELL 10 ORANGE JUICE  —  $%d" % GameManager.get_orange_juice_sell_rate(player_id)
	sell_juice_button.disabled = GameManager.get_orange_juice(player_id) < 10

	for weapon_info: Dictionary in SHOP_WEAPONS:
		var weapon_id: StringName = StringName(weapon_info["id"])
		var buy_button: Button = shop_buttons[weapon_id]
		buy_button.disabled = GameManager.get_money(player_id) < int(weapon_info["price"])

	for upgrade_info: Dictionary in SHOP_UPGRADES:
		var upgrade_id: StringName = StringName(upgrade_info["id"])
		var upgrade_button: Button = upgrade_buttons[upgrade_id]
		var already_owned: bool = GameManager.has_upgrade(player_id, upgrade_id)
		upgrade_button.disabled = already_owned or GameManager.get_money(player_id) < int(upgrade_info["price"])
		upgrade_button.text = "OWNED" if already_owned else "BUY"

	_refresh_sandbox_controls()


func _on_computer_resources_changed(player_id: int) -> void:
	if player_id == get_multiplayer_authority() and computer_money_label != null:
		_refresh_computer_ui()


func _request_sell_juice() -> void:
	if multiplayer.is_server():
		_server_sell_juice(get_multiplayer_authority())
	else:
		request_sell_juice.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func request_sell_juice() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != get_multiplayer_authority():
		return
	_server_sell_juice(sender_id)


func _server_sell_juice(player_id: int) -> void:
	if not multiplayer.is_server() or is_dead or not _is_near_computer():
		return
	GameManager.sell_orange_juice(player_id)


func _request_weapon_purchase(weapon_id: StringName) -> void:
	if multiplayer.is_server():
		_server_buy_weapon(get_multiplayer_authority(), weapon_id)
	else:
		request_weapon_purchase.rpc_id(1, weapon_id)


@rpc("any_peer", "call_remote", "reliable")
func request_weapon_purchase(weapon_id: StringName) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != get_multiplayer_authority() or not _is_near_computer():
		return
	_server_buy_weapon(sender_id, weapon_id)


func _server_buy_weapon(player_id: int, weapon_id: StringName) -> void:
	if not multiplayer.is_server() or is_dead or not _is_near_computer():
		return

	var price: int = -1
	for weapon_info: Dictionary in SHOP_WEAPONS:
		if StringName(weapon_info["id"]) == weapon_id:
			price = int(weapon_info["price"])
			break
	if price < 0:
		return

	var weapon_template: WeaponData = inventory.get_weapon_data(weapon_id)
	if weapon_template == null or not GameManager.spend_money(player_id, price):
		return

	var instance_id: StringName = StringName("%d_shop_%d" % [player_id, Time.get_ticks_usec()])
	var arena: Node = get_tree().current_scene
	if arena == null or not arena.has_method("spawn_shop_weapon"):
		GameManager.add_money(player_id, price)
		return

	arena.call("spawn_shop_weapon", weapon_id, instance_id, global_position)


func _request_upgrade_purchase(upgrade_id: StringName) -> void:
	if multiplayer.is_server():
		_server_buy_upgrade(get_multiplayer_authority(), upgrade_id)
	else:
		request_upgrade_purchase.rpc_id(1, upgrade_id)


@rpc("any_peer", "call_remote", "reliable")
func request_upgrade_purchase(upgrade_id: StringName) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != get_multiplayer_authority() or not _is_near_computer():
		return
	_server_buy_upgrade(sender_id, upgrade_id)


func _server_buy_upgrade(player_id: int, upgrade_id: StringName) -> void:
	if not multiplayer.is_server() or is_dead or not _is_near_computer():
		return

	for upgrade_info: Dictionary in SHOP_UPGRADES:
		if StringName(upgrade_info["id"]) != upgrade_id:
			continue

		var price: int = int(upgrade_info["price"])
		var effect_type: StringName = StringName(upgrade_info["type"])
		var effect_value: int = int(upgrade_info["value"])
		if not GameManager.purchase_upgrade(player_id, upgrade_id, price, effect_type, effect_value):
			return

		if effect_type == &"health":
			max_health += effect_value
			current_health += effect_value
			_sync_max_health.rpc(max_health, current_health)
			_update_health_hud()
			health_changed.emit(current_health, max_health)
		return


@rpc("any_peer", "call_remote", "reliable")
func _sync_max_health(new_max_health: int, new_current_health: int) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	max_health = new_max_health
	current_health = new_current_health
	_update_health_hud()
	health_changed.emit(current_health, max_health)


func _is_near_computer() -> bool:
	var interactables: Array[Node] = get_tree().get_nodes_in_group("shop_interactable")
	interactables.append_array(get_tree().get_nodes_in_group("computer_interactable"))
	for interactable: Node in interactables:
		if interactable is Node3D and global_position.distance_to((interactable as Node3D).global_position) <= 8.0:
			return true
	return false


func _open_computer() -> void:
	computer_open = true
	velocity = Vector3.ZERO
	computer_screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_computer() -> void:
	computer_open = false
	computer_screen.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _request_pickup() -> void:
	var from: Vector3 = camera.global_position
	var to: Vector3 = from - camera.global_basis.z * 3.5
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.exclude = [get_rid()]

	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return

	var dropped_weapon: DroppedWeapon = hit.get("collider") as DroppedWeapon
	if dropped_weapon == null:
		return

	var arena: Node = get_tree().current_scene
	if arena == null:
		return

	if multiplayer.is_server():
		arena.call("request_pickup", dropped_weapon.name)
	else:
		arena.rpc_id(1, "request_pickup", dropped_weapon.name)


func _request_drop() -> void:
	var arena: Node = get_tree().current_scene
	if arena == null:
		return

	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null:
		return

	var ammo: Vector2i = $WeaponController.get_ammo_for_weapon(weapon)
	if multiplayer.is_server():
		arena.call("request_drop", inventory.active_slot, ammo.x, ammo.y)
	else:
		arena.rpc_id(1, "request_drop", inventory.active_slot, ammo.x, ammo.y)


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority() or is_dead or computer_open or bool(match_hud.call("is_pause_menu_open")):
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input_vector: Vector2 = Input.get_vector(
		"left",
		"right",
		"forward",
		"backward"
	)
	var move_direction: Vector3 = (transform.basis * Vector3(
		input_vector.x,
		0.0,
		input_vector.y
	)).normalized()

	var target_speed: float = sprint_speed if Input.is_action_pressed("run") else walk_speed
	var target_velocity: Vector3 = move_direction * target_speed
	var horizontal_velocity: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var rate: float = acceleration if move_direction != Vector3.ZERO else deceleration
	horizontal_velocity = horizontal_velocity.move_toward(target_velocity, rate * delta)

	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z
	move_and_slide()

	network_timer += delta
	if network_timer >= network_update_rate and not multiplayer.get_peers().is_empty():
		network_timer = 0.0
		sync_state.rpc(global_position, rotation.y, head.rotation.x)


func heal(amount: int) -> bool:
	if not multiplayer.is_server() or is_dead or amount <= 0 or current_health >= max_health:
		return false

	current_health = mini(current_health + amount, max_health)
	_update_health_hud()
	health_changed.emit(current_health, max_health)
	_sync_health.rpc(current_health, 0)
	return true


func apply_damage(amount: float, attacker_id: int = 0) -> void:
	if not multiplayer.is_server() or is_dead or amount <= 0.0:
		return

	current_health = maxi(current_health - int(ceil(amount)), 0)
	is_dead = current_health <= 0
	_update_health_hud()
	health_changed.emit(current_health, max_health)
	_set_dead_visuals(is_dead)

	if is_dead:
		inventory.reset_to_starting_loadout.rpc()
		GameManager.record_player_death(get_multiplayer_authority(), attacker_id)
		_show_death_screen(attacker_id)

	_sync_health.rpc(current_health, attacker_id)
	if is_multiplayer_authority():
		$WeaponController.call("play_local_damage_sound")
	else:
		_play_damage_sound.rpc_id(get_multiplayer_authority())


@rpc("any_peer", "call_remote", "reliable")
func _play_damage_sound() -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	$WeaponController.call("play_local_damage_sound")


func _update_health_hud() -> void:
	if not is_instance_valid(health_bar) or not is_instance_valid(health_label):
		return

	health_bar.max_value = max_health
	health_bar.value = current_health
	health_label.text = "HEALTH  %d / %d" % [current_health, max_health]


@rpc("any_peer", "call_remote", "reliable")
func _sync_health(new_health: int, attacker_id: int = 0) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return

	current_health = clampi(new_health, 0, max_health)
	is_dead = current_health <= 0
	_update_health_hud()
	health_changed.emit(current_health, max_health)
	_set_dead_visuals(is_dead)
	if is_dead:
		_show_death_screen(attacker_id)


func _build_death_screen() -> void:
	death_screen = Control.new()
	death_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_screen.visible = false
	death_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	ammo_hud.add_child(death_screen)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.0, 0.0, 0.0, 0.72)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	death_screen.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_screen.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440.0, 235.0)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)

	death_message = Label.new()
	death_message.text = "YOU DIED"
	death_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_message.add_theme_font_size_override("font_size", 38)
	death_message.add_theme_color_override("font_color", Color(1.0, 0.45, 0.25))
	content.add_child(death_message)

	var respawn_button := Button.new()
	respawn_button.text = "RESPAWN"
	respawn_button.custom_minimum_size = Vector2(225.0, 56.0)
	respawn_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	respawn_button.pressed.connect(_request_respawn)
	content.add_child(respawn_button)


func _set_dead_visuals(dead: bool) -> void:
	body_mesh.visible = not dead and not is_multiplayer_authority()
	world_weapon_holder.visible = not dead and not is_multiplayer_authority()
	weapon_holder.visible = not dead and is_multiplayer_authority()
	collision_shape.set_deferred("disabled", dead)


func _show_death_screen(attacker_id: int) -> void:
	if not is_multiplayer_authority() or death_screen == null:
		return

	if attacker_id > 0 and attacker_id != get_multiplayer_authority():
		death_message.text = "YOU DIED\nKilled by %s" % GameManager.get_player_display_name(attacker_id)
	else:
		death_message.text = "YOU DIED"

	death_screen.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _request_respawn() -> void:
	if not is_dead:
		return

	if multiplayer.is_server():
		_server_respawn()
	else:
		request_respawn.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func request_respawn() -> void:
	if not multiplayer.is_server():
		return

	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != get_multiplayer_authority():
		return
	_server_respawn()


func _server_respawn() -> void:
	if not multiplayer.is_server() or not is_dead:
		return

	var arena: Node = get_tree().current_scene
	if arena == null or not arena.has_method("get_player_spawn_position"):
		return

	var spawn_position: Vector3 = arena.call("get_player_spawn_position", get_multiplayer_authority())
	_sync_respawn.rpc(spawn_position)


@rpc("any_peer", "call_local", "reliable")
func _sync_respawn(spawn_position: Vector3) -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return

	global_position = spawn_position
	velocity = Vector3.ZERO
	current_health = max_health
	is_dead = false
	remote_snapshots.clear()
	_set_dead_visuals(false)
	_update_health_hud()
	health_changed.emit(current_health, max_health)

	if is_multiplayer_authority():
		if death_screen != null:
			death_screen.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


@rpc("any_peer", "call_remote", "unreliable_ordered")
func sync_state(remote_position: Vector3, yaw: float, pitch: float) -> void:
	var sender_id: int = multiplayer.get_remote_sender_id()

	if multiplayer.is_server():
		# Only accept movement from the peer that owns this player.
		if sender_id != get_multiplayer_authority():
			return

		_store_remote_snapshot(remote_position, yaw, pitch)
		# Clients only send to the server; relay the validated state to everyone.
		sync_state.rpc(remote_position, yaw, pitch)
		return

	# All client replicas receive movement updates from the server.
	if sender_id != 1 or is_multiplayer_authority():
		return

	_store_remote_snapshot(remote_position, yaw, pitch)


@rpc("authority", "call_remote", "reliable")
func sync_initial_state(remote_position: Vector3, yaw: float, pitch: float) -> void:
	if is_multiplayer_authority():
		return

	remote_snapshots.clear()
	_store_remote_snapshot(remote_position, yaw, pitch)
	global_position = remote_position
	rotation.y = yaw
	head.rotation.x = pitch
	look_pitch = pitch


func _store_remote_snapshot(remote_position: Vector3, yaw: float, pitch: float) -> void:
	var received_at: float = float(Time.get_ticks_usec()) / 1000000.0
	remote_snapshots.append({
		"time": received_at,
		"position": remote_position,
		"yaw": yaw,
		"pitch": pitch
	})

	while remote_snapshots.size() > 8:
		remote_snapshots.pop_front()
	look_pitch = pitch
