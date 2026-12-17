# A player on the user's franchise roster (issue #181, docs/gdd/09). Ratings are
# copied from his PlayerData when the franchise starts and then grow with
# attribute points and the offseason, so the shared PlayerData resources are
# never changed. Adds what only a franchise needs: potential (the hard cap for
# any rating), the hidden retirement age and the "final season" tag; the look
# and archetype he was created with (issue #194, so drafted prospects keep
# theirs); and boosts, the +1s attribute points bought, so a respec can undo
# them (FranchiseProgression.respec).
class_name FranchisePlayer
extends RefCounted

var first_name: String = ""
var last_name: String = ""
var jersey: int = 0
var age: int = 0
## Rating name (String) -> int, one per PlayerData.RATING_NAMES.
var ratings: Dictionary = {}
## No rating can be raised above this (GDD 09: max 99).
var potential: int = 0
## Hidden: he retires in the offseason he reaches this age.
var retirement_age: int = 0
## Shown to the player: the coming season is his last.
var final_season: bool = false
## A PlayerData.Archetype value.
var archetype: int = 0
var height_in: int = 72
var weight_lb: int = 200
## A PlayerData.Hand value.
var dominant_hand: int = 0
var wears_helmet: bool = false  # no helmets (Haymaker, #793); kept so old saves still load
var skin_tone: int = PlayerData.DEFAULT_SKIN_TONE
var hair_style: int = PlayerData.HairStyle.BUZZ
var hair_color: int = 0
## PlayerData.Face and PlayerData.Headwear values (#892).
var face: int = PlayerData.Face.BASE
var headwear: int = PlayerData.Headwear.NONE
## Rating name (String) -> how many +1 attribute points bought there. Respec
## takes these back off the ratings and refunds the points.
var boosts: Dictionary = {}
## Attribute points spent on boosts so far.
var spent_points: int = 0


## A franchise player from a roster record. rng rolls the hidden retirement age
## and the potential, so the same seed gives the same franchise.
static func from_player_data(pd: PlayerData, rng: RandomNumberGenerator, tuning: FranchiseTuning) -> FranchisePlayer:
	var p := FranchisePlayer.new()
	p.first_name = pd.first_name
	p.last_name = pd.last_name
	p.jersey = pd.jersey
	p.age = pd.age
	p.archetype = int(pd.archetype)
	p.height_in = pd.height_in
	p.weight_lb = pd.weight_lb
	p.dominant_hand = int(pd.dominant_hand)
	p.wears_helmet = false
	p.skin_tone = pd.skin_tone
	p.hair_style = pd.hair_style
	p.hair_color = pd.hair_color
	p.face = pd.face
	p.headwear = pd.headwear
	var best := 0
	for r in PlayerData.RATING_NAMES:
		var v := pd.get_rating(r)
		p.ratings[String(r)] = v
		best = maxi(best, v)
	p.potential = mini(best + rng.randi_range(tuning.potential_headroom_min, tuning.potential_headroom_max),
		tuning.rating_cap)
	p.retirement_age = roll_retirement_age(rng, tuning)
	p.update_final_season()
	return p


## A roster player from a drafted prospect (issue #194): everything is already
## rolled and stored on the prospect, so this copies and never rolls.
static func from_prospect(prospect: FranchiseProspects.Prospect) -> FranchisePlayer:
	var p := FranchisePlayer.new()
	p.first_name = prospect.first_name
	p.last_name = prospect.last_name
	p.jersey = prospect.jersey
	p.age = prospect.age
	p.archetype = prospect.archetype
	p.height_in = prospect.height_in
	p.weight_lb = prospect.weight_lb
	p.dominant_hand = prospect.dominant_hand
	p.wears_helmet = false
	p.skin_tone = prospect.skin_tone
	p.hair_style = prospect.hair_style
	p.hair_color = prospect.hair_color
	p.face = prospect.face
	p.headwear = prospect.headwear
	for r in PlayerData.RATING_NAMES:
		p.ratings[String(r)] = int(prospect.ratings.get(String(r), PlayerData.RATING_MIN))
	p.potential = prospect.potential
	p.retirement_age = prospect.retirement_age
	p.update_final_season()
	return p


## A hidden retirement age from the tuning's weighted range.
static func roll_retirement_age(rng: RandomNumberGenerator, tuning: FranchiseTuning) -> int:
	return tuning.retirement_age_min + rng.rand_weighted(tuning.retirement_age_weights)


func get_rating(rating_name: StringName) -> int:
	return int(ratings.get(String(rating_name), 0))


func set_rating(rating_name: StringName, value: int) -> void:
	ratings[String(rating_name)] = value


## True when he retires at the next offseason, so this season is his last.
func update_final_season() -> void:
	final_season = age + 1 >= retirement_age


func display_name() -> String:
	return "%s %s" % [first_name, last_name]


func to_dict() -> Dictionary:
	return {
		"first_name": first_name,
		"last_name": last_name,
		"jersey": jersey,
		"age": age,
		"ratings": ratings.duplicate(),
		"potential": potential,
		"retirement_age": retirement_age,
		"final_season": final_season,
		"archetype": archetype,
		"height_in": height_in,
		"weight_lb": weight_lb,
		"dominant_hand": dominant_hand,
		"wears_helmet": wears_helmet,
		"skin_tone": skin_tone,
		"hair_style": hair_style,
		"hair_color": hair_color,
		"face": face,
		"headwear": headwear,
		"boosts": boosts.duplicate(),
		"spent_points": spent_points,
	}


static func from_dict(d: Dictionary) -> FranchisePlayer:
	var p := FranchisePlayer.new()
	p.first_name = str(d.get("first_name", ""))
	p.last_name = str(d.get("last_name", ""))
	p.jersey = int(d.get("jersey", 0))
	p.age = int(d.get("age", 0))
	var r: Dictionary = d.get("ratings", {})
	for key in r:
		p.ratings[str(key)] = int(r[key])
	p.potential = int(d.get("potential", 0))
	p.retirement_age = int(d.get("retirement_age", 0))
	p.final_season = bool(d.get("final_season", false))
	p.archetype = int(d.get("archetype", 0))
	p.height_in = int(d.get("height_in", 72))
	p.weight_lb = int(d.get("weight_lb", 200))
	p.dominant_hand = int(d.get("dominant_hand", 0))
	p.wears_helmet = false  # ignore saved flags (no helmets, #793)
	p.skin_tone = clampi(int(d.get("skin_tone", PlayerData.DEFAULT_SKIN_TONE)), 0, PlayerData.SKIN_TONES.size() - 1)
	p.hair_style = clampi(int(d.get("hair_style", PlayerData.HairStyle.BUZZ)), 0, PlayerData.HairStyle.size() - 1)
	p.hair_color = clampi(int(d.get("hair_color", 0)), 0, PlayerData.HAIR_COLORS.size() - 1)
	p.face = clampi(int(d.get("face", PlayerData.Face.BASE)), 0, PlayerData.Face.size() - 1)
	p.headwear = clampi(int(d.get("headwear", PlayerData.Headwear.NONE)), 0, PlayerData.Headwear.size() - 1)
	var b: Dictionary = d.get("boosts", {})
	for key in b:
		p.boosts[str(key)] = int(b[key])
	p.spent_points = int(d.get("spent_points", 0))
	return p
