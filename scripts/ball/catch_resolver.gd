# Decides what happens when a pass arrives (issue #20): catch, incomplete or
# interception. Pure logic with an injected random number generator, so results
# are repeatable in tests and in the headless AI sims.
#
# Who can play the ball: any BallCatcher within tuning.catch_radius_m of where
# the ball arrives (measured flat) whose reach covers the ball's height. The
# nearest receiver and the nearest defender contest it:
# - both: the defender tries to intercept, then the receiver tries to catch
#   with the contested penalty; otherwise incomplete;
# - receiver only: catch or drop (incomplete); an on-target ball to an open
#   receiver (BallTuning.clean_catch_radius_m) is a near-sure catch;
# - defender only: interception with the uncontested bonus, or incomplete;
# - nobody: incomplete.
# Tipped balls and fumbles become loose balls in #31; here they are incomplete.
#
# Wall catches (#32): a leaping receiver's reach includes the wall catch bonus
# (BallCatcher.hands_top_y). wall_catcher() tells the ball, while it flies,
# that a leaping receiver can play it early, over their head.
class_name CatchResolver
extends RefCounted

enum Result { CATCH, INCOMPLETE, INTERCEPTION }


## Returns {"result": Result, "catcher": BallCatcher or null}.
static func resolve(ball_pos: Vector3, throwing_team: int, catchers: Array,
		tuning: BallTuning, rng: RandomNumberGenerator, catch_scale := 1.0) -> Dictionary:
	var receiver := nearest_eligible(ball_pos, catchers, tuning, throwing_team, true)
	var defender := nearest_eligible(ball_pos, catchers, tuning, throwing_team, false)
	var def_count := eligible_count(ball_pos, catchers, tuning, throwing_team, false)
	var extra_defenders := maxi(def_count - 1, 0)
	var result := roll(receiver.effective_catching() if receiver != null else -1.0,
		defender.effective_catching() if defender != null else -1.0, tuning, rng,
		_dist_frac(ball_pos, receiver, tuning), _dist_frac(ball_pos, defender, tuning),
		catch_scale, extra_defenders)
	match result:
		Result.INTERCEPTION:
			return {"result": result, "catcher": defender}
		Result.CATCH:
			return {"result": result, "catcher": receiver}
	return {"result": Result.INCOMPLETE, "catcher": null}


## The contest itself, from Catching ratings (0 to 100): -1 means nobody from
## that side can reach the ball. Ball and the headless AI harness (#24) both use
## it, so a sim's completion rate matches the live game's.
## receiver_dist_frac and defender_dist_frac (#264) are each player's distance
## from where the ball arrives as a share of catch_radius_m, 0 (on it) to 1
## (at the edge). In a contested ball the closer one gets an edge.
## catch_scale (#378, weather) multiplies the receiver's catch chance; 1 changes nothing.
## extra_defenders (#417) adds multi-coverage penalties/bonuses beyond 1-on-1.
static func roll(receiver_catching: float, defender_catching: float, tuning: BallTuning,
		rng: RandomNumberGenerator, receiver_dist_frac := 0.0, defender_dist_frac := 0.0,
		catch_scale := 1.0, extra_defenders := 0) -> Result:
	var has_receiver := receiver_catching >= 0.0
	var has_defender := defender_catching >= 0.0
	var contested := has_receiver and has_defender
	var edge := proximity_edge(receiver_dist_frac, defender_dist_frac) if contested else 0.0
	if has_defender and rng.randf() < interception_chance_for(
			defender_catching, contested, tuning, edge, extra_defenders):
		return Result.INTERCEPTION
	if has_receiver:
		var chance := catch_chance_for(receiver_catching, contested, tuning, edge, extra_defenders)
		if not contested and is_clean(receiver_dist_frac, tuning):
			chance = maxf(chance, tuning.clean_catch_chance)
		if rng.randf() < minf(chance * catch_scale, 1.0):
			return Result.CATCH
	return Result.INCOMPLETE


## Sure hands: true when the ball arrives within clean_catch_radius_m of the
## receiver (dist_frac is his distance as a share of catch_radius_m). An open
## receiver with an on-target ball then catches it at least clean_catch_chance
## of the time, before weather or a tip scale it.
static func is_clean(receiver_dist_frac: float, tuning: BallTuning) -> bool:
	return tuning.clean_catch_radius_m > 0.0 \
			and receiver_dist_frac * tuning.catch_radius_m <= tuning.clean_catch_radius_m


static func catch_chance(c: BallCatcher, contested: bool, tuning: BallTuning) -> float:
	return catch_chance_for(c.effective_catching(), contested, tuning)


static func interception_chance(c: BallCatcher, contested: bool, tuning: BallTuning) -> float:
	return interception_chance_for(c.effective_catching(), contested, tuning)


## Catch chance for a receiver with this Catching rating (0 to 100).
## edge (-1 to 1, see proximity_edge) is positive when the defender is closer.
static func catch_chance_for(catching: float, contested: bool, tuning: BallTuning,
		edge := 0.0, extra_defenders := 0) -> float:
	var chance := tuning.catch_base + tuning.catch_rating_weight * catching / 100.0
	var extra := maxi(extra_defenders, 0)
	if contested:
		chance -= maxf(0.0, tuning.contested_catch_penalty + tuning.contested_proximity_weight * edge)
		if extra > 0:
			var floor_c := minf(chance, tuning.min_contested_catch_chance)
			chance = maxf(chance - float(extra) * tuning.extra_defender_catch_penalty, floor_c)
	return clampf(chance, 0.0, 1.0)


## Interception chance for a defender with this Catching rating (0 to 100).
static func interception_chance_for(catching: float, contested: bool, tuning: BallTuning,
		edge := 0.0, extra_defenders := 0) -> float:
	var chance := tuning.interception_base + tuning.interception_rating_weight * catching / 100.0
	if contested:
		chance += tuning.contested_proximity_weight * edge
	else:
		chance += tuning.uncontested_interception_bonus
	chance += tuning.extra_defender_int_bonus * maxi(extra_defenders, 0)
	return clampf(chance, 0.0, 1.0)


## How much closer the defender is to the arrival spot than the receiver, from
## -1 (receiver on the ball, defender at the edge) to 1 (the reverse).
static func proximity_edge(receiver_dist_frac: float, defender_dist_frac: float) -> float:
	return clampf(receiver_dist_frac - defender_dist_frac, -1.0, 1.0)


## Flat distance from the ball's arrival spot as a share of catch_radius_m (0 if no catcher).
static func _dist_frac(ball_pos: Vector3, c: BallCatcher, tuning: BallTuning) -> float:
	if c == null:
		return 0.0
	var feet := c.global_position
	return clampf(Vector2(ball_pos.x - feet.x, ball_pos.z - feet.z).length() / tuning.catch_radius_m, 0.0, 1.0)


static func _eligible_distance(node: Variant, ball_pos: Vector3, tuning: BallTuning,
		throwing_team: int, same_team: bool, overhead_only: bool) -> float:
	if typeof(node) != TYPE_OBJECT or not is_instance_valid(node):
		return -1.0
	var c := node as BallCatcher
	if c == null or not c.is_inside_tree() or (c.team == throwing_team) != same_team:
		return -1.0
	if overhead_only and (not c.is_leaping() or ball_pos.y <= c.standing_top_y()):
		return -1.0
	var feet := c.global_position
	var d := Vector2(ball_pos.x - feet.x, ball_pos.z - feet.z).length()
	if d > tuning.catch_radius_m or ball_pos.y > c.hands_top_y():
		return -1.0
	return d


## The nearest catcher who can play a ball at ball_pos: on the throwing team
## when same_team is true, else on any other team.
static func nearest_eligible(ball_pos: Vector3, catchers: Array, tuning: BallTuning,
		throwing_team: int, same_team: bool, overhead_only := false) -> BallCatcher:
	var best: BallCatcher = null
	var best_d := INF
	for node: Variant in catchers:
		var d := _eligible_distance(node, ball_pos, tuning, throwing_team, same_team, overhead_only)
		if d >= 0.0 and d < best_d:
			best = node as BallCatcher
			best_d = d
	return best


## Number of eligible catchers who can play a ball at ball_pos (#417).
static func eligible_count(ball_pos: Vector3, catchers: Array, tuning: BallTuning,
		throwing_team: int, same_team: bool, overhead_only := false) -> int:
	var count := 0
	for node: Variant in catchers:
		if _eligible_distance(node, ball_pos, tuning, throwing_team, same_team, overhead_only) >= 0.0:
			count += 1
	return count


## The nearest leaping catcher on the throwing team who can play the ball at
## ball_pos only thanks to the wall catch leap: within catch_radius_m, above
## standing reach and inside the leap's reach. Null if none.
static func wall_catcher(ball_pos: Vector3, throwing_team: int, catchers: Array,
		tuning: BallTuning) -> BallCatcher:
	return nearest_eligible(ball_pos, catchers, tuning, throwing_team, true, true)
