# Ball carrier moves: juke, spin, dive (issue #118) and stiff arm, hurdle,
# truck (issue #119), all docs/gdd/05, with no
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
# - Stiff arm: a short window where a tackler beside the carrier (within the
#   arm's reach and far enough to the side) loses a tackle attempt, mostly
#   wraps (GDD 05: "beats wraps from the side"). The style version also tosses the
#   beaten tackler aside (#391, Tackle._toss()).
# - Hurdle: the carrier's standing jump. While in the air, a close defender's
#   dive tackle (and often a low wrap) whiffs; a standing big hit still lands.
# - Truck: turbo + stiff arm. Within reach, in any direction, the carrier runs
#   through a tackle; the chance goes up with the carrier's mass over the
#   defender's mass (flat weights until ratings exist).
#
# Every move that finishes, is cut short or beats a tackle emits one
# CarrierMoveRecord, the style scorer's (kind, variant, result), on
# move_resolved (#636). Nothing has to read this class' live state afterwards.
class_name CarrierMoves
extends RefCounted

enum State { NONE, JUKE, SPIN, DIVE, STIFF_ARM, HURDLE, TRUCK, TAUNT }

## How a juke looks (#391). All three move and evade alike; a style juke is always
## the head fake, a plain one rolls between the other two.
enum JukeVariant { SIDE_STEP, SIDE_HOP, HEAD_FAKE }

## Why a move did not start.
enum Check { OK, BUSY, COOLDOWN, TOO_SLOW }

## A move resolved (#636): it ran its full duration, was interrupted, or beat a
## tackle. Carries the (kind, variant, result) record the style scorer reads, so
## nothing has to read this class's live state after the fact.
signal move_resolved(record: CarrierMoveRecord)

var tuning: CarrierMoveTuning
var state := State.NONE
## True while the active move was triggered with the style modifier (LT + move)
## or is an open-field taunt (#270). Cleared when the move ends.
var is_style_move := false
## Velocity added to (or, in a dive, replacing) the run velocity by the last
## step(), so the controller can hand the plain run speed back to
## PlayerMovement.
var last_extra := Vector3.ZERO

## The last juke's side (-1 left, +1 right) and look (#391), for the animation.
var juke_side := 1
var juke_variant := JukeVariant.SIDE_STEP
## Rolls the juke's look only. Its own RNG, so seeded tackle contests do not shift.
var variant_rng := RandomNumberGenerator.new()
## Number of carrier moves chained within combo_window_s on the current carry (#452).
var combo_count := 0

var _move_time := 0.0
var _juke_cooldown := 0.0
var _spin_cooldown := 0.0
var _freeze_left := 0.0
var _freeze_is_style := false
var _iframe_left_s := 0.0
var _iframe_move := State.NONE
var _side := Vector3.ZERO
var _dive_velocity := Vector3.ZERO
var _dive_landed := false
var _dive_cooldown := 0.0
var _dive_recover_left_s := 0.0
var _arm_cooldown := 0.0
var _taunt_cooldown := 0.0
var _taunt_completed := false
var _combo_left_s := 0.0
## Last run direction on the field plane, for telling which side a tackler is on.
var _heading := Vector3.ZERO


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
	if state != State.NONE and state != State.TAUNT:
		return Check.BUSY
	if _juke_cooldown > 0.0:
		return Check.COOLDOWN
	if speed_mps < tuning.min_speed_mps:
		return Check.TOO_SLOW
	return Check.OK


func check_spin(speed_mps: float) -> Check:
	if state != State.NONE and state != State.TAUNT:
		return Check.BUSY
	if _spin_cooldown > 0.0:
		return Check.COOLDOWN
	if speed_mps < tuning.min_speed_mps:
		return Check.TOO_SLOW
	return Check.OK


func check_dive(speed_mps: float) -> Check:
	if state != State.NONE and state != State.TAUNT:
		return Check.BUSY
	if _dive_cooldown > 0.0:
		return Check.COOLDOWN
	if speed_mps < tuning.dive_min_speed_mps:
		return Check.TOO_SLOW
	return Check.OK


func check_stiff_arm(speed_mps: float) -> Check:
	if state != State.NONE and state != State.TAUNT:
		return Check.BUSY
	if _arm_cooldown > 0.0:
		return Check.COOLDOWN
	if speed_mps < tuning.min_speed_mps:
		return Check.TOO_SLOW
	return Check.OK


## Same checks as the stiff arm; the truck shares its cooldown. The controller
## only asks for it while turbo is held.
func check_truck(speed_mps: float) -> Check:
	return check_stiff_arm(speed_mps)


## A hurdle is the standing jump, so only a busy move stops it.
func check_hurdle() -> Check:
	if state != State.NONE and state != State.TAUNT:
		return Check.BUSY
	return Check.OK


## Open-field taunt (#270): requires running speed (min_speed_mps), no active
## move, and off cooldown so a carrier cannot stand still and farm meter.
func check_taunt(speed_mps: float = 0.0) -> Check:
	if state != State.NONE:
		return Check.BUSY
	if _taunt_cooldown > 0.0:
		return Check.COOLDOWN
	if speed_mps < tuning.min_speed_mps:
		return Check.TOO_SLOW
	return Check.OK


## Starts a juke to the side (-1 left, +1 right, as the carrier sees it).
## Returns the run velocity after the speed cost. Call after check_juke() is OK.
func start_juke(side: int, run_velocity: Vector3, style := false) -> Vector3:
	_resolve_interrupted()
	_side = right_of(run_velocity) * float(signi(side))
	state = State.JUKE
	is_style_move = style
	_move_time = 0.0
	_juke_cooldown = tuning.juke_cooldown_s
	_freeze_left = maxf(tuning.juke_freeze_window_s, tuning.style_juke_freeze_window_s) \
			if style else tuning.juke_freeze_window_s
	_freeze_is_style = style
	_iframe_left_s = tuning.juke_iframe_s
	_iframe_move = State.JUKE
	juke_side = signi(side)
	juke_variant = JukeVariant.HEAD_FAKE if style else pick_juke_variant(variant_rng.randf())
	_record_combo_move()
	return run_velocity * (1.0 - tuning.juke_speed_cost)


## The plain juke look for a roll of 0 to 1, by the tuning weights (#391).
func pick_juke_variant(roll: float) -> JukeVariant:
	if tuning.juke_side_hop_weight <= 0.0:
		return JukeVariant.SIDE_STEP
	var total := tuning.juke_side_step_weight + tuning.juke_side_hop_weight
	return JukeVariant.SIDE_STEP if roll * total < tuning.juke_side_step_weight else JukeVariant.SIDE_HOP


## Starts a spin. Returns the run velocity after the speed cost. Call after
## check_spin() is OK.
func start_spin(run_velocity: Vector3, style := false) -> Vector3:
	_resolve_interrupted()
	state = State.SPIN
	is_style_move = style
	_move_time = 0.0
	_spin_cooldown = tuning.spin_cooldown_s
	_iframe_left_s = tuning.spin_iframe_s
	_iframe_move = State.SPIN
	_record_combo_move()
	return run_velocity * (1.0 - tuning.spin_speed_cost)


## Starts a dive along the current run. Call after check_dive() is OK.
func start_dive(run_velocity: Vector3, style := false) -> void:
	_resolve_interrupted()
	var flat := Vector3(run_velocity.x, 0.0, run_velocity.z)
	var dir := flat.normalized() if flat.length_squared() > 0.000001 else Vector3.ZERO
	var reach := maxf(tuning.dive_extra_reach_m, tuning.style_dive_extra_reach_m) \
			if style else tuning.dive_extra_reach_m
	_dive_velocity = flat + dir * reach / tuning.dive_duration_s
	state = State.DIVE
	is_style_move = style
	_move_time = 0.0
	_dive_cooldown = tuning.dive_cooldown_s
	_dive_recover_left_s = 0.0


## Starts a stiff arm. Returns the run velocity after the speed cost. Call
## after check_stiff_arm() is OK.
func start_stiff_arm(run_velocity: Vector3, style := false) -> Vector3:
	_resolve_interrupted()
	state = State.STIFF_ARM
	is_style_move = style
	_move_time = 0.0
	_arm_cooldown = tuning.stiff_arm_cooldown_s
	_record_combo_move()
	return run_velocity * (1.0 - tuning.stiff_arm_speed_cost)


## Starts a truck (no speed cost: the turbo carries it). Call after
## check_truck() is OK.
func start_truck(style := false) -> void:
	_resolve_interrupted()
	state = State.TRUCK
	is_style_move = style
	_move_time = 0.0
	_arm_cooldown = tuning.truck_cooldown_s
	_record_combo_move()


## Starts a hurdle window as the carrier leaves the turf. Call after
## check_hurdle() is OK.
func start_hurdle(style := false) -> void:
	_resolve_interrupted()
	state = State.HURDLE
	is_style_move = style
	_move_time = 0.0
	_record_combo_move()


func _record_combo_move() -> void:
	combo_count = combo_count + 1 if _combo_left_s > 0.0 else 1
	_combo_left_s = tuning.combo_window_s


## The active move ran its full duration: record it as completed, then clear it.
func _finish_move() -> void:
	_emit_record(CarrierMoveRecord.Result.COMPLETED)
	state = State.NONE
	is_style_move = false


## A new move is taking over while one is still active (a taunt cancelled into a
## juke or spin): the old move ended early, so it is interrupted, not completed.
func _resolve_interrupted() -> void:
	if state != State.NONE:
		_emit_record(CarrierMoveRecord.Result.INTERRUPTED)


## Builds the record for the active move from state that is still live, and
## emits it. Nothing about the record changes afterwards (#636).
func _emit_record(result: int) -> void:
	if state == State.NONE:
		return
	move_resolved.emit(CarrierMoveRecord.new(state, _variant_of(state), result,
			is_style_move, maxi(combo_count, 1)))


## The look a kind carries in a record: a juke's variant, else no variant.
func _variant_of(kind: int) -> int:
	return juke_variant if kind == State.JUKE else CarrierMoveRecord.NO_VARIANT


## Starts an open-field taunt (#270). Exposes the carrier to heavy fumble and
## strip risk until it finishes or is cancelled into another move; finishing the
## full duration emits a completed record that pays Yeet points (#636).
func start_taunt() -> void:
	_resolve_interrupted()
	state = State.TAUNT
	is_style_move = true
	_move_time = 0.0
	_taunt_cooldown = tuning.taunt_cooldown_s


## Advances timers by delta and returns the velocity for this step: the run
## velocity plus the juke's side-step, the run velocity during a spin, or the
## locked dive velocity. Sets last_extra to the difference from run_velocity.
func step(run_velocity: Vector3, delta: float) -> Vector3:
	_juke_cooldown = maxf(_juke_cooldown - delta, 0.0)
	_spin_cooldown = maxf(_spin_cooldown - delta, 0.0)
	_dive_cooldown = maxf(_dive_cooldown - delta, 0.0)
	_dive_recover_left_s = maxf(_dive_recover_left_s - delta, 0.0)
	_arm_cooldown = maxf(_arm_cooldown - delta, 0.0)
	_taunt_cooldown = maxf(_taunt_cooldown - delta, 0.0)
	if _combo_left_s > 0.0:
		_combo_left_s = maxf(_combo_left_s - delta, 0.0)
		if _combo_left_s <= 0.0:
			combo_count = 0
	elif combo_count > 0:
		combo_count = 0
	var flat_run := Vector3(run_velocity.x, 0.0, run_velocity.z)
	if flat_run.length_squared() > 0.0001:
		_heading = flat_run.normalized()
	_freeze_left = maxf(_freeze_left - delta, 0.0)
	_iframe_left_s = maxf(_iframe_left_s - delta, 0.0)
	if _iframe_left_s <= 0.0:
		_iframe_move = State.NONE
	var out := run_velocity
	match state:
		State.JUKE:
			out = run_velocity + _side * tuning.juke_distance_m / tuning.juke_duration_s
			_move_time += delta
			if _move_time >= tuning.juke_duration_s:
				_finish_move()
		State.SPIN:
			_move_time += delta
			if _move_time >= tuning.spin_duration_s:
				_finish_move()
		State.STIFF_ARM, State.HURDLE, State.TRUCK:
			_move_time += delta
			if _move_time >= _contact_duration():
				_finish_move()
		State.DIVE:
			out = _dive_velocity
			_move_time += delta
			if _move_time >= tuning.dive_duration_s:
				_finish_move()
				_dive_landed = true
				_dive_recover_left_s = tuning.dive_recover_s
		State.TAUNT:
			out = run_velocity * (1.0 - tuning.taunt_speed_cost)
			_move_time += delta
			if _move_time >= tuning.taunt_duration_s:
				_finish_move()
				_taunt_completed = true
	if state == State.NONE and _dive_recover_left_s > 0.0:
		out = out * tuning.dive_recover_speed_scale
	last_extra = out - run_velocity
	return out


func _contact_duration() -> float:
	match state:
		State.STIFF_ARM:
			return tuning.stiff_arm_duration_s
		State.HURDLE:
			return tuning.hurdle_duration_s
		State.TRUCK:
			return tuning.truck_duration_s
	return 0.0


## True once, on the first call after a dive's time ran out: the carrier has
## landed and the play should end.
func consume_dive_landing() -> bool:
	var landed := _dive_landed
	_dive_landed = false
	_dive_cooldown = 0.0
	_dive_recover_left_s = 0.0
	return landed


## True once, on the first call after a taunt completed its full duration (#270).
func consume_taunt_completed() -> bool:
	var done := _taunt_completed
	_taunt_completed = false
	return done


## True while the carrier is actively executing a style-modified move (#270).
func is_in_style_move() -> bool:
	return state != State.NONE and is_style_move


## True while the carrier is mid-taunt (#270).
func is_taunting() -> bool:
	return state == State.TAUNT


func taunt_cooldown_left() -> float:
	return _taunt_cooldown


## 0 to 2 pi through a spin, for turning the body; 0 when not spinning. Eased, so
## the turn whips around in the middle (#391).
func spin_angle() -> float:
	if state != State.SPIN:
		return 0.0
	return TAU * smoothstep(0.0, 1.0, _move_time / tuning.spin_duration_s)


## True while a juke has the defenders frozen (its tackle window is open).
func is_freezing() -> bool:
	return _freeze_left > 0.0


## True while the carrier has active juke or spin invincibility frames.
func is_evading() -> bool:
	return _iframe_left_s > 0.0


## The move a whiff right now is credited to. A juke's freeze window outlasts its
## side-step, so a late whiff is still the juke's (#391).
func evading_move() -> State:
	if state != State.NONE and state != State.TAUNT:
		return state
	if _is_late_juke():
		return State.JUKE
	if is_evading():
		return _iframe_move
	return state


## True if a whiff right now is credited to a style move (#391).
func is_style_evade() -> bool:
	return _freeze_is_style if _is_late_juke() else is_in_style_move()


## Records that a tackler's attempt whiffed because of the move evading_move()
## credits (#636). A late juke keeps the juke's kind, look and style credit after
## its side-step ended, because the record is built here, not read later.
func record_beat_tackle() -> void:
	var kind := evading_move()
	if kind == State.NONE:
		return
	move_resolved.emit(CarrierMoveRecord.new(kind, _variant_of(kind),
			CarrierMoveRecord.Result.BEAT_TACKLE, is_style_evade(), maxi(combo_count, 1)))


func _is_late_juke() -> bool:
	return is_freezing() and (state == State.NONE or state == State.TAUNT)


## Cooldown left, in seconds, for HUD hints.
func juke_cooldown_left() -> float:
	return _juke_cooldown


func spin_cooldown_left() -> float:
	return _spin_cooldown


func dive_cooldown_left() -> float:
	return _dive_cooldown


func dive_recover_left() -> float:
	return _dive_recover_left_s


## Stiff arm and truck share this cooldown.
func arm_cooldown_left() -> float:
	return _arm_cooldown


## Seconds left in the current move-chaining combo window (#452).
func combo_time_left() -> float:
	return _combo_left_s


## Seconds left in the current move's own window (0.0 when none): the state's
## tuning duration minus the time already stepped, the same window step()
## ends the move at. The debug telemetry panel (#493) and tests read the live
## window without reaching into privates.
func move_time_left_s() -> float:
	if state == State.NONE:
		return 0.0
	var duration := 0.0
	match state:
		State.JUKE:
			duration = tuning.juke_duration_s
		State.SPIN:
			duration = tuning.spin_duration_s
		State.DIVE:
			duration = tuning.dive_duration_s
		State.TAUNT:
			duration = tuning.taunt_duration_s
		_:
			duration = _contact_duration()
	return maxf(duration - _move_time, 0.0)


## How far to the side an offset (from the carrier to a defender, on the field
## plane) is of the carrier's run: 0 straight ahead or behind, 1 square to
## the side. 1.0 when the carrier has no heading yet.
func side_fraction(offset_to_defender: Vector3) -> float:
	var flat := Vector3(offset_to_defender.x, 0.0, offset_to_defender.z)
	if flat.length_squared() < 0.000001 or _heading == Vector3.ZERO:
		return 1.0
	return absf(flat.normalized().cross(_heading).y)


## True while a spin is on and it breaks wall pins (tuning).
func frees_from_pin() -> bool:
	return state == State.SPIN and tuning.spin_breaks_wall_pin


## Chance (0 to 1) that a tackle attempt of this kind (Tackle.Attempt) from a
## defender this far away loses to the carrier's move right now. 0 when no
## move helps. rating is the carrier's Elusiveness/Balance, 50 = flat default.
## side_fraction (see side_fraction()) matters to the stiff arm; mass_ratio is
## the carrier's mass over the defender's, which matters to the truck. The
## defaults suit a defender square to the side and as heavy as the carrier.
func evade_chance(attempt: int, defender_distance_m: float, rating: float = 50.0,
		side_fraction_to_defender: float = 1.0, mass_ratio: float = 1.0) -> float:
	var best := 0.0
	# A style move adds its edge to every chance it rolls (decision 0022).
	var style := is_style_move and state != State.NONE
	if is_freezing() and defender_distance_m <= freeze_range_m():
		best = tuning.rated_chance(tuning.styled_chance(tuning.juke_evade_chance, _freeze_is_style), rating)
	if state == State.SPIN:
		var base := tuning.spin_evade_chance_wrap
		if attempt == Tackle.Attempt.BIG_HIT:
			base = tuning.spin_evade_chance_big_hit
		elif attempt == Tackle.Attempt.DIVE:
			base = tuning.spin_evade_chance_dive
		best = maxf(best, tuning.rated_chance(tuning.styled_chance(base, style), rating))
	if state == State.STIFF_ARM and defender_distance_m <= stiff_arm_range_m() \
			and side_fraction_to_defender >= tuning.stiff_arm_side_min:
		best = maxf(best, tuning.rated_chance(tuning.styled_chance(_by_attempt(attempt,
				tuning.stiff_arm_evade_chance_wrap, tuning.stiff_arm_evade_chance_big_hit,
				tuning.stiff_arm_evade_chance_dive), style), rating))
	if state == State.HURDLE and defender_distance_m <= tuning.hurdle_range_m:
		best = maxf(best, tuning.rated_chance(tuning.styled_chance(_by_attempt(attempt,
				tuning.hurdle_evade_chance_wrap, tuning.hurdle_evade_chance_big_hit,
				tuning.hurdle_evade_chance_dive), style), rating))
	if state == State.TRUCK and defender_distance_m <= tuning.truck_range_m:
		var truck := tuning.truck_evade_chance + (mass_ratio - 1.0) * tuning.truck_mass_shift
		if attempt == Tackle.Attempt.BIG_HIT:
			truck *= tuning.truck_big_hit_scale
		best = maxf(best, tuning.rated_chance(tuning.styled_chance(clampf(truck, 0.0, 1.0), style), rating))
	return best


## How close a defender must be for the juke's freeze to catch him: the style
## juke's longer range while its freeze runs (decision 0022), else the plain one.
func freeze_range_m() -> float:
	if _freeze_is_style:
		return maxf(tuning.juke_freeze_range_m, tuning.style_juke_freeze_range_m)
	return tuning.juke_freeze_range_m


## The stiff arm's reach: the style stiff arm's longer one while it runs.
func stiff_arm_range_m() -> float:
	if is_style_move and state == State.STIFF_ARM:
		return maxf(tuning.stiff_arm_range_m, tuning.style_stiff_arm_range_m)
	return tuning.stiff_arm_range_m


static func _by_attempt(attempt: int, wrap: float, big_hit: float, dive: float) -> float:
	if attempt == Tackle.Attempt.BIG_HIT:
		return big_hit
	if attempt == Tackle.Attempt.DIVE:
		return dive
	return wrap


## Rolls evade_chance() with a seeded RNG. True means the attempt whiffs.
func evades(attempt: int, defender_distance_m: float, random: RandomNumberGenerator,
		rating: float = 50.0, side_fraction_to_defender: float = 1.0, mass_ratio: float = 1.0) -> bool:
	var chance := evade_chance(attempt, defender_distance_m, rating, side_fraction_to_defender, mass_ratio)
	return chance > 0.0 and random.randf() < chance


## Clears everything: a new play starts or the play ended. A move still running
## here was cut short by the whistle, so it resolves as interrupted (#636).
func reset() -> void:
	_resolve_interrupted()
	state = State.NONE
	is_style_move = false
	last_extra = Vector3.ZERO
	_move_time = 0.0
	_juke_cooldown = 0.0
	_spin_cooldown = 0.0
	_freeze_left = 0.0
	_freeze_is_style = false
	_iframe_left_s = 0.0
	_iframe_move = State.NONE
	_dive_landed = false
	_dive_cooldown = 0.0
	_dive_recover_left_s = 0.0
	_arm_cooldown = 0.0
	_taunt_cooldown = 0.0
	_taunt_completed = false
	combo_count = 0
	_combo_left_s = 0.0
	_heading = Vector3.ZERO
