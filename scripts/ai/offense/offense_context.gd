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
## True on a run try: forward passes are off, so the QB never throws or throws away.
var passes_disabled: bool = false
## True when the current play is a run play (Play.Category.RUN).
var is_run_play: bool = false
## True when the ball carrier is actively style-running, taunting, or doing a style move (#481).
var carrier_is_styling: bool = false
## True on a try or the last down (#234): an incompletion fails the play, so the
## QB never throws the ball away.
var must_complete: bool = false

var ball_in_flight: bool = false
var ball_landing_yd: Vector2 = Vector2.ZERO
## Seconds until the pass in the air lands; 0 when unknown.
var ball_time_left_s: float = 0.0
var ball_target_role: StringName = &""
var ball_carrier_role: StringName = &""
var qb_position_yd: Vector2 = Vector2.ZERO
## The QB's role, or &"" when the play has none.
var qb_role: StringName = &""
## Negative uses the pass tuning's default rating.
var qb_throw_power := -1
## True while the QB has taken the ball and is scrambling out of the pocket (#474).
var qb_scrambling: bool = false

## Current field positions of offensive teammates, keyed by role.
var offense_positions: Dictionary[StringName, Vector2] = {}
## Current velocities (yards/sec) of offensive teammates, keyed by role.
var offense_velocities: Dictionary[StringName, Vector2] = {}
## Pass physics, so "can the ball get there" matches the real throw (PassSolver).
var pass_tuning: PassTuning = null
var ball_tuning: BallTuning = null
## Current field positions of all defenders.
var defender_positions: Array[Vector2] = []
## Defenders already claimed by a blocker this step, to spread blocks (#415).
var claimed_rushers: Array[Vector2] = []
## Shared seeded RNG for repeatable AI decisions.
var rng: RandomNumberGenerator = null


## True if the QB at qb_yd is behind (or on) the line of scrimmage.
func is_behind_line(qb_yd: Vector2) -> bool:
	return (qb_yd.y - los_yd) * attack_dir <= 0.0


## The throw the real ball would make from qb_yd to a receiver (PassSolver), in
## meters. Invalid when the pass physics can't reach them.
func solve_throw(qb_yd: Vector2, rec_role: StringName, is_lob: bool) -> PassSolution:
	if pass_tuning == null or ball_tuning == null or not offense_positions.has(rec_role):
		return PassSolution.new()
	var m := ArenaData.YARDS_TO_METERS
	var from := Vector3(qb_yd.x * m, ball_tuning.release_height_m, qb_yd.y * m)
	var rec := offense_positions[rec_role]
	var aim := Vector3(rec.x * m, ball_tuning.catch_height_m, rec.y * m)
	var vel: Vector2 = offense_velocities.get(rec_role, Vector2.ZERO) * m
	return PassSolver.throw_to(from, aim, Vector3(vel.x, 0.0, vel.y), pass_tuning, is_lob,
			pass_tuning.max_range_m(qb_throw_power))


## Nearest defender distance (yards) to point_yd, or INF if no defenders exist.
func nearest_defender_distance(point_yd: Vector2) -> float:
	var best := INF
	for d: Vector2 in defender_positions:
		best = minf(best, point_yd.distance_to(d))
	return best
