# Wall run, wall jump, wall catch and chain-link fence bounce (issues #29,
# #32), with no scene
# nodes, so the controller, AI and tests share the same math. The controller
# finds the wall (physics queries) and hands this class the wall's normal and
# surface; this class decides whether a move starts and returns velocities.
# Values come from a WallMoveTuning resource (docs/gdd/04, 05).
#
# Velocities here are full 3D (y up). The wall normal points out of the wall,
# toward the player, and is flat (y = 0).
#
# Wall catch (#32, #687, docs/gdd/05): a receiver at a wall with a pass coming
# climbs the wall (the wall run, from any speed, even a standstill), then springs
# off slightly toward the pass and catches it, reaching wall_catch_reach_bonus_m
# higher than standing. It is always the climb, the spring and the catch. The
# extra reach itself lives on the BallCatcher (begin_leap), and the ball checks
# for leaping catchers in flight. CPU receivers start the run early enough to
# finish it (PlayerController).
#
# Out of scope: wall throw (#172: it lives on the Ball and PlayerController)
# and wall tackle (#21 has the pin).
class_name WallMoves
extends RefCounted

enum State {
	## On the turf or falling: ordinary movement.
	NONE,
	## Running along a wall.
	WALL_RUN,
	## In the air after a wall jump or after a wall run lost its wall.
	AIRBORNE,
	## Leaping off a wall plant for a wall catch.
	WALL_CATCH,
}

## Why check_wall_run() said no (or OK).
enum Check {
	OK,
	## Already wall running or in the air.
	BUSY,
	NOT_ON_GROUND,
	NOT_A_WALL,
	## Chain-link fence: no wall moves, the player bounces instead.
	CHAINLINK,
	## Within the no-wall-moves zone near a corner.
	CORNER,
	## Not sprinting.
	TOO_SLOW,
	## Running too straight into the wall (at or over the max approach angle).
	TOO_STEEP,
	## Heading away from the wall.
	MOVING_AWAY,
}

## Time step for sampling the ball's path in wall_catch_intercept_time(). Accuracy
## setting, not tuning.
const DECISION_STEP_S := 1.0 / 60.0

var tuning: WallMoveTuning
## Downward acceleration in m/s^2, shared with ordinary movement.
var gravity_mps2: float
var state := State.NONE
## Normal of the wall being run on (valid in WALL_RUN).
var wall_normal := Vector3.ZERO

var _run_velocity := Vector3.ZERO
var _run_time := 0.0
## How long the current wall run lasts: wall_run_duration_s, or longer for a
## wall catch run that waits for the pass.
var _run_duration_s := 0.0


func _init(p_tuning: WallMoveTuning = null, p_gravity_mps2: float = 9.8) -> void:
	tuning = p_tuning
	gravity_mps2 = p_gravity_mps2


## Angle in degrees between a run and a wall's face: 0 runs alongside it, 90
## runs straight into it, negative heads away from it. 0 when not moving.
static func approach_angle_deg(velocity: Vector3, normal: Vector3) -> float:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length_squared() < 0.000001:
		return 0.0
	return rad_to_deg(asin(clampf(-flat.normalized().dot(normal), -1.0, 1.0)))


## Can a wall run start? surface is an ArenaData.WallSurface or
## Field.NOT_A_WALL; moves_allowed is false in a corner zone;
## top_speed_mps is the player's top speed without turbo.
func check_wall_run(velocity: Vector3, normal: Vector3, surface: int, moves_allowed: bool,
		on_ground: bool, top_speed_mps: float, assisted: bool = false) -> Check:
	if state != State.NONE:
		return Check.BUSY
	if not on_ground:
		return Check.NOT_ON_GROUND
	if surface == Field.NOT_A_WALL:
		return Check.NOT_A_WALL
	if surface == ArenaData.WallSurface.CHAINLINK:
		return Check.CHAINLINK
	if not moves_allowed:
		return Check.CORNER
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < top_speed_mps * tuning.min_speed_share or flat.length_squared() < 0.000001:
		return Check.TOO_SLOW
	var angle := approach_angle_deg(flat, normal)
	# Turbo + Jump (#259) takes any angle toward the wall, even head-on.
	if angle >= tuning.max_approach_angle_deg and not assisted:
		return Check.TOO_STEEP
	if angle < -tuning.max_departure_angle_deg:
		return Check.MOVING_AWAY
	return Check.OK


## Starts a wall run: the run speed turns to point along the wall. Call only
## after check_wall_run() says OK.
func start_wall_run(velocity: Vector3, normal: Vector3, duration_s := -1.0) -> void:
	_run_duration_s = duration_s if duration_s > 0.0 else tuning.wall_run_duration_s
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var along := flat - normal * flat.dot(normal)
	if along.length_squared() < 0.000001:
		along = normal.cross(Vector3.UP)
	_run_velocity = along.normalized() * flat.length()
	wall_normal = normal
	_run_time = 0.0
	state = State.WALL_RUN


## Velocity for this step of a wall run: along the wall, on an arc that peaks
## at wall_run_peak_height_m halfway and comes back to the turf at the end.
## When the run's time is up the state goes back to NONE.
func wall_run_step(delta: float) -> Vector3:
	var t := _run_duration_s if _run_duration_s > 0.0 else tuning.wall_run_duration_s
	var h := tuning.wall_run_peak_height_m
	# y(s) = 4h s (t - s) / t^2; use the mid-step slope so whole steps add up.
	var mid := minf(_run_time + delta / 2.0, t)
	var up := 4.0 * h * (t - 2.0 * mid) / (t * t)
	_run_time += delta
	if _run_time >= t:
		state = State.NONE
	return _run_velocity + Vector3.UP * up


## Seconds into the current wall run.
func wall_run_time() -> float:
	return _run_time


## The wall run lost its wall (ran into a corner zone, off the end or away from
## it): carry on through the air with the run's speed.
func lose_wall(current: Vector3) -> Vector3:
	state = State.AIRBORNE
	return current


## Kicks off the wall during a wall run: away from the wall at
## wall_jump_angle_deg, at the run's speed, with an upward speed that lifts the
## feet standing_jump_height_m + wall_jump_extra_height_m above the kick-off.
func wall_jump() -> Vector3:
	var speed := _run_velocity.length()
	var along := _run_velocity.normalized() if speed > 0.0 else Vector3.ZERO
	var a := deg_to_rad(tuning.wall_jump_angle_deg)
	var flat_speed := speed * tuning.wall_jump_speed_scale
	if tuning.wall_jump_max_flat_mps > 0.0:
		flat_speed = minf(flat_speed, tuning.wall_jump_max_flat_mps)
	var flat := (along * cos(a) + wall_normal * sin(a)) * flat_speed
	state = State.AIRBORNE
	return flat + Vector3.UP * jump_up_speed(tuning.wall_jump_extra_height_m)


## A standing jump off the turf (issue #119): keeps the run's flat speed and
## rises standing_jump_height_m (plus hurdle_extra_height_m for a carrier's hurdle).
## Call on the turf with no wall move going.
func start_jump(run_velocity: Vector3, hurdle := false) -> Vector3:
	state = State.AIRBORNE
	var extra := tuning.hurdle_extra_height_m if hurdle else 0.0
	return Vector3(run_velocity.x, 0.0, run_velocity.z) + Vector3.UP * jump_up_speed(extra)


## Seconds from take-off to landing for a carrier's hurdle (#517).
func hurdle_airtime() -> float:
	if gravity_mps2 <= 0.0:
		return 0.0
	return 2.0 * jump_up_speed(tuning.hurdle_extra_height_m) / gravity_mps2


## Can a mid-air Jump kick off this wall (#259)? Needs the air (a standing jump
## or a lost wall run), a runnable wall and the same surface and corner rules as
## a wall run. No speed or angle limit: the player is already in the air.
func check_air_wall_jump(surface: int, moves_allowed: bool) -> Check:
	if state != State.AIRBORNE:
		return Check.BUSY
	if surface == Field.NOT_A_WALL:
		return Check.NOT_A_WALL
	if surface == ArenaData.WallSurface.CHAINLINK:
		return Check.CHAINLINK
	if not moves_allowed:
		return Check.CORNER
	return Check.OK


## Kicks off a wall from the air (#259): the same kick and height as a wall jump
## off a wall run, from the air velocity. Call only after check_air_wall_jump()
## says OK.
func air_wall_jump(velocity: Vector3, normal: Vector3) -> Vector3:
	start_wall_run(velocity, normal)
	return wall_jump()


## Upward launch speed for a jump that rises standing_jump_height_m + extra_m.
func jump_up_speed(extra_m: float) -> float:
	return sqrt(2.0 * gravity_mps2 * (tuning.standing_jump_height_m + extra_m))


## Airborne step: gravity only, no steering.
func air_step(current: Vector3, delta: float) -> Vector3:
	return current + Vector3.DOWN * gravity_mps2 * delta


## Back on the turf after a jump or a lost wall.
func land() -> void:
	state = State.NONE


## Can a wall catch start against this wall? Same surface and corner rules as
## a wall run (no chain-link, no corner zone), on the turf, and not heading
## away from the wall. Any speed: the receiver plants. Whether the wall is
## close enough (wall_catch_range_m) is the caller's ray length.
func check_wall_catch(velocity: Vector3, normal: Vector3, surface: int, moves_allowed: bool,
		on_ground: bool) -> Check:
	if state != State.NONE:
		return Check.BUSY
	if not on_ground:
		return Check.NOT_ON_GROUND
	if surface == Field.NOT_A_WALL:
		return Check.NOT_A_WALL
	if surface == ArenaData.WallSurface.CHAINLINK:
		return Check.CHAINLINK
	if not moves_allowed:
		return Check.CORNER
	if approach_angle_deg(velocity, normal) < -tuning.max_departure_angle_deg:
		return Check.MOVING_AWAY
	return Check.OK


## Seconds from spring to landing for a wall catch leap.
func wall_catch_airtime() -> float:
	if gravity_mps2 <= 0.0:
		return 0.0
	return 2.0 * jump_up_speed(0.0) / gravity_mps2


## How long a wall catch run should last for a pass this far from arriving: long
## enough to spring as the pass is airtime/2 away, at least the shortest run and
## at most wall_catch_run_max_s.
func wall_catch_run_duration(time_left_s: float) -> float:
	return clampf(time_left_s - wall_catch_airtime() * 0.5, tuning.wall_catch_run_min_s,
			tuning.wall_catch_run_max_s)


## Longest pass lead (seconds to arrival) a wall catch run can wait for.
func wall_catch_max_lead() -> float:
	return tuning.wall_catch_run_max_s + wall_catch_airtime() * 0.5


## Wall catch on the run: should the receiver spring off the wall run now? Not
## before wall_catch_run_min_s of running, unless the run is about to end (a pass
## just inside the minimum lead gives a run no longer than the minimum, and it
## must still spring before the run runs out). After that, when the pass is as
## far from arriving as the leap's top is from the springboard (so the catch comes
## at the top of the leap), or when the wall run is about to end.
func should_spring_for_catch(time_left_s: float) -> bool:
	if state != State.WALL_RUN:
		return false
	var about_to_end := _run_time >= _run_duration_s - DECISION_STEP_S * 2.5
	if _run_time < tuning.wall_catch_run_min_s and not about_to_end:
		return false
	return time_left_s <= wall_catch_airtime() * 0.5 or about_to_end


## Where along a pass's flight a wall catch leap can meet it: the time (seconds
## from now) of the ball point the leap can reach whose height is inside the
## leap's reach, nearest the top of the leap. Samples the flight from
## ball_at(t); reach_m is the standing reach of the hands from the feet and
## radius_m how far off the ball can be and still be played. -1 when no point
## of the flight can be met.
func wall_catch_intercept_time(feet: Vector3, reach_m: float, radius_m: float,
		ball_at: Callable, time_left_s: float) -> float:
	var top := feet.y + reach_m + tuning.wall_catch_reach_bonus_m
	var apex := wall_catch_airtime() * 0.5
	var window := minf(time_left_s, wall_catch_airtime())
	var best := -1.0
	var t := 0.1
	while t <= window + 0.0001:
		var b: Vector3 = ball_at.call(t)
		var gap := Vector2(b.x - feet.x, b.z - feet.z).length()
		if b.y <= top and gap <= tuning.wall_catch_snap_speed_mps * t + radius_m \
				and (best < 0.0 or absf(t - apex) < absf(best - apex)):
			best = t
		t += DECISION_STEP_S * 2.0
	return best


## Springs off the wall run toward a pass (wall catch on the run): flat velocity
## covers to_ball_flat in time_s, no faster than wall_catch_snap_speed_mps and
## never into the wall, with the wall catch leap's upward speed. Call during a
## wall run.
func wall_catch_spring(to_ball_flat: Vector3, time_s: float) -> Vector3:
	var flat := Vector3(to_ball_flat.x, 0.0, to_ball_flat.z) / maxf(time_s, 0.05)
	flat = flat.limit_length(tuning.wall_catch_snap_speed_mps)
	var into_wall := flat.dot(wall_normal)
	if into_wall < 0.0:
		flat -= wall_normal * into_wall
	state = State.WALL_CATCH
	return flat + Vector3.UP * jump_up_speed(0.0)


## Velocity after running into a chain-link fence with this velocity: the
## into-the-fence part comes back at fence_bounce, the rest is kept. Slower
## than fence_min_bounce_speed_mps into it, the player just stops against it
## (returns the velocity with the into-the-fence part removed).
func fence_bounce(velocity: Vector3, normal: Vector3) -> Vector3:
	var into := -velocity.dot(normal)
	if into <= 0.0:
		return velocity
	if into < tuning.fence_min_bounce_speed_mps:
		return velocity + normal * into
	return velocity + normal * into * (1.0 + tuning.fence_bounce)


## True if hitting a fence at this velocity bounces (and rattles).
func bounces_off_fence(velocity: Vector3, normal: Vector3) -> bool:
	return -velocity.dot(normal) >= tuning.fence_min_bounce_speed_mps
