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

## Where the number sits on the bulky body's tank (#793): the top edge and the height it
## drops over, and the half widths of the front and back prints, in the body's rest pose.
const PRINT_TOP := 1.37
const PRINT_DROP := 0.27
const PRINT_WIDTH := Vector2(0.30, 0.32)

static var _numbered_jersey_mesh: ArrayMesh
## The body mesh with its print coordinates, by the imported mesh it came from.
static var _numbered_body_meshes: Dictionary = {}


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
	var body_material := JerseyMaterial.apply(character, colors)
	if body_material != null:
		_make_body_numberable(character, body_material, colors)
		# The new body material starts with painted skin: put the player's tone back (#889).
		var data := character.get("player_data") as PlayerData
		if data != null:
			PlayerLook.apply_skin(character, data)
	for piece: String in MASKS:
		var old := character.find_child(piece, true, false)
		if old != null:
			old.get_parent().remove_child(old)
			old.free()
	var added := equip(character, colors, DRESS_PIECES)
	set_jersey_number(character, jersey_number)
	# Caps, beanies, headbands and durags wear the team's colours (#891).
	PlayerLook.set_team_colors(character, colors)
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
	for name: String in [JERSEY, JerseyMaterial.BODY_MESH_NAME]:
		var mesh := character.find_child(name, true, false) as MeshInstance3D
		if mesh != null and mesh.material_override is ShaderMaterial:
			mesh.material_override.set_shader_parameter("jersey_number", clampi(number, -1, 99))


## The number is printed on the body's own tank top, so the body mesh carries its rest-pose
## position (see _with_print_coordinates) and its material the digits.
static func _make_body_numberable(character: Node, material: ShaderMaterial, colors: UniformColors) -> void:
	var body := character.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D
	if body == null or not body.mesh is ArrayMesh:
		return
	var source := body.mesh as ArrayMesh
	if not source.has_meta("numbered"):
		if not _numbered_body_meshes.has(source):
			var numbered := _with_print_coordinates(source)
			numbered.set_meta("numbered", true)
			_numbered_body_meshes[source] = numbered
		var shapes := PackedFloat32Array()
		for i in source.get_blend_shape_count():
			shapes.append(body.get_blend_shape_value(i))
		body.mesh = _numbered_body_meshes[source]
		# Keep the body shape (#890) across the swap.
		for i in shapes.size():
			body.set_blend_shape_value(i, shapes[i])
	material.set_shader_parameter("digit_atlas", DIGITS)
	material.set_shader_parameter("digit_row", colors.jersey_number_font)
	material.set_shader_parameter("number_color", colors.readable_number_color())
	material.set_shader_parameter("print_top", PRINT_TOP)
	material.set_shader_parameter("print_drop", PRINT_DROP)
	material.set_shader_parameter("print_width", PRINT_WIDTH)


## Store the rest-pose position in a vertex attribute so the print follows the
## skinning even across UV seams. Every player shares the resulting mesh.
static func _with_print_coordinates(source: ArrayMesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	# Body shapes (#890) come along.
	result.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		result.add_blend_shape(source.get_blend_shape_name(i))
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
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays,
				source.surface_get_blend_shape_arrays(surface), lods, flags)
	return result
