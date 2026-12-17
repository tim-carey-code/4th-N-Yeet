# What a player looks like, from his PlayerData (#888, plan in #763): his body
# type, his size, his hair colour, his skin tone, and his hair style and headwear
# (#891), hung on the Head bone. Every player shares one model and one
# skeleton, so every clip plays on every look. Skin tones (#889), body shapes
# (#890) and heads, hair styles and headwear (#891) build on this.
class_name PlayerLook
extends RefCounted

## Body types, slimmest first. Big man is the Iron Titan body as built; the others
## slim it with the body mesh's "lean" shape (#890).
enum BodyType { SPEEDSTER, ATHLETE, FIELD_GENERAL, BRUISER, BIG_MAN }

const DEFAULT_TUNING := preload("res://data/players/player_look_tuning.tres")
const HAIR_MESH_NAME := "HairMesh"
const HEAD_MESH_NAME := "HeadMesh"
## The body mesh's slimming shape, written by tools/art/body_shapes.py (#890).
const LEAN_SHAPE := &"lean"
const SKIN_MASK := preload("res://assets/characters/base_player_skin_mask.png")
## No jersey regions: the head only takes the skin tone.
const NO_JERSEY := Color(0.0, 0.0, 0.0, 0.5)
## Holds the hair style and headwear pieces under the model's skeleton.
const HEAD_SLOT_NAME := "LookHead"
const HEAD_BONE := &"Head"
const TEAM_COLORS_META := &"look_team_colors"
const TINT_META := &"look_tint"
const BASE_HEAD_META := &"look_base_head"
const FACE_META := &"look_face"
const HEAD_MATERIAL_META := &"look_head_material"

## One red texel: the jersey shader reads it as "all primary", so the whole hair
## mesh takes the hair colour and keeps its painted strands.
static var _all_primary_mask: ImageTexture
static var _no_jersey_mask: ImageTexture
static var _face_cache := {}


static func body_type_for(data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> BodyType:
	if data == null or tuning == null:
		return BodyType.ATHLETE
	if data.weight_lb >= tuning.big_man_min_weight_lb:
		return BodyType.BIG_MAN
	var id := int(data.archetype)
	if id < 0 or id >= tuning.body_type_by_archetype.size():
		return BodyType.ATHLETE
	return tuning.body_type_by_archetype[id] as BodyType


## How lean the player's body is drawn: the weight of the body's "lean" shape (#890).
static func lean_for(data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> float:
	if tuning == null:
		return 0.0
	var type := body_type_for(data, tuning)
	return tuning.lean_by_body_type[type] if type < tuning.lean_by_body_type.size() else 0.0


## Slims the body under `model` to the player's body type (#890). Safe to call again.
## Returns the lean weight set, or -1.0 when the model has no body with a lean shape.
static func apply_body_shape(model: Node, data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> float:
	var body := model.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D
	if body == null or body.mesh == null:
		return -1.0
	var shape := body.find_blend_shape_by_name(LEAN_SHAPE)
	if shape < 0:
		return -1.0
	var lean := lean_for(data, tuning)
	body.set_blend_shape_value(shape, lean)
	return lean


## Whole-body scale from height: the reference height is 1.0, clamped to the
## range the clips stay clean in. The height on the player card stays true.
static func scale_for(data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> float:
	if data == null or tuning == null:
		return 1.0
	return clampf(float(data.height_in) / tuning.reference_height_in, tuning.scale_min, tuning.scale_max)


## Tints the hair under `model` to the player's hair colour. Safe to call again.
## Returns the hair material, or null when the model has no hair mesh.
static func apply_hair(model: Node, data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> ShaderMaterial:
	if model == null:
		return null
	var hair := model.find_child(HAIR_MESH_NAME, true, false) as MeshInstance3D
	if hair == null:
		return null
	var material := hair.material_override as ShaderMaterial
	if material == null or material.shader != JerseyMaterial.SHADER:
		material = _tint_material(JerseyMaterial.ALBEDO, JerseyMaterial.NORMAL, tuning.hair_detail_reference)
		hair.material_override = material
	material.set_shader_parameter("primary_color", hair_color_of(data, tuning))
	return material


## The colour of the short base hair: the hair colour, the skin tone when bald, or a dark
## buzz (skin mixed with the hair colour) under a style with shaved sides, like a mohawk (#891).
static func hair_color_of(data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> Color:
	if data != null and data.hair_style == PlayerData.HairStyle.BALD:
		return shown_skin(data, tuning)
	var index := clampi(data.hair_color if data != null else 0, 0, PlayerData.HAIR_COLORS.size() - 1)
	var hair: Color = PlayerData.HAIR_COLORS[index]
	var piece := _piece(tuning.hair_pieces, data.hair_style) if data != null and tuning != null else null
	if piece != null and piece.bare_scalp and _piece(tuning.headwear_pieces, data.headwear) == null:
		return shown_skin(data, tuning).lerp(hair, tuning.shaved_hair_mix)
	return hair


## Puts the player's hair style and headwear on the model's Head bone (#891), replacing
## what was there. Headwear hides the hair style unless it shows hair (a headband); the
## short base hair stays as a scalp under everything. Team-coloured pieces take the colours
## Gear.dress last gave the model (set_team_colors). Returns the pieces added.
static func apply_head(model: Node, data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> Array[MeshInstance3D]:
	var added: Array[MeshInstance3D] = []
	if model == null or data == null or tuning == null:
		return added
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return added
	var skeleton := skeletons[0] as Skeleton3D
	var bone := skeleton.find_bone(HEAD_BONE)
	if bone < 0:
		return added
	var slot := skeleton.get_node_or_null(HEAD_SLOT_NAME) as BoneAttachment3D
	if slot == null:
		slot = BoneAttachment3D.new()
		slot.name = HEAD_SLOT_NAME
		skeleton.add_child(slot)
		slot.bone_name = HEAD_BONE
	for child in slot.get_children():
		slot.remove_child(child)
		child.queue_free()
	var headwear := _piece(tuning.headwear_pieces, data.headwear)
	var hair := _piece(tuning.hair_pieces, data.hair_style)
	var pieces: Array[HeadPiece] = []
	if hair != null and (headwear == null or headwear.shows_hair):
		pieces.append(hair)
	if headwear != null:
		pieces.append(headwear)
	# The pieces are modelled in the skeleton's rest space; the slot follows the Head bone.
	var rest_inverse := skeleton.get_bone_global_rest(bone).affine_inverse()
	var colors := _team_colors_for(model)
	for piece in pieces:
		var mesh := _mesh_of(piece)
		if mesh == null:
			continue
		mesh.transform = rest_inverse
		slot.add_child(mesh)
		mesh.set_meta(TINT_META, piece.tint)
		_tint_piece(mesh, piece, data, colors, tuning)
		added.append(mesh)
	return added


## Keeps the team's colours on the model for its team-coloured headwear (#891), now and
## for pieces added later. Gear.dress calls it.
static func set_team_colors(model: Node, colors: UniformColors) -> void:
	if model == null or colors == null:
		return
	model.set_meta(TEAM_COLORS_META, colors)
	var slot := model.find_child(HEAD_SLOT_NAME, true, false)
	if slot == null:
		return
	for mesh in slot.get_children():
		if mesh is MeshInstance3D and mesh.material_override is ShaderMaterial and mesh.has_meta(TINT_META):
			var color: Variant = _team_color(int(mesh.get_meta(TINT_META)), colors)
			if color != null:
				(mesh.material_override as ShaderMaterial).set_shader_parameter("primary_color", color)


## The colours set_team_colors left on this node or the body above it (a visual's controller).
static func _team_colors_for(node: Node) -> UniformColors:
	while node != null:
		if node.has_meta(TEAM_COLORS_META):
			return node.get_meta(TEAM_COLORS_META) as UniformColors
		node = node.get_parent()
	return null


static func _piece(list: Array[HeadPiece], id: int) -> HeadPiece:
	return list[id] if id >= 0 and id < list.size() else null


static func _mesh_of(piece: HeadPiece) -> MeshInstance3D:
	if piece.scene == null:
		return null
	var root := piece.scene.instantiate()
	var found := root.find_children("*", "MeshInstance3D", true, false)
	var mesh := (found[0] if not found.is_empty() else null) as MeshInstance3D
	if mesh != null:
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
	root.free()
	return mesh


static func _tint_piece(mesh: MeshInstance3D, piece: HeadPiece, data: PlayerData, colors: UniformColors,
		tuning: PlayerLookTuning) -> void:
	if piece.tint == HeadPiece.Tint.NONE or mesh.mesh == null or mesh.mesh.get_surface_count() == 0:
		return
	var source := mesh.mesh.surface_get_material(0) as BaseMaterial3D
	if source == null or source.albedo_texture == null:
		return
	var material := _tint_material(source.albedo_texture, source.normal_texture, piece.detail_reference)
	mesh.material_override = material
	if piece.tint == HeadPiece.Tint.HAIR:
		material.set_shader_parameter("primary_color",
				PlayerData.HAIR_COLORS[clampi(data.hair_color, 0, PlayerData.HAIR_COLORS.size() - 1)])
	elif colors != null:
		material.set_shader_parameter("primary_color", _team_color(piece.tint, colors))
	else:
		material.set_shader_parameter("primary_color", Color(0.8, 0.8, 0.8))


static func _team_color(tint: int, colors: UniformColors) -> Variant:
	match tint:
		HeadPiece.Tint.TEAM_PRIMARY:
			return colors.primary
		HeadPiece.Tint.TEAM_SECONDARY:
			return colors.secondary
		HeadPiece.Tint.TEAM_TRIM:
			return colors.trim
	return null


## The jersey shader with an all-primary mask: the whole mesh takes primary_color and keeps
## its painted shading (brightness over `reference`).
static func _tint_material(albedo: Texture2D, normal: Texture2D, reference: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = JerseyMaterial.SHADER
	material.set_shader_parameter("albedo_texture", albedo)
	if normal != null:
		material.set_shader_parameter("normal_texture", normal)
	else:
		material.set_shader_parameter("normal_strength", 0.0)
	material.set_shader_parameter("mask_texture", _mask())
	material.set_shader_parameter("detail_reference", Vector3(reference, 1.0, 1.0))
	return material


## Tints the skin on the body and head under `model` to the player's skin tone (#889),
## keeping the painted shading. The body keeps its team material (Gear.dress) and only
## gets the skin values; an undressed body keeps its painted skin. The head gets its own
## material. Safe to call again. Returns the head material, or null without a head.
static func apply_skin(model: Node, data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> ShaderMaterial:
	if model == null:
		return null
	var tone := PlayerData.SKIN_TONES[clampi(data.skin_tone if data != null else PlayerData.DEFAULT_SKIN_TONE,
			0, PlayerData.SKIN_TONES.size() - 1)]
	var body := model.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D
	if body != null and body.material_override is ShaderMaterial \
			and (body.material_override as ShaderMaterial).shader == JerseyMaterial.SHADER:
		_set_skin(body.material_override as ShaderMaterial, tone, tuning)
	var head := model.find_child(HEAD_MESH_NAME, true, false) as MeshInstance3D
	if head == null:
		return null
	var material := head.get_meta(HEAD_MATERIAL_META) as ShaderMaterial if head.has_meta(HEAD_MATERIAL_META) else null
	if material == null and head.material_override is ShaderMaterial \
			and (head.material_override as ShaderMaterial).shader == JerseyMaterial.SHADER:
		material = head.material_override as ShaderMaterial
	if material == null:
		material = ShaderMaterial.new()
		material.shader = JerseyMaterial.SHADER
		material.set_shader_parameter("albedo_texture", JerseyMaterial.ALBEDO)
		material.set_shader_parameter("normal_texture", JerseyMaterial.NORMAL)
		material.set_shader_parameter("mask_texture", _solid(NO_JERSEY))
	head.set_meta(HEAD_MATERIAL_META, material)
	_set_skin(material, tone, tuning)
	var face := head.get_meta(FACE_META) as HeadFace if head.has_meta(FACE_META) else null
	if face == null or head.mesh == null:
		head.material_override = material
		return material
	# A swapped head (#891): the base neck keeps the body atlas, the new head its own texture.
	head.material_override = null
	var face_material: ShaderMaterial = null
	for i in head.mesh.get_surface_count():
		var source := head.mesh.surface_get_material(i)
		if source != null and source.resource_name == HeadFace.ATLAS_SURFACE:
			head.set_surface_override_material(i, material)
			continue
		face_material = _face_material(head, i, source as BaseMaterial3D)
		face_material.set_shader_parameter("skin_mask_texture", face.skin_mask)
		face_material.set_shader_parameter("skin_reference", face.skin_reference)
		face_material.set_shader_parameter("skin_color", _dimmed(tone, tuning))
		face_material.set_shader_parameter("skin_amount", 1.0)
	return face_material if face_material != null else material


## Swaps the model's head for the player's face (#891), or puts the base head back. The new
## head hides the short base hair (it has its own painted). Hair styles and headwear still
## fit, since the new heads are sized to the base skull. Safe to call again.
static func apply_face(model: Node, data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> MeshInstance3D:
	if model == null or tuning == null:
		return null
	var head := model.find_child(HEAD_MESH_NAME, true, false) as MeshInstance3D
	if head == null:
		return null
	if not head.has_meta(BASE_HEAD_META):
		head.set_meta(BASE_HEAD_META, [head.mesh, head.skin])
	var face: HeadFace = null
	if data != null and data.face >= 0 and data.face < tuning.faces.size():
		face = tuning.faces[data.face]
	var parts: Array = head.get_meta(BASE_HEAD_META) if face == null else _face_parts(face)
	if parts.is_empty():
		face = null
		parts = head.get_meta(BASE_HEAD_META)
	if head.mesh != parts[0]:
		for i in head.get_surface_override_material_count():
			head.set_surface_override_material(i, null)
	head.mesh = parts[0] as Mesh
	head.skin = parts[1] as Skin
	if face == null:
		head.remove_meta(FACE_META)
	else:
		head.set_meta(FACE_META, face)
	var hair := model.find_child(HAIR_MESH_NAME, true, false) as Node3D
	if hair != null:
		hair.visible = face == null
	apply_skin(model, data, tuning)
	return head


## The fitted head's mesh and skin, loaded once per face.
static func _face_parts(face: HeadFace) -> Array:
	if _face_cache.has(face):
		return _face_cache[face]
	var parts: Array = []
	if face.scene != null:
		var root := face.scene.instantiate()
		var meshes := root.find_children("*", "MeshInstance3D", true, false)
		if not meshes.is_empty():
			var source := meshes[0] as MeshInstance3D
			parts = [source.mesh, source.skin]
		root.free()
	_face_cache[face] = parts
	return parts


## The swapped head's own material for surface `index`: the jersey shader with no jersey,
## reading the head's texture, so only the skin takes the tone. Kept on the mesh.
static func _face_material(head: MeshInstance3D, index: int, source: BaseMaterial3D) -> ShaderMaterial:
	var current := head.get_surface_override_material(index) as ShaderMaterial
	if current != null and current.shader == JerseyMaterial.SHADER:
		return current
	var material := ShaderMaterial.new()
	material.shader = JerseyMaterial.SHADER
	material.set_shader_parameter("mask_texture", _solid(NO_JERSEY))
	if source != null:
		material.set_shader_parameter("albedo_texture", source.albedo_texture)
		if source.normal_texture != null:
			material.set_shader_parameter("normal_texture", source.normal_texture)
		else:
			material.set_shader_parameter("normal_strength", 0.0)
	head.set_surface_override_material(index, material)
	return material


static func _set_skin(material: ShaderMaterial, tone: Color, tuning: PlayerLookTuning) -> void:
	material.set_shader_parameter("skin_mask_texture", SKIN_MASK)
	material.set_shader_parameter("skin_reference", tuning.skin_reference)
	material.set_shader_parameter("skin_color", _dimmed(tone, tuning))
	material.set_shader_parameter("skin_amount", 1.0)


## The skin tone as drawn: light tones are dimmed a little, or their painted highlights blow
## out to white.
static func shown_skin(data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> Color:
	var tone := PlayerData.SKIN_TONES[clampi(data.skin_tone if data != null else PlayerData.DEFAULT_SKIN_TONE,
			0, PlayerData.SKIN_TONES.size() - 1)]
	return _dimmed(tone, tuning)


static func _dimmed(tone: Color, tuning: PlayerLookTuning) -> Color:
	var dim := lerpf(1.0, tuning.light_skin_exposure, clampf(tone.get_luminance(), 0.0, 1.0))
	return Color(tone.r * dim, tone.g * dim, tone.b * dim)


static func _mask() -> ImageTexture:
	if _all_primary_mask == null:
		_all_primary_mask = _solid(Color(1.0, 0.0, 0.0, 0.5))
	return _all_primary_mask


static func _solid(color: Color) -> ImageTexture:
	if color == NO_JERSEY and _no_jersey_mask != null:
		return _no_jersey_mask
	var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var texture := ImageTexture.create_from_image(image)
	if color == NO_JERSEY:
		_no_jersey_mask = texture
	return texture
