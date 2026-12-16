# What the defense sees each step (issue #25): the offense's players, the ball,
# and the field. DefenseCoordinator fills it; tests can fill it by hand. Pure
# data so brains run the same in live play and in headless sims (#26).
class_name DefenseContext
extends RefCounted

var los_yd: float = 0.0
## The way the offense attacks (+1 toward +y). The defense defends that goal.
var offense_attack_dir: int = 1
var ball_x_yd: float = 0.0
var field_length_yd: float = 80.0
var end_zone_depth_yd: float = 10.0
var half_width_yd: float = 20.0
## Seconds since the snap.
var time_s: float = 0.0
var step_s: float = 1.0 / 30.0

## Offense positions and velocities (yards, yards/sec) by role.
var offense_positions: Dictionary[StringName, Vector2] = {}
var offense_velocities: Dictionary[StringName, Vector2] = {}
## Offensive roles that can catch or carry (routes and carries).
var eligible_roles: Array[StringName] = []
var qb_role: StringName = &""
## Who has the ball (empty while it's in the air or dead).
var carrier_role: StringName = &""
## True once the play is a run: a handoff, a catch, or a QB scramble.
var is_run: bool = false
## Seconds since the run started (for the reaction delay).
var run_started_s: float = 0.0
var ball_in_flight: bool = false
var ball_landing_yd: Vector2 = Vector2.ZERO
var ball_target_role: StringName = &""
## The carrier's state (#464), copied from the OffenseView.
var carrier_turbo: float = 1.0
var carrier_taunting: bool = false
var carrier_styling: bool = false
## The carrier is mid juke or spin (OffenseView.carrier_shaking).
var carrier_shaking: bool = false
## True when the QB has left the pocket with the ball (#464).
var qb_scrambling: bool = false
## Which sidelines allow wall moves, as the sign of x in field yards (#464):
## +1 for the right sideline, -1 for the left. Empty means none do.
var wall_run_sides: Array[int] = []
## When the pass in the air was thrown, in the same seconds as time_s (#264).
var ball_thrown_s: float = 0.0
var rng: RandomNumberGenerator = null

## Where each offensive player was, for reaction delays.
var tracks: Dictionary[StringName, DelayedTrack] = {}


## Where an offensive player was delay_s ago, and how fast he was moving then.
func delayed(role: StringName, delay_s: float) -> Array:
	var track: DelayedTrack = tracks.get(role)
	if track == null or track.is_empty():
		var p: Vector2 = offense_positions.get(role, Vector2.ZERO)
		return [p, offense_velocities.get(role, Vector2.ZERO)]
	var t := time_s - delay_s
	return [track.at(t), track.velocity_at(t, step_s)]


## True if the run started at least delay_s ago.
func run_known(delay_s: float) -> bool:
	return is_run and carrier_role != &"" and time_s - run_started_s >= delay_s - 1e-6


## True if a pass is in the air and was thrown at least delay_s ago (#264): the
## defense has read it by now.
func ball_read(delay_s: float) -> bool:
	return ball_in_flight and time_s - ball_thrown_s >= delay_s - 1e-6


## How deep a point is past the line of scrimmage, toward the defense's goal.
func depth_past_los(point_yd: Vector2) -> float:
	return (point_yd.y - los_yd) * offense_attack_dir


## Keeps a point inside the walls.
func clamp_to_field(point_yd: Vector2) -> Vector2:
	return Vector2(clampf(point_yd.x, -half_width_yd, half_width_yd),
		clampf(point_yd.y, -end_zone_depth_yd, field_length_yd + end_zone_depth_yd))
