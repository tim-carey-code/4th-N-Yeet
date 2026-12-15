# Puts the shared gear meshes on a character and colours them (issue #126).
# Every Gear_* mesh is skinned to the same skeleton as the body, so it only has
# to move under the character's Skeleton3D to follow its animations.
class_name Gear
extends RefCounted

const SCENE := preload("res://assets/characters/base_player_gear.glb")
const PLAIN := preload("res://assets/characters/gear_plain.tres")
const DIGITS := preload("res://assets/characters/jersey_digits.svg")
const JERSEY := "Gear_Jersey"
const MASKS := {
	JERSEY: preload("res://assets/characters/gear_jersey_mask.png"),
	"Gear_Helmet": preload("res://assets/characters/gear_helmet_mask.png"),
	"Gear_Cleats": preload("res://assets/characters/gear_cleats_mask.png"),
}
## Hidden while the helmet is on, until each hair style has a helmet version.
const HAIR_MESH_NAME := "HairMesh"

static var _numbered_jersey_mesh: ArrayMesh


## Dresses a player model for a team (issue #196): the team's colours on the
## body (JerseyMaterial) and any gear pieces in DRESS_PIECES on top (equip). Safe
## to call again, say on a recolour: gear already on the model is replaced, never
## doubled. Returns the gear meshes added, by name.
## The big, bulky body (#793) has its tank top, shorts and shoes in the body texture, which
## the jersey colour mask recolours, so no gear piece is laid over it (the placeholder pieces
## were cut for the slim body) and nobody wears a helmet. A gear set fitted to the bulky
## body can go in DRESS_PIECES (numbers return with a fitted Gear_Jersey).
const DRESS_PIECES: Array = []


static func dress(character: Node, colors: UniformColors, jersey_number := -1) -> Dictionary:
	JerseyMaterial.apply(character, colors)
	for piece: String in MASKS:
		var old := character.find_child(piece, true, false)
		if old != null:
			old.get_parent().remove_child(old)
			old.free()
	var added := equip(character, colors, DRESS_PIECES)
	set_jersey_number(character, jersey_number)
	return added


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
		if piece == JERSEY:
			if _numbered_jersey_mesh == null:
				_numbered_jersey_mesh = _with_print_coordinates(mesh.mesh as ArrayMesh)
			mesh.mesh = _numbered_jersey_mesh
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
	if piece == JERSEY:
		result.set_shader_parameter("digit_atlas", DIGITS)
		result.set_shader_parameter("digit_row", colors.jersey_number_font)
		result.set_shader_parameter("number_color", colors.readable_number_color())
	return result


static func set_jersey_number(character: Node, number: int) -> void:
	var jersey := character.find_child(JERSEY, true, false) as MeshInstance3D
	if jersey != null and jersey.material_override is ShaderMaterial:
		jersey.material_override.set_shader_parameter("jersey_number", clampi(number, -1, 99))


## Store the rest-pose position in a vertex attribute so the print follows the
## skinning even across UV seams. Every player shares the resulting mesh.
static func _with_print_coordinates(source: ArrayMesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var coords := PackedFloat32Array()
		coords.resize(vertices.size() * 3)
		for i in vertices.size():
			coords[i * 3] = vertices[i].x
			coords[i * 3 + 1] = vertices[i].y
			coords[i * 3 + 2] = vertices[i].z
		arrays[Mesh.ARRAY_CUSTOM0] = coords
		var surface_data := RenderingServer.mesh_get_surface(source.get_rid(), surface)
		var lods := {}
		var index_stride := RenderingServer.mesh_surface_get_format_index_stride(
				source.surface_get_format(surface), vertices.size())
		for lod: Dictionary in surface_data.get("lods", []):
			var bytes: PackedByteArray = lod["index_data"]
			var indices := PackedInt32Array()
			indices.resize(bytes.size() / index_stride)
			for i in indices.size():
				var offset := i * index_stride
				indices[i] = bytes.decode_u16(offset) if index_stride == 2 else bytes.decode_u32(offset)
			lods[lod["edge_length"]] = indices
		var flags := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		flags |= source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], lods, flags)
	return result
