extends Node
class_name PlayerWeaponController

const SHOTGUN_WEAPON_SCRIPT: Script = preload("res://scripts/weapons/shotgun.gd")
const SNIPER_WEAPON_SCRIPT: Script = preload("res://scripts/weapons/sniper_rifle.gd")
const HANDGUN_WEAPON_SCRIPT: Script = preload("res://scripts/weapons/handgun.gd")
const ASSAULT_RIFLE_WEAPON_SCRIPT: Script = preload("res://scripts/weapons/assault_rifle.gd")

var sniper_sound: AudioStream
var shotgun_sound: AudioStream
var handgun_sound: AudioStream
var assault_rifle_sound: AudioStream
var melee_sound: AudioStream
var reload_sound: AudioStream
var hit_sound: AudioStream
var damage_sound: AudioStream
var local_sound_player: AudioStreamPlayer

signal ammo_changed(current_magazine: int, reserve_ammo: int, reloading: bool)
signal shot_fired(weapon: WeaponData)
signal melee_swing_started(weapon: MeleeWeaponData)

@export_range(0.01, 1.0, 0.01) var tracer_lifetime: float = 0.07
@export_range(0.1, 30.0, 0.1) var recoil_recovery_speed: float = 9.0

@onready var player: PlayerController = get_parent() as PlayerController
@onready var inventory: PlayerInventory = get_parent().get_node("Inventory") as PlayerInventory
@onready var ammo_hud: CanvasLayer = get_parent().get_node_or_null("AmmoHUD") as CanvasLayer
@onready var ammo_label: Label = get_parent().get_node_or_null("AmmoHUD/AmmoLabel") as Label
@onready var crosshair: Label = get_parent().get_node_or_null("AmmoHUD/Crosshair") as Label
@onready var camera: Camera3D = get_parent().get_node("Head/Camera3D") as Camera3D
@onready var weapon_holder: Node3D = get_parent().get_node("Head/Camera3D/WeaponHolder") as Node3D
@onready var world_weapon_holder: Node3D = get_parent().get_node("Head/WorldWeaponHolder") as Node3D

var tracer_mesh: ImmediateMesh
var tracer_instance: MeshInstance3D
var tracer_material: StandardMaterial3D
var tracer_time_left: float = 0.0

var magazine_ammo: Dictionary = {}
var reserve_ammo: Dictionary = {}
var fire_cooldown: float = 0.0
var reload_time_left: float = 0.0
var is_reloading: bool = false
var server_next_shot_time: float = 0.0
var server_next_melee_time: float = 0.0
var server_next_heal_time: float = 0.0
var weapon_recoil_offset: float = 0.0
var base_holder_position: Vector3
var base_holder_rotation: Vector3
var base_world_holder_position: Vector3
var base_world_holder_rotation: Vector3
var melee_swing_tween: Tween
var healing_drink_tween: Tween


func _ready() -> void:
	# Load imported audio resources through ResourceLoader so they work in exported builds.
	sniper_sound = ResourceLoader.load("res://assets/sound/rifle sound.wav") as AudioStream
	shotgun_sound = ResourceLoader.load("res://assets/sound/shotgun.wav") as AudioStream
	handgun_sound = ResourceLoader.load("res://assets/sound/handgun.wav") as AudioStream
	assault_rifle_sound = ResourceLoader.load("res://assets/sound/rifle.wav") as AudioStream
	melee_sound = ResourceLoader.load("res://assets/sound/knife swing.wav") as AudioStream
	reload_sound = ResourceLoader.load("res://assets/sound/reload.wav") as AudioStream
	hit_sound = ResourceLoader.load("res://assets/sound/hit.wav") as AudioStream
	damage_sound = ResourceLoader.load("res://assets/sound/damage.wav") as AudioStream
	# Every replica gets a player; only the owning peer is allowed to trigger it.
	local_sound_player = AudioStreamPlayer.new()
	local_sound_player.name = "LocalWeaponSounds"
	add_child(local_sound_player)

	base_holder_position = weapon_holder.position
	base_holder_rotation = weapon_holder.rotation
	base_world_holder_position = world_weapon_holder.position
	base_world_holder_rotation = world_weapon_holder.rotation

	# Allocate one tracer and reuse it for every shot.
	tracer_mesh = ImmediateMesh.new()
	tracer_material = StandardMaterial3D.new()
	tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer_instance = MeshInstance3D.new()
	tracer_instance.mesh = tracer_mesh
	tracer_instance.visible = false
	get_tree().current_scene.add_child(tracer_instance)

	if ammo_hud != null:
		ammo_hud.visible = is_multiplayer_authority()


	inventory.active_slot_changed.connect(_on_active_slot_changed)
	inventory.inventory_changed.connect(_on_inventory_changed)
	_refresh_active_weapon()


func _process(delta: float) -> void:
	if tracer_time_left > 0.0:
		tracer_time_left = maxf(tracer_time_left - delta, 0.0)
		if tracer_time_left == 0.0 and is_instance_valid(tracer_instance):
			tracer_instance.visible = false

	if not is_multiplayer_authority():
		return

	if weapon_recoil_offset > 0.0:
		weapon_recoil_offset = maxf(weapon_recoil_offset - recoil_recovery_speed * delta, 0.0)
		weapon_holder.position.y = base_holder_position.y + weapon_recoil_offset * 0.018
		weapon_holder.rotation.x = base_holder_rotation.x + deg_to_rad(weapon_recoil_offset)

	if fire_cooldown > 0.0:
		fire_cooldown = maxf(fire_cooldown - delta, 0.0)

	if is_reloading:
		reload_time_left -= delta
		if reload_time_left <= 0.0:
			_finish_reload()

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_try_fire()


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or player.is_dead:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var weapon: WeaponData = inventory.get_active_weapon()
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if weapon is MeleeWeaponData:
				_try_melee(weapon as MeleeWeaponData)
			elif weapon is HealingWeaponData:
				_try_heal(weapon as HealingWeaponData)
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		_start_reload()


func _try_fire() -> void:
	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null or player.is_dead or is_reloading or fire_cooldown > 0.0:
		return

	if weapon is MeleeWeaponData or weapon is HealingWeaponData:
		return

	_ensure_ammo_entry(weapon)
	var weapon_id: StringName = weapon.instance_id

	if magazine_ammo[weapon_id] <= 0:
		return

	magazine_ammo[weapon_id] -= 1
	fire_cooldown = maxf(weapon.shooting_cooldown, 0.01)
	shot_fired.emit(weapon)
	weapon_recoil_offset = minf(weapon_recoil_offset + weapon.recoil, 8.0)
	_emit_ammo_changed(weapon)

	if multiplayer.is_server():
		_server_fire()
	else:
		_request_server_shot.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_server_shot() -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return

	_server_fire()


func _try_heal(weapon: HealingWeaponData) -> void:
	if weapon == null or player.is_dead or fire_cooldown > 0.0:
		return

	_ensure_ammo_entry(weapon)
	if int(magazine_ammo[weapon.instance_id]) <= 0:
		return

	fire_cooldown = maxf(weapon.shooting_cooldown, 0.75)
	if multiplayer.is_server():
		_server_use_healing(weapon.instance_id)
	else:
		_request_server_heal.rpc_id(1, inventory.active_slot, weapon.instance_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_server_heal(slot_index: int, instance_id: StringName) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	if slot_index != inventory.active_slot or slot_index < 0 or slot_index >= PlayerInventory.SLOT_COUNT:
		return
	var requested_weapon: WeaponData = inventory.slots[slot_index]
	if not requested_weapon is HealingWeaponData or requested_weapon.instance_id != instance_id:
		return
	_server_use_healing(instance_id)


func _server_use_healing(instance_id: StringName) -> void:
	if not multiplayer.is_server() or player.is_dead:
		return
	var now: float = float(Time.get_ticks_msec()) / 1000.0
	if now < server_next_heal_time:
		return
	var weapon: WeaponData = inventory.get_active_weapon()
	if not weapon is HealingWeaponData or weapon.instance_id != instance_id:
		return
	_ensure_ammo_entry(weapon)
	if int(magazine_ammo[instance_id]) <= 0:
		return
	var healing_weapon := weapon as HealingWeaponData
	if not player.heal(healing_weapon.heal_amount):
		return
	server_next_heal_time = now + maxf(healing_weapon.shooting_cooldown, 0.75)
	_play_healing_drink.rpc()
	magazine_ammo[instance_id] = int(magazine_ammo[instance_id]) - 1
	reserve_ammo[instance_id] = 0
	_sync_healing_uses.rpc(instance_id, int(magazine_ammo[instance_id]))


@rpc("any_peer", "call_local", "reliable")
func _sync_healing_uses(instance_id: StringName, remaining_uses: int) -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return
	magazine_ammo[instance_id] = clampi(remaining_uses, 0, 2)
	reserve_ammo[instance_id] = 0
	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon != null and weapon.instance_id == instance_id:
		_emit_ammo_changed(weapon)


@rpc("any_peer", "call_local", "reliable")
func _play_healing_drink() -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return
	if player.is_dead or not inventory.get_active_weapon() is HealingWeaponData:
		return

	var target_holder: Node3D = weapon_holder if player.is_multiplayer_authority() else world_weapon_holder
	if not is_instance_valid(target_holder):
		return

	if healing_drink_tween != null and healing_drink_tween.is_running():
		healing_drink_tween.kill()

	var rest_position: Vector3 = base_holder_position if target_holder == weapon_holder else base_world_holder_position
	var rest_rotation: Vector3 = base_holder_rotation if target_holder == weapon_holder else base_world_holder_rotation
	var raise_position: Vector3 = rest_position + Vector3(-0.25, 0.30, 0.18)
	var drink_position: Vector3 = rest_position + Vector3(-0.25, 0.34, 0.16)
	var raise_rotation: Vector3 = rest_rotation + Vector3(deg_to_rad(-12.0), 0.0, deg_to_rad(-8.0))
	var drink_rotation: Vector3 = rest_rotation + Vector3(deg_to_rad(-12.0), 0.0, deg_to_rad(58.0))

	healing_drink_tween = create_tween()
	healing_drink_tween.set_trans(Tween.TRANS_CUBIC)
	healing_drink_tween.tween_property(target_holder, "position", raise_position, 0.18).set_ease(Tween.EASE_OUT)
	healing_drink_tween.parallel().tween_property(target_holder, "rotation", raise_rotation, 0.18).set_ease(Tween.EASE_OUT)
	healing_drink_tween.tween_property(target_holder, "position", drink_position, 0.18).set_ease(Tween.EASE_OUT)
	healing_drink_tween.parallel().tween_property(target_holder, "rotation", drink_rotation, 0.18).set_ease(Tween.EASE_IN_OUT)
	healing_drink_tween.tween_interval(0.20)
	healing_drink_tween.tween_property(target_holder, "position", rest_position, 0.20).set_ease(Tween.EASE_IN_OUT)
	healing_drink_tween.parallel().tween_property(target_holder, "rotation", rest_rotation, 0.20).set_ease(Tween.EASE_OUT)


func _try_melee(weapon: MeleeWeaponData) -> void:
	if weapon == null or player.is_dead or fire_cooldown > 0.0:
		return

	fire_cooldown = maxf(weapon.shooting_cooldown, 0.1)

	if multiplayer.is_server():
		_server_melee()
	else:
		_request_server_melee.rpc_id(1, inventory.active_slot, weapon.weapon_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_server_melee(slot_index: int, weapon_id: StringName) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	if slot_index < 0 or slot_index >= PlayerInventory.SLOT_COUNT:
		return

	var requested_weapon: WeaponData = inventory.slots[slot_index]
	if not requested_weapon is MeleeWeaponData or requested_weapon.weapon_id != weapon_id:
		return

	if inventory.active_slot != slot_index:
		inventory.active_slot = slot_index
		inventory.active_slot_changed.emit(slot_index)

	_server_melee()


@rpc("any_peer", "call_local", "reliable")
func _play_melee_swing() -> void:
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return

	var target_holder: Node3D = weapon_holder if player.is_multiplayer_authority() else world_weapon_holder
	if not is_instance_valid(target_holder):
		return

	if melee_swing_tween != null and melee_swing_tween.is_running():
		melee_swing_tween.kill()

	# Always animate relative to the holder's original resting transform.
	# Using its current transform here makes interrupted swings accumulate offsets.
	var rest_position: Vector3 = base_holder_position if target_holder == weapon_holder else base_world_holder_position
	var rest_rotation: Vector3 = base_holder_rotation if target_holder == weapon_holder else base_world_holder_rotation
	var windup_position: Vector3 = rest_position + Vector3(0.16, 0.12, 0.14)
	var strike_position: Vector3 = rest_position + Vector3(-0.18, -0.13, -0.34)
	var follow_position: Vector3 = rest_position + Vector3(-0.24, -0.08, -0.20)
	var windup_rotation: Vector3 = rest_rotation + Vector3(deg_to_rad(-24.0), deg_to_rad(-18.0), deg_to_rad(38.0))
	var strike_rotation: Vector3 = rest_rotation + Vector3(deg_to_rad(62.0), deg_to_rad(24.0), deg_to_rad(-68.0))
	var follow_rotation: Vector3 = rest_rotation + Vector3(deg_to_rad(42.0), deg_to_rad(10.0), deg_to_rad(-92.0))

	melee_swing_tween = create_tween()
	melee_swing_tween.set_trans(Tween.TRANS_CUBIC)
	melee_swing_tween.tween_property(target_holder, "position", windup_position, 0.10).set_ease(Tween.EASE_OUT)
	melee_swing_tween.parallel().tween_property(target_holder, "rotation", windup_rotation, 0.10).set_ease(Tween.EASE_OUT)
	melee_swing_tween.tween_property(target_holder, "position", strike_position, 0.10).set_ease(Tween.EASE_IN)
	melee_swing_tween.parallel().tween_property(target_holder, "rotation", strike_rotation, 0.10).set_ease(Tween.EASE_IN)
	melee_swing_tween.tween_property(target_holder, "position", follow_position, 0.10).set_ease(Tween.EASE_OUT)
	melee_swing_tween.parallel().tween_property(target_holder, "rotation", follow_rotation, 0.10).set_ease(Tween.EASE_OUT)
	melee_swing_tween.tween_property(target_holder, "position", rest_position, 0.14).set_ease(Tween.EASE_OUT)
	melee_swing_tween.parallel().tween_property(target_holder, "rotation", rest_rotation, 0.14).set_ease(Tween.EASE_OUT)

	melee_swing_started.emit(inventory.get_active_weapon() as MeleeWeaponData)


func _server_melee() -> void:
	if not multiplayer.is_server() or player.is_dead:
		return

	var weapon: WeaponData = inventory.get_active_weapon()
	if not weapon is MeleeWeaponData:
		return

	var melee_weapon := weapon as MeleeWeaponData
	var now: float = float(Time.get_ticks_msec()) / 1000.0
	if now < server_next_melee_time:
		return
	server_next_melee_time = now + maxf(melee_weapon.shooting_cooldown, 0.1)
	_play_melee_swing.rpc()
	_play_weapon_sound.rpc("melee")

	# Apply one shared reach multiplier to every melee weapon.
	var effective_melee_range: float = melee_weapon.melee_range * 1.5
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_basis.z.normalized()
	var sphere := SphereShape3D.new()
	sphere.radius = effective_melee_range * 0.55

	var overlap := PhysicsShapeQueryParameters3D.new()
	overlap.shape = sphere
	overlap.transform = Transform3D(Basis.IDENTITY, origin + direction * effective_melee_range * 0.5)
	overlap.collision_mask = player.collision_mask
	overlap.exclude = [player.get_rid()]

	var candidates: Array[Dictionary] = player.get_world_3d().direct_space_state.intersect_shape(overlap, 32)
	var already_hit: Dictionary = {}

	for candidate in candidates:
		var target := candidate.get("collider") as Node3D
		if target == null or target == player:
			continue
		var target_player := target as PlayerController
		var target_enemy := target as AngryOrangeEnemy
		if target_player == null and target_enemy == null:
			continue
		if (target_player != null and target_player.is_dead) or (target_enemy != null and target_enemy.is_dead):
			continue
		if already_hit.has(target.get_instance_id()):
			continue

		var target_point: Vector3 = target.global_position + Vector3.UP * 0.9
		var to_target: Vector3 = target_point - origin
		var distance: float = to_target.length()
		if distance > effective_melee_range or distance <= 0.001:
			continue

		var direction_to_target: Vector3 = to_target / distance
		var minimum_dot: float = cos(deg_to_rad(melee_weapon.hit_angle_degrees * 0.5))
		if direction.dot(direction_to_target) < minimum_dot:
			continue

		var sight_query := PhysicsRayQueryParameters3D.create(origin, target_point)
		sight_query.exclude = [player.get_rid()]
		sight_query.collision_mask = player.collision_mask
		var sight_hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(sight_query)
		if sight_hit.is_empty() or sight_hit.get("collider") != target:
			continue

		already_hit[target.get_instance_id()] = true
		_play_hit_sound_for_owner()
		var impact_position: Vector3 = sight_hit.get("position", target_point)
		var impact_normal: Vector3 = sight_hit.get("normal", Vector3.UP)
		_spawn_impact.rpc(impact_position, impact_normal, _get_impact_color(target))
		if target_player != null:
			target_player.apply_damage(melee_weapon.damage, player.get_multiplayer_authority())
		else:
			target_enemy.take_damage(melee_weapon.damage, player.get_multiplayer_authority())


func _server_fire() -> void:
	if not multiplayer.is_server():
		return

	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null or weapon is MeleeWeaponData:
		return

	var now: float = float(Time.get_ticks_msec()) / 1000.0
	if now < server_next_shot_time:
		return
	server_next_shot_time = now + maxf(weapon.shooting_cooldown, 0.01)
	_play_weapon_sound.rpc(_get_weapon_sound_key(weapon))

	if weapon.get_script() == SHOTGUN_WEAPON_SCRIPT:
		_server_fire_shotgun(weapon)
		return

	var origin: Vector3 = camera.global_position
	var spread: float = deg_to_rad(weapon.spread_degrees)
	var local_direction := Vector3(
		randf_range(-spread, spread),
		randf_range(-spread, spread),
		-1.0
	).normalized()
	var direction: Vector3 = (camera.global_basis * local_direction).normalized()
	var destination: Vector3 = origin + direction * weapon.range

	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin,
		destination
	)
	query.exclude = [player.get_rid()]

	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
	var hit_position: Vector3 = destination

	if not hit.is_empty():
		hit_position = hit["position"]
		var hit_target: Object = hit["collider"]
		_play_hit_sound_for_owner()
		_spawn_impact.rpc(hit_position, hit.get("normal", Vector3.UP), _get_impact_color(hit_target))
		if hit_target is PlayerController:
			hit_target.apply_damage(weapon.damage, player.get_multiplayer_authority())
		elif hit_target is AngryOrangeEnemy:
			hit_target.take_damage(weapon.damage, player.get_multiplayer_authority())

	_show_tracer.rpc(origin, hit_position, weapon.tracer_color)


func _get_weapon_sound_key(weapon: WeaponData) -> String:
	var weapon_script: Script = weapon.get_script()
	if weapon_script == SHOTGUN_WEAPON_SCRIPT:
		return "shotgun"
	if weapon_script == SNIPER_WEAPON_SCRIPT:
		return "sniper"
	if weapon_script == HANDGUN_WEAPON_SCRIPT:
		return "handgun"
	if weapon_script == ASSAULT_RIFLE_WEAPON_SCRIPT:
		return "assault_rifle"
	return ""


@rpc("any_peer", "call_local", "reliable")
func _play_weapon_sound(sound_key: String) -> void:
	# Only the server may broadcast weapon audio. call_local also plays it on the host.
	if not multiplayer.is_server() and multiplayer.get_remote_sender_id() != 1:
		return

	var sound: AudioStream
	match sound_key:
		"sniper":
			sound = sniper_sound
		"shotgun":
			sound = shotgun_sound
		"handgun":
			sound = handgun_sound
		"assault_rifle":
			sound = assault_rifle_sound
		"melee":
			sound = melee_sound
		_:
			return

	var audio_player := AudioStreamPlayer3D.new()
	audio_player.name = "WeaponSound"
	audio_player.stream = sound
	audio_player.max_distance = 55.0
	audio_player.unit_size = 8.0
	player.add_child(audio_player)
	audio_player.play()
	audio_player.finished.connect(audio_player.queue_free)


func _server_fire_shotgun(weapon: WeaponData) -> void:
	var origin: Vector3 = camera.global_position
	var spread: float = deg_to_rad(weapon.spread_degrees)
	var hit_positions := PackedVector3Array()

	var pellet_count: int = int(weapon.get("pellet_count"))
	for _pellet_index in range(pellet_count):
		var local_direction := Vector3(
			randf_range(-spread, spread),
			randf_range(-spread, spread),
			-1.0
		).normalized()
		var direction: Vector3 = (camera.global_basis * local_direction).normalized()
		var destination: Vector3 = origin + direction * weapon.range
		var query := PhysicsRayQueryParameters3D.create(origin, destination)
		query.exclude = [player.get_rid()]

		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
		var hit_position: Vector3 = destination
		if not hit.is_empty():
			hit_position = hit["position"]
			var hit_target: Object = hit["collider"]
			_play_hit_sound_for_owner()
			_spawn_impact.rpc(hit_position, hit.get("normal", Vector3.UP), _get_impact_color(hit_target))
			if hit_target is PlayerController:
				hit_target.apply_damage(weapon.damage, player.get_multiplayer_authority())
			elif hit_target is AngryOrangeEnemy:
				hit_target.take_damage(weapon.damage, player.get_multiplayer_authority())
		hit_positions.append(hit_position)

	_show_shotgun_tracers.rpc(origin, hit_positions, weapon.tracer_color)


func _get_impact_color(hit_object: Object) -> Color:
	if hit_object is PlayerController:
		return Color(1.0, 0.04, 0.04, 1.0)
	if hit_object is AngryOrangeEnemy:
		return Color(1.0, 0.38, 0.02, 1.0)
	return Color.WHITE

@rpc("any_peer", "call_local", "unreliable")
func _spawn_impact(position: Vector3, normal: Vector3, particle_color: Color) -> void:
	var particles := CPUParticles3D.new()
	particles.name = "ImpactParticles"
	particles.amount = 24
	particles.lifetime = 0.7
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = normal.normalized()
	particles.spread = 65.0
	particles.initial_velocity_min = 0.8
	particles.initial_velocity_max = 1.5
	particles.gravity = Vector3(0.0, -3.0, 0.0)
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 0.8

	# Oversized spheres make the impact burst unmistakable.
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.09
	particle_mesh.height = 0.18
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.albedo_color = particle_color
	particle_mesh.material = particle_material
	particles.mesh = particle_mesh

	get_tree().current_scene.add_child(particles)
	particles.global_position = position + normal.normalized() * 0.25
	particles.emitting = true
	particles.restart()
	get_tree().create_timer(particles.lifetime + 0.2).timeout.connect(particles.queue_free)

@rpc("any_peer", "call_local", "unreliable")
func _show_shotgun_tracers(origin: Vector3, destinations: PackedVector3Array, color: Color) -> void:
	tracer_material.albedo_color = color
	tracer_mesh.clear_surfaces()
	tracer_mesh.surface_begin(Mesh.PRIMITIVE_LINES, tracer_material)
	for destination in destinations:
		tracer_mesh.surface_add_vertex(Vector3.ZERO)
		tracer_mesh.surface_add_vertex(destination - origin)
	tracer_mesh.surface_end()

	tracer_instance.global_position = origin
	tracer_instance.visible = true
	tracer_time_left = tracer_lifetime


@rpc("any_peer", "call_local", "unreliable")
func _show_tracer(origin: Vector3, destination: Vector3, color: Color) -> void:
	tracer_material.albedo_color = color
	tracer_mesh.clear_surfaces()
	tracer_mesh.surface_begin(Mesh.PRIMITIVE_LINES, tracer_material)
	tracer_mesh.surface_add_vertex(Vector3.ZERO)
	tracer_mesh.surface_add_vertex(destination - origin)
	tracer_mesh.surface_end()

	tracer_instance.global_position = origin
	tracer_instance.visible = true
	tracer_time_left = tracer_lifetime


func _start_reload() -> void:
	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null or weapon is MeleeWeaponData or weapon is HealingWeaponData or is_reloading:
		return

	_ensure_ammo_entry(weapon)
	var weapon_id: StringName = weapon.instance_id

	if magazine_ammo[weapon_id] >= weapon.magazine_size or reserve_ammo[weapon_id] <= 0:
		return

	is_reloading = true
	reload_time_left = weapon.reload_time
	_play_local_sound(reload_sound)
	_emit_ammo_changed(weapon)


func play_local_hit_sound() -> void:
	if is_multiplayer_authority():
		_play_local_sound(hit_sound)


func _play_hit_sound_for_owner() -> void:
	if not multiplayer.is_server():
		return
	if get_multiplayer_authority() == 1:
		play_local_hit_sound()
	else:
		_request_local_hit_sound.rpc_id(get_multiplayer_authority())


@rpc("any_peer", "call_remote", "reliable")
func _request_local_hit_sound() -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_multiplayer_authority():
		return
	play_local_hit_sound()


func play_local_damage_sound() -> void:
	if is_multiplayer_authority():
		_play_local_sound(damage_sound)


func _play_local_sound(sound: AudioStream) -> void:
	if sound == null or not is_instance_valid(local_sound_player):
		return
	if not local_sound_player.is_inside_tree():
		return
	local_sound_player.stop()
	local_sound_player.volume_db = 4.0 if sound == hit_sound else (-4.0 if sound == reload_sound else 0.0)
	local_sound_player.stream = sound
	local_sound_player.play()


func _finish_reload() -> void:
	var weapon: WeaponData = inventory.get_active_weapon()
	is_reloading = false
	reload_time_left = 0.0

	if weapon == null:
		return

	_ensure_ammo_entry(weapon)
	var weapon_id: StringName = weapon.instance_id
	var needed: int = weapon.magazine_size - magazine_ammo[weapon_id]
	var transferred: int = mini(needed, reserve_ammo[weapon_id])

	magazine_ammo[weapon_id] += transferred
	reserve_ammo[weapon_id] -= transferred
	_emit_ammo_changed(weapon)


func get_ammo_for_weapon(weapon: WeaponData) -> Vector2i:
	if weapon == null or weapon is MeleeWeaponData:
		return Vector2i.ZERO

	_ensure_ammo_entry(weapon)
	var weapon_id: StringName = weapon.instance_id
	return Vector2i(int(magazine_ammo[weapon_id]), int(reserve_ammo[weapon_id]))


func set_ammo_for_weapon(weapon: WeaponData, magazine: int, reserve: int) -> void:
	if weapon == null or weapon is MeleeWeaponData:
		return

	_ensure_ammo_entry(weapon)
	var weapon_id: StringName = weapon.instance_id
	magazine_ammo[weapon_id] = clampi(magazine, 0, weapon.magazine_size)
	reserve_ammo[weapon_id] = maxi(reserve, 0)

	if inventory.get_active_weapon() == weapon:
		_emit_ammo_changed(weapon)


func _ensure_ammo_entry(weapon: WeaponData) -> void:
	var weapon_id: StringName = weapon.instance_id
	if not magazine_ammo.has(weapon_id):
		magazine_ammo[weapon_id] = weapon.magazine_size
		reserve_ammo[weapon_id] = weapon.starting_reserve_ammo


func _refresh_active_weapon() -> void:
	var weapon: WeaponData = inventory.get_active_weapon()
	if weapon == null:
		is_reloading = false
		reload_time_left = 0.0
		ammo_changed.emit(0, 0, false)
		if crosshair != null:
			crosshair.visible = false
		if ammo_label != null:
			ammo_label.text = "-- / --"
		return

	_apply_crosshair(weapon)
	if weapon is MeleeWeaponData:
		ammo_changed.emit(0, 0, false)
		if ammo_label != null:
			ammo_label.text = weapon.display_name
		return

	_ensure_ammo_entry(weapon)
	_emit_ammo_changed(weapon)


func _apply_crosshair(weapon: WeaponData) -> void:
	if crosshair == null:
		return
	crosshair.visible = true
	crosshair.text = weapon.crosshair_text
	crosshair.add_theme_font_size_override("font_size", weapon.crosshair_font_size)
	var crosshair_half_width: float = maxf(
		float(weapon.crosshair_font_size),
		float(weapon.crosshair_text.length()) * float(weapon.crosshair_font_size) * 0.275
	)
	crosshair.offset_left = -crosshair_half_width
	crosshair.offset_top = -float(weapon.crosshair_font_size)
	crosshair.offset_right = crosshair_half_width
	crosshair.offset_bottom = float(weapon.crosshair_font_size)
	crosshair.modulate = weapon.crosshair_color


func _emit_ammo_changed(weapon: WeaponData) -> void:
	if weapon is MeleeWeaponData:
		ammo_changed.emit(0, 0, false)
		if ammo_label != null:
			ammo_label.text = weapon.display_name
		return

	var weapon_id: StringName = weapon.instance_id
	var current_magazine: int = int(magazine_ammo[weapon_id])
	var current_reserve: int = int(reserve_ammo[weapon_id])
	ammo_changed.emit(current_magazine, current_reserve, is_reloading)
	if ammo_label != null:
		if weapon is HealingWeaponData:
			ammo_label.text = "USES  %d / %d" % [current_magazine, weapon.magazine_size]
		else:
			var status: String = "  RELOADING" if is_reloading else ""
			ammo_label.text = "%d / %d%s" % [current_magazine, current_reserve, status]


func _on_active_slot_changed(_slot_index: int) -> void:
	if melee_swing_tween != null and melee_swing_tween.is_running():
		melee_swing_tween.kill()
	if healing_drink_tween != null and healing_drink_tween.is_running():
		healing_drink_tween.kill()
	weapon_holder.position = base_holder_position
	weapon_holder.rotation = base_holder_rotation
	world_weapon_holder.position = base_world_holder_position
	world_weapon_holder.rotation = base_world_holder_rotation
	is_reloading = false
	reload_time_left = 0.0
	fire_cooldown = 0.0
	_refresh_active_weapon()


func _on_inventory_changed() -> void:
	_refresh_active_weapon()
