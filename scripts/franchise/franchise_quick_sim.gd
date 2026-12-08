# Quick results for Franchise games nobody plays (issue #195, docs/gdd/09):
# the CPU-vs-CPU games of each week and a user game the player chooses to sim.
# Node-free and seeded. Data file: data/franchise/quick_sim_tuning.tres.
#
# Each team gets `drives` chances; a drive scores points_per_score with a
# chance that starts at score_chance_base and moves by chance_per_rating for
# every rating point the team is stronger than the other (clamped). A playoff
# game can't end tied: the stronger team (a coin flip when even) adds one more
# score. All numbers are guesses for the game designer.
class_name FranchiseQuickSim
extends Resource

@export_group("Quick sim (guesses, GDD silent)")
@export var drives: int = 0
@export var points_per_score: int = 0
@export_range(0.0, 1.0) var score_chance_base: float = 0.0
@export var chance_per_rating: float = 0.0
@export_range(0.0, 1.0) var score_chance_min: float = 0.0
@export_range(0.0, 1.0) var score_chance_max: float = 1.0


## [home_pts, away_pts] for two team strengths (FranchiseLeague.strength).
func result(home_strength: float, away_strength: float, rng: RandomNumberGenerator,
		allow_tie: bool) -> Array[int]:
	var diff := home_strength - away_strength
	var home := _points(score_chance_base + diff * chance_per_rating, rng)
	var away := _points(score_chance_base - diff * chance_per_rating, rng)
	if home == away and not allow_tie:
		var home_wins := diff > 0.0 or (is_zero_approx(diff) and rng.randf() < 0.5)
		if home_wins:
			home += points_per_score
		else:
			away += points_per_score
	return [home, away]


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if drives <= 0 or points_per_score <= 0:
		errors.append("drives and points_per_score must be positive")
	if score_chance_min > score_chance_max:
		errors.append("score chance min is above max")
	return errors


func _points(chance: float, rng: RandomNumberGenerator) -> int:
	var c := clampf(chance, score_chance_min, score_chance_max)
	var pts := 0
	for i in drives:
		if rng.randf() < c:
			pts += points_per_score
	return pts
