# What a player looks like, from his PlayerData (#888, plan in #763): his body
# type, his size and his hair colour. Every player shares one model and one
# skeleton, so every clip plays on every look. Skin tones (#889), body shapes
# (#890) and heads, hair styles and headwear (#891) build on this.
class_name PlayerLook
extends RefCounted

## Body types, slimmest first. Big man is the Iron Titan body as built; #890
## slims the others with shape keys.
enum BodyType { SPEEDSTER, ATHLETE, FIELD_GENERAL, BRUISER, BIG_MAN }

const DEFAULT_TUNING := preload("res://data/players/player_look_tuning.tres")
const HAIR_MESH_NAME := "HairMesh"

## One red texel: the jersey shader reads it as "all primary", so the whole hair
## mesh takes the hair colour and keeps its painted strands.
static var _all_primary_mask: ImageTexture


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


static func _mask() -> ImageTexture:
	if _all_primary_mask == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color(1.0, 0.0, 0.0, 0.5))
		_all_primary_mask = ImageTexture.create_from_image(image)
	return _all_primary_mask
