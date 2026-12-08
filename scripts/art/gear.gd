# Puts the shared gear meshes on a character and colours them (issue #126).
# Every Gear_* mesh is skinned to the same skeleton as the body, so it only has
# to move under the character's Skeleton3D to follow its animations.
class_name Gear
extends RefCounted

const SCENE := preload("res://assets/characters/base_player_gear.glb")
const PLAIN := preload("res://assets/characters/gear_plain.tres")
const MASKS := {
	"Gear_Jersey": preload("res://assets/characters/gear_jersey_mask.png"),
	"Gear_Helmet": preload("res://assets/characters/gear_helmet_mask.png"),
	"Gear_Cleats": preload("res://assets/characters/gear_cleats_mask.png"),
}
## Hidden while the helmet is on, until each hair style has a helmet version.
const HAIR_MESH_NAME := "HairMesh"


## Dresses a player model for a team (issue #196): the team's colours on the
## body (JerseyMaterial) and the helmet, jersey and cleats on top (equip). Safe
## to call again, say on a recolour: gear already on the model is replaced, never
## doubled. Returns the gear meshes added, by name.
static func dress(character: Node, colors: UniformColors) -> Dictionary:
	JerseyMaterial.apply(character, colors)
	for piece: String in MASKS:
		var old := character.find_child(piece, true, false)
		if old != null:
			old.get_parent().remove_child(old)
			old.free()
	return equip(character, colors)


## Adds the named pieces to `character`. Returns the meshes added, by name.
static func equip(character: Node, colors: UniformColors, pieces: Array = MASKS.keys()) -> Dictionary:
	var added := {}
	var skeletons := character.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return added
	var source := SCENE.instantiate()
	for piece: String in pieces:
		var mesh := source.find_child(piece, true, false) as MeshInstance3D
		if mesh == null:
			continue
		mesh.owner = null
		mesh.get_parent().remove_child(mesh)
		skeletons[0].add_child(mesh)
		mesh.skeleton = NodePath("..")
		mesh.material_override = material(piece, colors)
		added[piece] = mesh
	source.free()
	var hair := character.find_child(HAIR_MESH_NAME, true, false) as MeshInstance3D
	if hair != null and added.has("Gear_Helmet"):
		hair.visible = false
	return added


static func material(piece: String, colors: UniformColors) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = JerseyMaterial.SHADER
	result.set_shader_parameter("albedo_texture", PLAIN)
	result.set_shader_parameter("mask_texture", MASKS[piece])
	# The plain texture is white, so there is no baked cloth detail to keep.
	result.set_shader_parameter("detail_reference", Vector3.ONE)
	result.set_shader_parameter("roughness_value", 0.35 if piece == "Gear_Helmet" else 0.8)
	JerseyMaterial.set_colors(result, colors)
	return result
