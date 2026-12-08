# Ball carrier moves: juke, spin and dive (issue #118, docs/gdd/05), with no
# scene nodes, so the controller, AI and tests share the same math. The
# controller decides when a move may start (human has the ball, input pressed)
# and asks this class whether the move is allowed, what velocity it gives and
# how it changes a tackle attempt. Values come from a CarrierMoveTuning
# resource (data/players/carrier_move_tuning.tres). Ratings are hooks only.
#
# - Juke: a short side-step with a speed cost and a cooldown. For a short
#   window after it starts, a defender within range loses a tackle attempt with
#   a data-driven chance (evades()).
# - Spin: a 360 that costs speed and beats arm tackles (wraps) most of the
#   time, big hits and dive tackles less often. It frees a carrier from a wall
#   pin: Tackle.step_wall_pin() asks frees_from_pin().
# - Dive: extra forward reach for yards or the goal line. The carrier cannot
#   steer, and the play ends when the carrier lands (the controller asks for
#   the whistle).
class_name CarrierMoves
extends RefCounted

enum State { NONE, JUKE, SPIN, DIVE }

## Why a move did not start.
enum Check { OK, BUSY, COOLDOWN, TOO_SLOW }

var tuning: CarrierMoveTuning
var state := State.NONE
## Velocity added to (or, in a dive, replacing) the run velocity by the last
## step(), so the controller can hand the plain run speed back to
## PlayerMovement.
var last_extra := Vector3.ZERO

var _move_time := 0.0
var _juke_cooldown := 0.0
var _spin_cooldown := 0.0
var _freeze_left := 0.0
var _side := Vector3.ZERO
var _dive_velocity := Vector3.ZERO
var _dive_landed := false


func _init(p_tuning: CarrierMoveTuning = null) -> void:
	tuning = p_tuning


## "Right" for a run in this direction on the field plane (the way the
## controller maps the stick: running +Z, right is -X).
static func right_of(run_direction: Vector3) -> Vector3:
	var flat := Vector3(run_direction.x, 0.0, run_direction.z)
	if flat.length_squared() < 0.000001:
		return Vector3.ZERO
	return flat.normalized().cross(Vector3.UP)


func check_juke(speed_mps: float) -> Check:
	if state != State.NONE:
		return Check.BUSY
	if _juke_cooldown > 0.0:
		return Check.COOLDOWN
	if speed_mps < tuning.min_speed_mps:
		return Check.TOO_SLOW
	return Check.OK


func check_spin(speed_mps: float) -> Check:
	if state != State.NONE:
		return Check.BUSY
	if _spin_cooldown > 0.0:
		return Check.COOLDOWN
	if speed_mps < tuning.min_speed_mps:
		return Check.TOO_SLOW
	return Check.OK


func check_dive(speed_mps: float) -> Check:
	if state != State.NONE:
		return Check.BUSY
	if speed_mps < tuning.dive_min_speed_mps:
		return Check.TOO_SLOW
	return Check.OK


## Starts a juke to the side (-1 left, +1 right, as the carrier sees it).
## Returns the run velocity after the speed cost. Call after check_juke() is OK.
func start_juke(side: int, run_velocity: Vector3) -> Vector3:
	_side = right_of(run_velocity) * float(signi(side))
	state = State.JUKE
	_move_time = 0.0
	_juke_cooldown = tuning.juke_cooldown_s
	_freeze_left = tuning.juke_freeze_window_s
	return run_velocity * (1.0 - tuning.juke_speed_cost)


## Starts a spin. Returns the run velocity after the speed cost. Call after
## check_spin() is OK.
func start_spin(run_velocity: Vector3) -> Vector3:
	state = State.SPIN
	_move_time = 0.0
	_spin_cooldown = tuning.spin_cooldown_s
	return run_velocity * (1.0 - tuning.spin_speed_cost)


## Starts a dive along the current run. Call after check_dive() is OK.
func start_dive(run_velocity: Vector3) -> void:
	var flat := Vector3(run_velocity.x, 0.0, run_velocity.z)
	var dir := flat.normalized() if flat.length_squared() > 0.000001 else Vector3.ZERO
	_dive_velocity = flat + dir * tuning.dive_extra_reach_m / tuning.dive_duration_s
	state = State.DIVE
	_move_time = 0.0


## Advances timers by delta and returns the velocity for this step: the run
## velocity plus the juke's side-step, the run velocity during a spin, or the
## locked dive velocity. Sets last_extra to the difference from run_velocity.
func step(run_velocity: Vector3, delta: float) -> Vector3:
	_juke_cooldown = maxf(_juke_cooldown - delta, 0.0)
	_spin_cooldown = maxf(_spin_cooldown - delta, 0.0)
	_freeze_left = maxf(_freeze_left - delta, 0.0)
	var out := run_velocity
	match state:
		State.JUKE:
			out = run_velocity + _side * tuning.juke_distance_m / tuning.juke_duration_s
			_move_time += delta
			if _move_time >= tuning.juke_duration_s:
				state = State.NONE
		State.SPIN:
			_move_time += delta
			if _move_time >= tuning.spin_duration_s:
				state = State.NONE
		State.DIVE:
			out = _dive_velocity
			_move_time += delta
			if _move_time >= tuning.dive_duration_s:
				state = State.NONE
				_dive_landed = true
	last_extra = out - run_velocity
	return out


## True once, on the first call after a dive's time ran out: the carrier has
## landed and the play should end.
func consume_dive_landing() -> bool:
	var landed := _dive_landed
	_dive_landed = false
	return landed


## 0 to 2 pi through a spin, for turning the body; 0 when not spinning.
func spin_angle() -> float:
	if state != State.SPIN:
		return 0.0
	return TAU * clampf(_move_time / tuning.spin_duration_s, 0.0, 1.0)


## True while a juke has the defenders frozen (its tackle window is open).
func is_freezing() -> bool:
	return _freeze_left > 0.0


## Cooldown left, in seconds, for HUD hints.
func juke_cooldown_left() -> float:
	return _juke_cooldown


func spin_cooldown_left() -> float:
	return _spin_cooldown


## True while a spin is on and it breaks wall pins (tuning).
func frees_from_pin() -> bool:
	return state == State.SPIN and tuning.spin_breaks_wall_pin


## Chance (0 to 1) that a tackle attempt of this kind (Tackle.Attempt) from a
## defender this far away loses to the carrier's move right now. 0 when no
## move helps. rating is the carrier's Elusiveness/Balance, 50 = flat default.
func evade_chance(attempt: int, defender_distance_m: float, rating: float = 50.0) -> float:
	var best := 0.0
	if is_freezing() and defender_distance_m <= tuning.juke_freeze_range_m:
		best = tuning.rated_chance(tuning.juke_evade_chance, rating)
	if state == State.SPIN:
		var base := tuning.spin_evade_chance_wrap
		if attempt == Tackle.Attempt.BIG_HIT:
			base = tuning.spin_evade_chance_big_hit
		elif attempt == Tackle.Attempt.DIVE:
			base = tuning.spin_evade_chance_dive
		best = maxf(best, tuning.rated_chance(base, rating))
	return best


## Rolls evade_chance() with a seeded RNG. True means the attempt whiffs.
func evades(attempt: int, defender_distance_m: float, random: RandomNumberGenerator,
		rating: float = 50.0) -> bool:
	var chance := evade_chance(attempt, defender_distance_m, rating)
	return chance > 0.0 and random.randf() < chance


## Clears everything: a new play starts or the play ended.
func reset() -> void:
	state = State.NONE
	last_extra = Vector3.ZERO
	_move_time = 0.0
	_juke_cooldown = 0.0
	_spin_cooldown = 0.0
	_freeze_left = 0.0
	_dive_landed = false
