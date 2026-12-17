# One player as a data record (issue #168, docs/gdd/08): bio, body, 18 ratings.
# Rosters hold arrays of these; nothing here assumes 7 players a side.
class_name PlayerData
extends Resource

## Roster resources and Franchise saves store these IDs.
enum Archetype {
	SPEEDSTER, POSSESSION, BRUISER, FIELD_GENERAL, SCRAMBLER, BALLHAWK, ENFORCER,
	ANCHOR = 7, HYBRID = 8,
}
enum Hand { RIGHT, LEFT }
## Saved IDs: append new styles to keep existing players' looks.
enum HairStyle { BUZZ, AFRO, MOHAWK, FLAT_TOP, DREADS, SPIKY, CURLY, BALD }
## Saved IDs: append new pieces at the end (#891). No helmets (decision 0020).
enum Headwear { NONE, CAP, CAP_BACKWARDS, BEANIE, HEADBAND, DURAG }
## Base = the model's own head; the others are swapped in by PlayerLook.apply_face (#891).
enum Face { BASE, STUBBLE, CLEAN, BEARD }

const SKIN_TONES: Array[Color] = [
	Color("#f6d4bb"), Color("#e8b693"), Color("#d19a73"), Color("#b97d56"),
	Color("#976044"), Color("#784b34"), Color("#573725"), Color("#3e291e"),
]
const HAIR_COLORS: Array[Color] = [
	Color("#201c1c"), Color("#392822"), Color("#673d29"),
	Color("#c5a56b"), Color("#8d4935"), Color("#aaa5a2"),
]
const DEFAULT_SKIN_TONE := 2

const RATING_MIN := 40
const RATING_MAX := 99
const JERSEY_MIN := 0
const JERSEY_MAX := 99
const HEIGHT_MIN_IN := 66 # 5'6"
const HEIGHT_MAX_IN := 82 # 6'10"
const WEIGHT_MIN_LB := 160
const WEIGHT_MAX_LB := 330
const AGE_MIN := 19
const AGE_MAX := 38
const OFFENSE_POSITIONS: Array[StringName] = [&"QB", &"C", &"G", &"HB", &"WR", &"SL"]
const DEFENSE_POSITIONS: Array[StringName] = [&"DL", &"LB", &"CB", &"S"]
## The 18 ratings, in GDD order. Each is an @export below with the same name.
const RATING_NAMES: Array[StringName] = [
	&"speed", &"acceleration", &"agility", &"strength", &"jumping", &"stamina",
	&"catching", &"carrying", &"throw_power", &"throw_accuracy",
	&"elusiveness", &"break_tackle", &"wall_game",
	&"blocking", &"tackling", &"hit_power", &"coverage", &"pass_rush",
	&"awareness", &"style",
]

@export var first_name: String = ""
@export var last_name: String = ""
## Announcer uses this when set.
@export var nickname: String = ""
@export_range(0, 99) var jersey: int = 0
@export var offense_position: StringName = &"WR"
@export var defense_position: StringName = &"CB"
@export var height_in: int = 72
@export var weight_lb: int = 200
@export var dominant_hand: Hand = Hand.RIGHT
@export var age: int = 25
@export var archetype: Archetype = Archetype.SPEEDSTER
## Each generated player rolls helmet on or off (GDD 08).
@export var wears_helmet: bool = true
@export var skin_tone: int = DEFAULT_SKIN_TONE
@export var hair_style: HairStyle = HairStyle.BUZZ
@export var hair_color: int = 0
## Cap, beanie, headband or durag on top of the hair (#891).
@export var headwear: Headwear = Headwear.NONE
## Which head he has (#891).
@export var face: Face = Face.BASE

@export_group("Athletic")
@export_range(40, 99) var speed: int = 60
@export_range(40, 99) var acceleration: int = 60
@export_range(40, 99) var agility: int = 60
@export_range(40, 99) var strength: int = 60
@export_range(40, 99) var jumping: int = 60
@export_range(40, 99) var stamina: int = 60
@export_group("Ball skills")
@export_range(40, 99) var catching: int = 60
@export_range(40, 99) var carrying: int = 60
@export_range(40, 99) var throw_power: int = 60
@export_range(40, 99) var throw_accuracy: int = 60
@export_group("Moves")
@export_range(40, 99) var elusiveness: int = 60
@export_range(40, 99) var break_tackle: int = 60
@export_range(40, 99) var wall_game: int = 60
@export_group("Line and defense")
@export_range(40, 99) var blocking: int = 60
@export_range(40, 99) var tackling: int = 60
@export_range(40, 99) var hit_power: int = 60
@export_range(40, 99) var coverage: int = 60
@export_range(40, 99) var pass_rush: int = 60
@export_group("Mental and flair")
@export_range(40, 99) var awareness: int = 60
@export_range(40, 99) var style: int = 60


func display_name() -> String:
	return "%s %s" % [first_name, last_name]


## Name the announcer says: nickname if set, else last name.
func announcer_name() -> String:
	return nickname if nickname != "" else last_name


func get_rating(rating_name: StringName) -> int:
	assert(RATING_NAMES.has(rating_name), "unknown rating %s" % rating_name)
	return int(get(rating_name))


## Weight in kilograms, for collisions (TackleParticipant.mass_kg).
func mass_kg() -> float:
	return TackleParticipant.lb_to_kg(float(weight_lb))


## Weighted average of ratings for a position (weights from data), rounded.
func overall(position: StringName, weights: OverallWeights) -> int:
	return weights.overall_for(self, position)


func overall_offense(weights: OverallWeights) -> int:
	return overall(offense_position, weights)


func overall_defense(weights: OverallWeights) -> int:
	return overall(defense_position, weights)


## Problems with this record, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if first_name.strip_edges() == "" or last_name.strip_edges() == "":
		errors.append("first and last name are required")
	if jersey < JERSEY_MIN or jersey > JERSEY_MAX:
		errors.append("jersey must be 0 to 99")
	if not OFFENSE_POSITIONS.has(offense_position):
		errors.append("unknown offense position %s" % offense_position)
	if not DEFENSE_POSITIONS.has(defense_position):
		errors.append("unknown defense position %s" % defense_position)
	if height_in < HEIGHT_MIN_IN or height_in > HEIGHT_MAX_IN:
		errors.append("height must be 5'6\" to 6'10\"")
	if weight_lb < WEIGHT_MIN_LB or weight_lb > WEIGHT_MAX_LB:
		errors.append("weight must be 160 to 330 lb")
	if age < AGE_MIN or age > AGE_MAX:
		errors.append("age must be 19 to 38")
	for r in RATING_NAMES:
		var v := get_rating(r)
		if v < RATING_MIN or v > RATING_MAX:
			errors.append("%s must be 40 to 99 (is %d)" % [r, v])
	return errors
