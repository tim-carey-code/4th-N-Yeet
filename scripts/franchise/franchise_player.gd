# A player on the user's franchise roster (issue #181, docs/gdd/09). Ratings are
# copied from his PlayerData when the franchise starts and then grow with
# attribute points and the offseason, so the shared PlayerData resources are
# never changed. Adds what only a franchise needs: potential (the hard cap for
# any rating), the hidden retirement age and the "final season" tag.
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


## A franchise player from a roster record. rng rolls the hidden retirement age
## and the potential, so the same seed gives the same franchise.
static func from_player_data(pd: PlayerData, rng: RandomNumberGenerator, tuning: FranchiseTuning) -> FranchisePlayer:
	var p := FranchisePlayer.new()
	p.first_name = pd.first_name
	p.last_name = pd.last_name
	p.jersey = pd.jersey
	p.age = pd.age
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
	return p
