# What a player looks like, from his PlayerData (#888, plan in #763): his body
# type, his size, his hair colour and his skin tone. Every player shares one model and one
# skeleton, so every clip plays on every look. Skin tones (#889), body shapes
# (#890) and heads, hair styles and headwear (#891) build on this.
class_name PlayerLook
extends RefCounted

## Body types, slimmest first. Big man is the Iron Titan body as built; #890
## slims the others with shape keys.
enum BodyType { SPEEDSTER, ATHLETE, FIELD_GENERAL, BRUISER, BIG_MAN }

const DEFAULT_TUNING := preload("res://data/players/player_look_tuning.tres")
const HAIR_MESH_NAME := "HairMesh"
const HEAD_MESH_NAME := "HeadMesh"
const SKIN_MASK := preload("res://assets/characters/base_player_skin_mask.png")
## No jersey regions: the head only takes the skin tone.
const NO_JERSEY := Color(0.0, 0.0, 0.0, 0.5)

## One red texel: the jersey shader reads it as "all primary", so the whole hair
## mesh takes the hair colour and keeps its painted strands.
static var _all_primary_mask: ImageTexture
static var _no_jersey_mask: ImageTexture


static func body_type_for(data: PlayerData, tuning: PlayerLookTuning = DEFAULT_TUNING) -> BodyType:
	if data == null or tuning == null:
		return BodyType.ATHLETE
	if data.weight_lb >= tuning.big_man_min_weight_lb:
		return BodyType.BIG_MAN
	var id := int(data.archetype)
	if id < 0 or id >= tuning.body_type_by_archetype.size():
		return BodyType.ATHLETE
	return tuning.body_type_by_archetype[id] as BodyType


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
	var index := clampi(data.hair_color if data != null else 0, 0, PlayerData.HAIR_COLORS.size() - 1)
	var material := hair.material_override as ShaderMaterial
	if material == null or material.shader != JerseyMaterial.SHADER:
		material = ShaderMaterial.new()
		material.shader = JerseyMaterial.SHADER
		material.set_shader_parameter("albedo_texture", JerseyMaterial.ALBEDO)
		material.set_shader_parameter("normal_texture", JerseyMaterial.NORMAL)
		material.set_shader_parameter("mask_texture", _mask())
		material.set_shader_parameter("detail_reference", Vector3(tuning.hair_detail_reference, 1.0, 1.0))
		hair.material_override = material
	material.set_shader_parameter("primary_color", PlayerData.HAIR_COLORS[index])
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
	var material := head.material_override as ShaderMaterial
	if material == null or material.shader != JerseyMaterial.SHADER:
		material = ShaderMaterial.new()
		material.shader = JerseyMaterial.SHADER
		material.set_shader_parameter("albedo_texture", JerseyMaterial.ALBEDO)
		material.set_shader_parameter("normal_texture", JerseyMaterial.NORMAL)
		material.set_shader_parameter("mask_texture", _solid(NO_JERSEY))
		head.material_override = material
	_set_skin(material, tone, tuning)
	return material


static func _set_skin(material: ShaderMaterial, tone: Color, tuning: PlayerLookTuning) -> void:
	material.set_shader_parameter("skin_mask_texture", SKIN_MASK)
	material.set_shader_parameter("skin_reference", tuning.skin_reference)
	# Light tones are dimmed a little, or their painted highlights blow out to white.
	var dim := lerpf(1.0, tuning.light_skin_exposure, clampf(tone.get_luminance(), 0.0, 1.0))
	material.set_shader_parameter("skin_color", Color(tone.r * dim, tone.g * dim, tone.b * dim))
	material.set_shader_parameter("skin_amount", 1.0)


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
