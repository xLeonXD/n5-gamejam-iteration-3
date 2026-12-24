extends Node
class_name PlayerWeaponController

signal ammo_changed(current_magazine: int, reserve_ammo: int, reloading: bool)
signal shot_fired(weapon: WeaponData)

@export_range(0, 20, 1) var starting_reserve_magazines: int = 3

@onready var inventory: PlayerInventory = get_parent().get_node("Inventory") as PlayerInventory
@onready var ammo_hud: CanvasLayer = get_parent().get_node_or_null("AmmoHUD") as CanvasLayer
@onready var ammo_label: Label = get_parent().get_node_or_null("AmmoHUD/AmmoLabel") as Label

var magazine_ammo: Dictionary = {}
var reserve_ammo: Dictionary = {}
var fire_cooldown: float = 0.0
var reload_time_left: float = 0.0
var is_reloading: bool = false


func _ready() -> void:
	if ammo_hud != null:
		ammo_hud.visible = is_multiplayer_authority()

	inventory.active_slot_changed.connect(_on_active_slot_changed)
	inventory.inventory_changed.connect(_on_inventory_changed)
	_refresh_active_weapon()


func _process(delta: float) -> void:
	if not is_multiplayer_authority():
		return

	if fire_cooldown > 0.0:
		fire_cooldown = maxf(fire_cooldown - delta, 0.0)

	if is_reloading:
		reload_time_left -= delta
		if reload_time_left <= 0.0:
			_finish_reload()

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_try_fire()


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		_start_reload()


func _try_fire() -> void:
	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null or is_reloading or fire_cooldown > 0.0:
		return

	_ensure_ammo_entry(weapon)
	var weapon_id: StringName = weapon.weapon_id

	if magazine_ammo[weapon_id] <= 0:
		return

	magazine_ammo[weapon_id] -= 1
	fire_cooldown = 1.0 / maxf(weapon.fire_rate, 0.01)
	shot_fired.emit(weapon)
	_emit_ammo_changed(weapon)


func _start_reload() -> void:
	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null or is_reloading:
		return

	_ensure_ammo_entry(weapon)
	var weapon_id: StringName = weapon.weapon_id

	if magazine_ammo[weapon_id] >= weapon.magazine_size or reserve_ammo[weapon_id] <= 0:
		return

	is_reloading = true
	reload_time_left = weapon.reload_time
	_emit_ammo_changed(weapon)


func _finish_reload() -> void:
	var weapon: WeaponData = inventory.get_active_weapon()
	is_reloading = false
	reload_time_left = 0.0

	if weapon == null:
		return

	_ensure_ammo_entry(weapon)
	var weapon_id: StringName = weapon.weapon_id
	var needed: int = weapon.magazine_size - magazine_ammo[weapon_id]
	var transferred: int = mini(needed, reserve_ammo[weapon_id])

	magazine_ammo[weapon_id] += transferred
	reserve_ammo[weapon_id] -= transferred
	_emit_ammo_changed(weapon)


func _ensure_ammo_entry(weapon: WeaponData) -> void:
	var weapon_id: StringName = weapon.weapon_id
	if not magazine_ammo.has(weapon_id):
		magazine_ammo[weapon_id] = weapon.magazine_size
		reserve_ammo[weapon_id] = weapon.magazine_size * starting_reserve_magazines


func _refresh_active_weapon() -> void:
	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null:
		is_reloading = false
		reload_time_left = 0.0
		ammo_changed.emit(0, 0, false)
		if ammo_label != null:
			ammo_label.text = "-- / --"
		return

	_ensure_ammo_entry(weapon)
	_emit_ammo_changed(weapon)


func _emit_ammo_changed(weapon: WeaponData) -> void:
	var weapon_id: StringName = weapon.weapon_id
	var current_magazine: int = int(magazine_ammo[weapon_id])
	var current_reserve: int = int(reserve_ammo[weapon_id])
	ammo_changed.emit(current_magazine, current_reserve, is_reloading)
	if ammo_label != null:
		var status: String = "  RELOADING" if is_reloading else ""
		ammo_label.text = "%d / %d%s" % [current_magazine, current_reserve, status]


func _on_active_slot_changed(_slot_index: int) -> void:
	is_reloading = false
	reload_time_left = 0.0
	fire_cooldown = 0.0
	_refresh_active_weapon()


func _on_inventory_changed() -> void:
	_refresh_active_weapon()
