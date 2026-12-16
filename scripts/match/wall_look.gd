# Wall materials and visual meshes per wall surface type (issue #799, Haymaker).
# Visual only: Field keeps building every wall's collision box at full
# thickness and height on its surface's physics layer; this only picks what the
# wall looks like. Colours and sizes come from an ArenaLook.
class_name WallLook
extends RefCounted

const WALL_SHADER := preload("res://assets/arenas/walls/arena_wall.gdshader")
const CHAIN_LINK_SHADER := preload("res://assets/arenas/walls/chain_link.gdshader")
const FLARE_SHADER := preload("res://assets/arenas/floodlight_flare.gdshader")
## Mural art on brick walls: the same AI graffiti set the field decals use
## (prompts in art/prompts/arenas/field_surface.md).
const MURAL_TEXTURES: Array[Texture2D] = FieldSurface.GRAFFITI_TEXTURES
## Shader style per ArenaData.WallSurface, for the brick / padded shader.
const STYLE_BRICK := 0
const STYLE_PADDED := 1


## A material for one wall surface type (ArenaData.WallSurface). Every segment
## of one wall can share it.
static func material_for(surface: int, look: ArenaLook, wall_height_m: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if surface == ArenaData.WallSurface.CHAINLINK:
		m.shader = CHAIN_LINK_SHADER
		m.set_shader_parameter("wall_height", wall_height_m)
		m.set_shader_parameter("wire_color", look.wire_color)
		m.set_shader_parameter("link_size", look.link_size_m)
		m.set_shader_parameter("wire_width", look.wire_width_m)
		m.set_shader_parameter("post_spacing", look.post_spacing_m)
		return m
	m.shader = WALL_SHADER
	m.set_shader_parameter("style", STYLE_PADDED if surface == ArenaData.WallSurface.PADDED else STYLE_BRICK)
	m.set_shader_parameter("wall_height", wall_height_m)
	m.set_shader_parameter("wear", look.wear)
	m.set_shader_parameter("grime_color", look.grime_color)
	m.set_shader_parameter("brick_a", look.brick_a)
	m.set_shader_parameter("brick_b", look.brick_b)
	m.set_shader_parameter("mortar_color", look.mortar_color)
	m.set_shader_parameter("plaster_color", look.plaster_color)
	m.set_shader_parameter("brick_size", look.brick_size_m)
	m.set_shader_parameter("pad_a", look.pad_a)
	m.set_shader_parameter("pad_b", look.pad_b)
	m.set_shader_parameter("steel_color", look.steel_color)
	m.set_shader_parameter("bare_steel", look.bare_steel_color)
	m.set_shader_parameter("hazard_color", look.hazard_color)
	m.set_shader_parameter("pad_width", look.pad_width_m)
	return m


## Size of the visible mesh for a wall segment whose collision box is
## `collision_size`. Chain-link draws as a thin fence centred in the box (so its
## wire is not doubled up); every other surface fills the box. `along` is the
## unit axis the segment runs on.
static func visual_size(surface: int, collision_size: Vector3, along: Vector3, look: ArenaLook) -> Vector3:
	if surface != ArenaData.WallSurface.CHAINLINK:
		return collision_size
	var across := Vector3.ONE - along.abs() - Vector3.UP
	return collision_size - across * (collision_size.dot(across) - look.chainlink_mesh_thickness_m)


## The camera-facing lamp-bank flare for a floodlight tower.
static func flare_material(look: ArenaLook) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FLARE_SHADER
	m.set_shader_parameter("flare_color", look.flare_color)
	m.set_shader_parameter("energy", look.flare_energy)
	return m


## A lit, alpha-scissored material for one mural texture.
static func mural_material(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.roughness = 0.9
	return m
