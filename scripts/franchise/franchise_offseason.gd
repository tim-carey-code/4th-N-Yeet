# The offseason for the user's roster (issue #181, docs/gdd/09): everyone ages a
# year, young players grow and 30+ players decline a little, and players who
# reach their hidden retirement age retire. The "final season" tag is set a year
# ahead, so a retirement never comes as a surprise. Node-free and seeded.
class_name FranchiseOffseason
extends RefCounted


## Runs the offseason on roster (changed in place). Returns the players who
## retired (already removed from roster).
static func run(roster: Array[FranchisePlayer], rng: RandomNumberGenerator,
		tuning: FranchiseTuning) -> Array[FranchisePlayer]:
	var retired: Array[FranchisePlayer] = []
	for p in roster.duplicate():
		p.age += 1
		if p.age >= p.retirement_age:
			retired.append(p)
			roster.erase(p)
			continue
		if p.age <= tuning.young_age_max:
			_change(p, tuning.young_growth_ratings, tuning.young_growth_amount, rng, tuning)
		elif p.age >= tuning.decline_age_min:
			_change(p, tuning.decline_ratings, -tuning.decline_amount, rng, tuning)
		p.update_final_season()
	return retired


## Moves count different random ratings by amount, kept between the rating
## floor and the player's ceiling.
static func _change(p: FranchisePlayer, count: int, amount: int, rng: RandomNumberGenerator,
		tuning: FranchiseTuning) -> void:
	var names: Array = PlayerData.RATING_NAMES.duplicate()
	FranchiseSchedule.shuffle(names, rng)
	var ceiling := FranchiseProgression.rating_ceiling(p, tuning)
	for i in mini(count, names.size()):
		var r: StringName = names[i]
		var current := p.get_rating(r)
		var target := clampi(current + amount, tuning.rating_floor, maxi(ceiling, current))
		p.set_rating(r, target)
