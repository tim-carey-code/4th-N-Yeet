# Decides what happens when a pass arrives (issue #20): catch, incomplete or
# interception. Pure logic with an injected random number generator, so results
# are repeatable in tests and in the headless AI sims.
#
# Who can play the ball: any BallCatcher within tuning.catch_radius_m of where
# the ball arrives (measured flat) whose reach covers the ball's height. The
# nearest receiver and the nearest defender contest it:
# - both: the defender tries to intercept, then the receiver tries to catch
#   with the contested penalty; otherwise incomplete;
# - receiver only: catch or drop (incomplete);
# - defender only: interception with the uncontested bonus, or incomplete;
# - nobody: incomplete.
# Tipped balls and fumbles become loose balls in #31; here they are incomplete.
class_name CatchResolver
extends RefCounted

enum Result { CATCH, INCOMPLETE, INTERCEPTION }


## Returns {"result": Result, "catcher": BallCatcher or null}.
static func resolve(ball_pos: Vector3, throwing_team: int, catchers: Array,
		tuning: BallTuning, rng: RandomNumberGenerator) -> Dictionary:
	var receiver := nearest_eligible(ball_pos, catchers, tuning, throwing_team, true)
	var defender := nearest_eligible(ball_pos, catchers, tuning, throwing_team, false)
	var contested := receiver != null and defender != null
	if defender != null and rng.randf() < interception_chance(defender, contested, tuning):
		return {"result": Result.INTERCEPTION, "catcher": defender}
	if receiver != null and rng.randf() < catch_chance(receiver, contested, tuning):
		return {"result": Result.CATCH, "catcher": receiver}
	return {"result": Result.INCOMPLETE, "catcher": null}


static func catch_chance(c: BallCatcher, contested: bool, tuning: BallTuning) -> float:
	var chance := tuning.catch_base + tuning.catch_rating_weight * c.catching / 100.0
	if contested:
		chance -= tuning.contested_catch_penalty
	return clampf(chance, 0.0, 1.0)


static func interception_chance(c: BallCatcher, contested: bool, tuning: BallTuning) -> float:
	var chance := tuning.interception_base + tuning.interception_rating_weight * c.catching / 100.0
	if not contested:
		chance += tuning.uncontested_interception_bonus
	return clampf(chance, 0.0, 1.0)


## The nearest catcher who can play a ball at ball_pos: on the throwing team
## when same_team is true, else on any other team.
static func nearest_eligible(ball_pos: Vector3, catchers: Array, tuning: BallTuning,
		throwing_team: int, same_team: bool) -> BallCatcher:
	var best: BallCatcher = null
	var best_d := INF
	for node: Variant in catchers:
		if typeof(node) != TYPE_OBJECT or not is_instance_valid(node):
			continue
		var c := node as BallCatcher
		if c == null or not c.is_inside_tree() or (c.team == throwing_team) != same_team:
			continue
		var feet := c.global_position
		var d := Vector2(ball_pos.x - feet.x, ball_pos.z - feet.z).length()
		if d > tuning.catch_radius_m or ball_pos.y > feet.y + c.reach_m:
			continue
		if d < best_d:
			best = c
			best_d = d
	return best
