# Builds and applies the jersey colour-mask material (issue #127).
# The shader and mask are shared by every team; only three colours differ, so
# each team gets its own small ShaderMaterial and nothing else is copied.
class_name JerseyMaterial
extends RefCounted

const SHADER := preload("res://assets/characters/jersey_mask.gdshader")
const MASK := preload("res://assets/characters/base_player_jersey_mask.png")
const ALBEDO := preload("res://assets/characters/base_player_texture_0.png")
const NORMAL := preload("res://assets/characters/base_player_texture_0_normal.png")
## The mesh that holds the jersey. The head and hair mesh keep their own look.
const BODY_MESH_NAME := "BodyMesh"


static func build(colors: UniformColors) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("albedo_texture", ALBEDO)
	material.set_shader_parameter("normal_texture", NORMAL)
	material.set_shader_parameter("mask_texture", MASK)
	set_colors(material, colors)
	return material


static func set_colors(material: ShaderMaterial, colors: UniformColors) -> void:
	material.set_shader_parameter("primary_color", colors.primary)
	material.set_shader_parameter("secondary_color", colors.secondary)
	material.set_shader_parameter("trim_color", colors.trim)


## Puts the team material on the jersey mesh found under `root`. Returns the
## material, or null when the model has no body mesh.
static func apply(root: Node, colors: UniformColors) -> ShaderMaterial:
	var mesh := root.find_child(BODY_MESH_NAME, true, false) as MeshInstance3D
	if mesh == null:
		return null
	var material := build(colors)
	mesh.material_override = material
	return material
