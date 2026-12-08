# Field snapshot passed into offensive player brains each tick (issue #24).
# Pure data so brains run cleanly in both live scenes and headless AI sims (#26).
class_name OffenseContext
extends RefCounted

var los_yd: float = 0.0
var attack_dir: int = 1
var ball_x_yd: float = 0.0
var field_length_yd: float = 80.0
var end_zone_depth_yd: float = 10.0
var half_width_yd: float = 20.0
var elapsed_s: float = 0.0

var ball_in_flight: bool = false
var ball_landing_yd: Vector2 = Vector2.ZERO
var ball_target_role: StringName = &""
var ball_carrier_role: StringName = &""
var qb_position_yd: Vector2 = Vector2.ZERO

## Current field positions of offensive teammates, keyed by role.
var offense_positions: Dictionary[StringName, Vector2] = {}
## Current field positions of all defenders.
var defender_positions: Array[Vector2] = []
## Shared seeded RNG for repeatable AI decisions.
var rng: RandomNumberGenerator = null


## Nearest defender distance (yards) to point_yd, or INF if no defenders exist.
func nearest_defender_distance(point_yd: Vector2) -> float:
	var best := INF
	for d: Vector2 in defender_positions:
		best = minf(best, point_yd.distance_to(d))
	return best
