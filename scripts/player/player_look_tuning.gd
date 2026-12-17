# Tuning for PlayerLook (#888, plan in #763): how a player's data turns into the
# look of his body (body type, size, hair colour). Values live in
# data/players/player_look_tuning.tres. Numbers there are first GUESSES for Tim's
# playtest, except the scale limits, which were measured safe for the clips.
# Script defaults are 0.0 on purpose, so a missing field shows up in validate().
class_name PlayerLookTuning
extends Resource

## Height drawn at the model's own size (inches). Taller players draw bigger.
@export var reference_height_in: float = 0.0
## Smallest and largest whole-body scale. 0.95 to 1.06 keeps the feet on the turf
## in every clip (measured 2026-12-14); past that the pair clips miss their contacts.
@export var scale_min: float = 0.0
@export var scale_max: float = 0.0
## Body type by PlayerData.Archetype id (index = id). Values are PlayerLook.BodyType.
@export var body_type_by_archetype: Array[int] = []
## Anyone this heavy or heavier is a Big man, whatever his archetype.
@export var big_man_min_weight_lb: int = 0
## How far each body type (index = PlayerLook.BodyType) slims the bulky base body (#890):
## the weight of the body mesh's "lean" shape, 0 = the Iron Titan as is, 1 = a lean speedster.
@export var lean_by_body_type: Array[float] = []
## Average linear brightness of the hair texels in the body atlas, so the tint
## keeps the painted strands (measured from base_player_texture_0.png).
@export var hair_detail_reference: float = 0.0
## How much of the hair colour the short base hair keeps under a style with shaved sides
## (a mohawk): 0 = bare skin, 1 = full hair colour. A dark buzz reads as shaved, bare skin
## shows the base scalp's flat paint and seams.
@export var shaved_hair_mix: float = 0.0
## Average linear brightness of the skin texels in the body atlas, printed by
## tools/art/bake_skin_mask.py, so a new skin tone keeps the painted shading.
@export var skin_reference: float = 0.0
## Brightness kept by the lightest skin tone (the darkest keeps all of it); tones in
## between scale by their own lightness, so light skin keeps its shading.
@export var light_skin_exposure: float = 0.0
## Hair pieces by PlayerData.HairStyle id (index = id). Null = the base model's own short hair
## (Buzz) or none (Bald, where the short hair takes the skin tone).
@export var hair_pieces: Array[HeadPiece] = []
## Headwear by PlayerData.Headwear id (index = id). Null = none.
@export var headwear_pieces: Array[HeadPiece] = []
## Heads by PlayerData.Face id (index = id). Null = the base model's own head.
@export var faces: Array[HeadFace] = []


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if reference_height_in <= 0.0:
		errors.append("reference_height_in must be above 0")
	if scale_min <= 0.0 or scale_max < scale_min:
		errors.append("scale_min must be above 0 and at most scale_max")
	if body_type_by_archetype.size() < PlayerData.Archetype.size():
		errors.append("body_type_by_archetype needs one entry per archetype")
	for type in body_type_by_archetype:
		if type < 0 or type >= PlayerLook.BodyType.size():
			errors.append("unknown body type %d in body_type_by_archetype" % type)
	if lean_by_body_type.size() < PlayerLook.BodyType.size():
		errors.append("lean_by_body_type needs one entry per body type")
	for lean in lean_by_body_type:
		if lean < 0.0 or lean > 1.0:
			errors.append("lean_by_body_type entries must be 0 to 1")
	if big_man_min_weight_lb <= 0:
		errors.append("big_man_min_weight_lb must be above 0")
	if hair_detail_reference <= 0.0:
		errors.append("hair_detail_reference must be above 0")
	if shaved_hair_mix <= 0.0 or shaved_hair_mix > 1.0:
		errors.append("shaved_hair_mix must be above 0 and at most 1")
	if light_skin_exposure <= 0.0 or light_skin_exposure > 1.0:
		errors.append("light_skin_exposure must be above 0 and at most 1")
	if hair_pieces.size() < PlayerData.HairStyle.size():
		errors.append("hair_pieces needs one entry per hair style")
	if headwear_pieces.size() < PlayerData.Headwear.size():
		errors.append("headwear_pieces needs one entry per headwear")
	if faces.size() < PlayerData.Face.size():
		errors.append("faces needs one entry per face")
	for face in faces:
		if face != null:
			errors.append_array(face.validate())
	for piece in hair_pieces + headwear_pieces:
		if piece != null:
			errors.append_array(piece.validate())
	if skin_reference <= 0.0:
		errors.append("skin_reference must be above 0")
	return errors
