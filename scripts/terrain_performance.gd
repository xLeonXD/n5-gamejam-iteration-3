extends Node

const LOW_END_TERRAIN_SHADER: Shader = preload("res://shaders/terrain_lightweight.gdshader")
const MAX_TERRAIN_REGIONS: int = 64


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	call_deferred("_configure_existing_terrains")


func _configure_existing_terrains() -> void:
	for node in get_tree().root.find_children("*", "Terrain3D", true, false):
		_configure_terrain(node as Terrain3D)


func _on_node_added(node: Node) -> void:
	if node is Terrain3D:
		_configure_terrain(node)


func _configure_terrain(terrain: Terrain3D) -> void:
	if terrain == null or terrain.material == null:
		return

	terrain.material.max_regions = MAX_TERRAIN_REGIONS
	terrain.material.texture_filtering = 1
	terrain.material.shader_override = LOW_END_TERRAIN_SHADER
	terrain.material.shader_override_enabled = true
