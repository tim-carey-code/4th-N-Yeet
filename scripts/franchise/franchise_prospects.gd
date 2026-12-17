# Prospects for the Franchise drafts (issue #194, docs/gdd/09): young players
# generated from a seed for the preseason Street Draft and the offseason Rookie
# Draft, plus the scouting math. A prospect shows a rating RANGE until scout
# points narrow it. The first scout also shows a potential grade estimate.
# Node-free, JSON-safe and deterministic: the same seed generates the same pool.
#
# Draft boards: the AI teams rank prospects by FranchiseProspects.Prospect's
# true quality (potential-weighted); the user only ever sees ranges.
class_name FranchiseProspects
extends RefCounted

## Fictional name pools (docs/decisions/0006: all-male rosters). 40 x 44
## combinations, so a 96-prospect pool can retry the odd duplicate.
const FIRST_NAMES: PackedStringArray = [
	"Ace", "Bam", "Cash", "Dax", "Deon", "Eli", "Ferg", "Gage", "Hank", "Ivo",
	"Jax", "Kade", "Leon", "Mace", "Nico", "Omar", "Pax", "Quill", "Rocco",
	"Satch", "Taj", "Uno", "Vince", "Wally", "Xan", "Yuri", "Zeke", "Boris",
	"Carl", "Denny", "Emil", "Franco", "Gus", "Hugo", "Ivan", "Jonas", "Kip",
	"Lamar", "Milo", "Norbert",
]
const LAST_NAMES: PackedStringArray = [
	"Barker", "Calloway", "Dornan", "Ellery", "Fontaine", "Grimaldi",
	"Hastings", "Iverson", "Jansen", "Kowalski", "Lindqvist", "Mercer",
	"Novak", "Okafor", "Petrov", "Quintana", "Ruiz", "Salazar", "Tanaka",
	"Ueda", "Volkov", "Whitlock", "Yarrow", "Zamora", "Ashford", "Brixton",
	"Easton", "Fenwick", "Garland", "Hobbes", "Ingram", "Jessup", "Kestrel",
	"Larkin", "Muldoon", "Nakamura", "Overton", "Pruitt", "Quimby",
	"Rasmussen", "Sloane", "Thibault", "Underwood", "Winslow",
]

## The ratings an archetype is built around; each prospect rolls these up by
## prospect_archetype_boost. Structural (like PlayerData.RATING_NAMES), not
## tuning: the size of the boost is a tuning value.
const ARCHETYPE_RATINGS: Dictionary = {
	PlayerData.Archetype.SPEEDSTER: [&"speed", &"acceleration", &"agility", &"elusiveness"],
	PlayerData.Archetype.POSSESSION: [&"catching", &"carrying", &"awareness", &"wall_game"],
	PlayerData.Archetype.BRUISER: [&"strength", &"break_tackle", &"hit_power", &"tackling"],
	PlayerData.Archetype.FIELD_GENERAL: [&"throw_power", &"throw_accuracy", &"awareness", &"blocking"],
	PlayerData.Archetype.SCRAMBLER: [&"agility", &"carrying", &"speed", &"style"],
	PlayerData.Archetype.BALLHAWK: [&"coverage", &"catching", &"jumping", &"wall_game"],
	PlayerData.Archetype.ENFORCER: [&"tackling", &"pass_rush", &"hit_power", &"strength"],
	PlayerData.Archetype.ANCHOR: [&"blocking", &"strength", &"pass_rush", &"awareness"],
	PlayerData.Archetype.HYBRID: [&"awareness", &"blocking", &"carrying", &"tackling"],
}


# One draft prospect. His true ratings and potential are always stored; what
# the player may see is narrowed by scouting (see ranges() and estimated_grade_range()).
class Prospect:
	extends RefCounted

	var id: int = 0
	var first_name: String = ""
	var last_name: String = ""
	var jersey: int = 0
	var age: int = 0
	## A PlayerData.Archetype value.
	var archetype: int = 0
	var height_in: int = 72
	var weight_lb: int = 200
	## A PlayerData.Hand value.
	var dominant_hand: int = 0
	var wears_helmet: bool = true
	var skin_tone: int = PlayerData.DEFAULT_SKIN_TONE
	var hair_style: int = PlayerData.HairStyle.BUZZ
	var hair_color: int = 0
	## PlayerData.Face and PlayerData.Headwear values (#892).
	var face: int = PlayerData.Face.BASE
	var headwear: int = PlayerData.Headwear.NONE
	## Rating name (String) -> int, one per PlayerData.RATING_NAMES.
	var ratings: Dictionary = {}
	## The hard cap for any rating once he is on a roster (hidden grade source).
	var potential: int = 0
	var retirement_age: int = 0
	## Scout points spent narrowing this prospect's ranges so far.
	var scouted_points: int = 0


	## The best of his true ratings (the floor for his potential).
	func _best_rating() -> int:
		var best := 0
		for r in ratings:
			best = maxi(best, int(ratings[r]))
		return best


	## Rounded average of the true ratings.
	func avg_rating() -> int:
		var total := 0
		for r in ratings:
			total += int(ratings[r])
		return int(round(float(total) / maxi(ratings.size(), 1)))


	## The AI draft board value (the AI sees true quality; the user sees ranges).
	func draft_score() -> int:
		return potential * 2 + avg_rating()


	## What the user currently sees: rating -> [low, high], always containing
	## the true rating, narrowing with scouted_points.
	func ranges(tuning: FranchiseTuning) -> Dictionary:
		var width := range_width(tuning)
		var out: Dictionary = {}
		for r in ratings:
			out[String(r)] = _window(int(ratings[r]), width, tuning)
		return out


	## The width of a rating window after the scout points spent so far.
	func range_width(tuning: FranchiseTuning) -> int:
		var width := tuning.scout_range_width_start \
			- tuning.scout_range_narrow_per_point * scouted_points
		return maxi(width, tuning.scout_range_width_min)


	## Only the letter band is shown. Its bounds tighten around the same
	## potential on every scout, independently of RNG and save/load.
	func estimated_grade_range(tuning: FranchiseTuning) -> String:
		if scouted_points < 1:
			return ""
		var width := _potential_window_width(tuning)
		var downside := floori((width - 1) * tuning.scout_potential_downside_share)
		var bounds := _window(potential, width, tuning, downside)
		var low := FranchiseProspects.grade(bounds[0], tuning)
		var high := FranchiseProspects.grade(bounds[1], tuning)
		return low if low == high else "%s-%s" % [low, high]


	func can_scout(tuning: FranchiseTuning) -> bool:
		return scouted_points < 1 or range_width(tuning) > tuning.scout_range_width_min \
				or _potential_window_width(tuning) > tuning.scout_potential_window_min


	func _potential_window_width(tuning: FranchiseTuning) -> int:
		var steps := maxi(scouted_points - 1, 0)
		return maxi(tuning.scout_potential_window_start - steps * tuning.scout_potential_narrow_per_step,
				tuning.scout_potential_window_min)


	func display_name() -> String:
		return "%s %s" % [first_name, last_name]


	func to_dict() -> Dictionary:
		return {
			"id": id,
			"first_name": first_name,
			"last_name": last_name,
			"jersey": jersey,
			"age": age,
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
			"ratings": ratings.duplicate(),
			"potential": potential,
			"retirement_age": retirement_age,
			"scouted_points": scouted_points,
		}


	static func from_dict(d: Dictionary) -> Prospect:
		var p := Prospect.new()
		p.id = int(d.get("id", 0))
		p.first_name = str(d.get("first_name", ""))
		p.last_name = str(d.get("last_name", ""))
		p.jersey = int(d.get("jersey", 0))
		p.age = int(d.get("age", 0))
		p.archetype = int(d.get("archetype", 0))
		p.height_in = int(d.get("height_in", 72))
		p.weight_lb = int(d.get("weight_lb", 200))
		p.dominant_hand = int(d.get("dominant_hand", 0))
		p.wears_helmet = bool(d.get("wears_helmet", true))
		p.skin_tone = clampi(int(d.get("skin_tone", PlayerData.DEFAULT_SKIN_TONE)), 0, PlayerData.SKIN_TONES.size() - 1)
		p.hair_style = clampi(int(d.get("hair_style", PlayerData.HairStyle.BUZZ)), 0, PlayerData.HairStyle.size() - 1)
		p.hair_color = clampi(int(d.get("hair_color", 0)), 0, PlayerData.HAIR_COLORS.size() - 1)
		p.face = clampi(int(d.get("face", PlayerData.Face.BASE)), 0, PlayerData.Face.size() - 1)
		p.headwear = clampi(int(d.get("headwear", PlayerData.Headwear.NONE)), 0, PlayerData.Headwear.size() - 1)
		var r: Dictionary = d.get("ratings", {})
		for key in r:
			p.ratings[str(key)] = int(r[key])
		p.potential = int(d.get("potential", 0))
		p.retirement_age = int(d.get("retirement_age", 0))
		p.scouted_points = int(d.get("scouted_points", 0))
		return p


	## An inclusive window of `width` ratings containing value, kept inside the
	## rating floor..cap by shifting when it would run past an end. Deterministic
	## (no rng), so the shown range only ever narrows around a fixed truth.
	static func _window(value: int, width: int, tuning: FranchiseTuning, downside := -1) -> Array:
		width = mini(width, tuning.rating_cap - tuning.rating_floor + 1)
		var below := width / 2 if downside < 0 else mini(downside, width - 1)
		var low: int = clampi(value - below, tuning.rating_floor,
			tuning.rating_cap - width + 1)
		return [low, low + width - 1]


## The hidden potential grade (GDD 09: A to D). Pure mapping, no reveal check.
static func grade(potential: int, tuning: FranchiseTuning) -> String:
	if potential >= tuning.grade_a_min:
		return "A"
	if potential >= tuning.grade_b_min:
		return "B"
	if potential >= tuning.grade_c_min:
		return "C"
	return "D"


## `count` low-tier free agents (issue #266), as roster-ready players: older and
## weaker than draft prospects, so there are always affordable depth players.
## ids start at first_id; seen_names (full names already in use) are avoided.
static func generate_free_agents(count: int, first_id: int, rng: RandomNumberGenerator,
		tuning: FranchiseTuning, seen_names: Dictionary = {}) -> Array[FranchisePlayer]:
	var out: Array[FranchisePlayer] = []
	for i in maxi(count, 0):
		var p := generate_one(first_id + i, rng, tuning, tuning.free_agent_age_min,
			tuning.free_agent_age_max, seen_names, tuning.free_agent_rating_min,
			tuning.free_agent_rating_max, tuning.free_agent_potential_min,
			tuning.free_agent_potential_max)
		seen_names[p.display_name()] = true
		out.append(FranchisePlayer.from_prospect(p))
	return out


## A pool of count prospects. The same seed always gives the same pool.
static func generate_pool(count: int, rng: RandomNumberGenerator,
		tuning: FranchiseTuning) -> Array[Prospect]:
	var pool: Array[Prospect] = []
	var seen_names: Dictionary = {}
	for i in maxi(count, 0):
		var p := generate_one(i, rng, tuning,
			tuning.prospect_age_min, tuning.prospect_age_max, seen_names)
		seen_names[p.display_name()] = true
		pool.append(p)
	return pool


## One prospect (also used for the recruit-after-win offer, with its own age
## range). seen_names avoids full-name repeats where the caller passes a set.
## The rating and potential ranges default (-1) to the draft prospects' ones;
## the Free Agents pool passes its own, lower, ranges (issue #266).
static func generate_one(id: int, rng: RandomNumberGenerator,
		tuning: FranchiseTuning, age_min: int, age_max: int,
		seen_names: Dictionary = {}, rating_min: int = -1, rating_max: int = -1,
		potential_min: int = -1, potential_max: int = -1) -> Prospect:
	if rating_min < 0:
		rating_min = tuning.prospect_rating_min
		rating_max = tuning.prospect_rating_max
	if potential_min < 0:
		potential_min = tuning.prospect_potential_min
		potential_max = tuning.prospect_potential_max
	var p := Prospect.new()
	p.id = id
	p.first_name = FIRST_NAMES[rng.randi_range(0, FIRST_NAMES.size() - 1)]
	p.last_name = LAST_NAMES[rng.randi_range(0, LAST_NAMES.size() - 1)]
	var attempts := 0
	while seen_names.has(p.display_name()) and attempts < 20:
		p.first_name = FIRST_NAMES[rng.randi_range(0, FIRST_NAMES.size() - 1)]
		p.last_name = LAST_NAMES[rng.randi_range(0, LAST_NAMES.size() - 1)]
		attempts += 1
	p.jersey = rng.randi_range(PlayerData.JERSEY_MIN, PlayerData.JERSEY_MAX)
	p.age = rng.randi_range(maxi(age_min, PlayerData.AGE_MIN), maxi(age_max, age_min))
	p.archetype = rng.randi_range(0, PlayerData.Archetype.size() - 1)
	p.height_in = rng.randi_range(PlayerData.HEIGHT_MIN_IN, PlayerData.HEIGHT_MAX_IN)
	p.weight_lb = rng.randi_range(PlayerData.WEIGHT_MIN_LB, PlayerData.WEIGHT_MAX_LB)
	# One 32-bit draw, as before, so a seed still generates the same other traits.
	var handedness_roll := float(rng.randi()) / 4294967296.0
	p.dominant_hand = PlayerData.Hand.RIGHT if handedness_roll < tuning.prospect_right_handed_chance \
			else PlayerData.Hand.LEFT
	p.wears_helmet = rng.randf() < tuning.prospect_helmet_chance
	for r in PlayerData.RATING_NAMES:
		p.ratings[String(r)] = rng.randi_range(rating_min, rating_max)
	for r in ARCHETYPE_RATINGS[p.archetype]:
		var rating_name := String(r)
		p.ratings[rating_name] = mini(int(p.ratings[rating_name]) + tuning.prospect_archetype_boost,
			tuning.rating_cap)
	# Potential is the growth cap: never below what he already has (and the cap
	# already clamps every rating roll, so this stays at rating_cap or under).
	p.potential = maxi(rng.randi_range(potential_min, potential_max),
		p._best_rating())
	p.retirement_age = FranchisePlayer.roll_retirement_age(rng, tuning)
	# Fork the prospect stream so the new look doesn't change later names, ratings or draft picks.
	var appearance := RandomNumberGenerator.new()
	appearance.seed = hash([rng.state, id, "appearance"])
	p.skin_tone = appearance.randi_range(0, PlayerData.SKIN_TONES.size() - 1)
	p.hair_style = appearance.randi_range(0, PlayerData.HairStyle.size() - 1)
	p.hair_color = appearance.randi_range(0, PlayerData.HAIR_COLORS.size() - 1)
	# Drawn after the older look fields, so those stay what they were for a given seed.
	p.face = appearance.randi_range(0, PlayerData.Face.size() - 1)
	if appearance.randf() < tuning.prospect_headwear_chance:
		p.headwear = appearance.randi_range(1, PlayerData.Headwear.size() - 1)
	return p
