# Speed, acceleration and turbo bar for one player (issue #17), with no scene
# nodes, so the controller, AI and headless sims all share the same math and
# tests can step it frame by frame. Values come from a MovementTuning resource
# (docs/gdd/04, 05). Works on the field plane only: y is left to the body.
class_name PlayerMovement
extends RefCounted

var tuning: MovementTuning
## Horizontal velocity in m/s (y is always 0).
var velocity := Vector3.ZERO
## Turbo bar, 0.0 (empty) to 1.0 (full).
var turbo := 1.0
## Multiplies top speed (and turbo speed): 1.0 normally, 1.1 during a Yeet
## Meter cash-in (issue #164).
var speed_scale := 1.0
## Caps speed while a block holds this player up (issue #231): 1.0 normally;
## Blocking sets it below 1 for a held defender and his blocker. Unlike
## speed_scale it bites at once, so a defender stops on contact.
var hold_scale := 1.0
## True while the player's team is in Yeet mode with unlimited turbo (#789): the bar never drains.
var turbo_unlimited := false
## Multiplies acceleration only (never top speed or braking): 1.0 normally. The live
## defense driver lowers it for the CPU defenders it steers, so a juke or cut still buys
## the carrier space after the quick starts of #711.
var accel_scale := 1.0
## Optional movement mode & directional cone tuning (#607). Null preserves
## unconstrained omni-directional movement.
var mode_tuning: MovementModeTuning = null
var mode: int = MovementModeTuning.Mode.FREE_RUN
var role_speed_cap: float = 1.0
## Normalized 0..1 agility share used to compute LIMITED_TURN upper turn caps (minf,
## never multiplied onto RatingMapping's turn rate). Set via set_agility_rating().
var agility_share: float = 0.5
## Optional facing direction on the field plane for directional speed cones.
var facing_dir: Vector3 = Vector3.ZERO

var _turbo_active := false
## Ankle-breaker burst (#460): a short speed-up after a juke or spin beats a
## tackler. Its own factor, so it never fights the Yeet speed_scale.
var _burst_scale := 1.0
var _burst_left_s := 0.0
## Plant/Cut state: brief foot-plant speed drop before bursting out of sharp (>90°) cuts.
## The speed the last step was steering toward (m/s, 0 with no stick), and whether the stick
## was at rest. PlayerVisual reads these to pick the run start and run stop clips (#630).
var target_speed_mps := 0.0
var input_released := true
var _plant_left_s := 0.0
var _plant_dir := Vector3.ZERO
var _plant_start_speed := 0.0
var _plant_turn_sign := 0.0
## Optional data-driven cut table & decaying momentum carry (#608).
var cut_table: CutTableTuning = null
var momentum_carry: MomentumCarry = null
var _active_cut_band: CutBand = null


func _init(p_tuning: MovementTuning = null) -> void:
	tuning = p_tuning


## Advances one step. direction is the wanted run direction on the field plane
## (length 0 to 1; a half-tilted stick runs at half speed). turbo_held is the
## turbo button. Returns the new horizontal velocity.
func step(direction: Vector3, turbo_held: bool, delta: float) -> Vector3:
	direction.y = 0.0
	direction = direction.limit_length(1.0)
	var amount := direction.length()
	_turbo_active = turbo_held and turbo > 0.0 and amount > 0.0
	var burst := burst_scale()
	var target_speed := tuning.top_speed_mps * speed_scale * burst * amount
	if _turbo_active:
		target_speed *= tuning.turbo_multiplier
	if mode_tuning != null:
		target_speed *= clampf(role_speed_cap, 0.0, 1.0)
		if amount > 0.0 and facing_dir.length_squared() > 0.0001:
			var flat_face := Vector3(facing_dir.x, 0.0, facing_dir.z).normalized()
			var angle_deg := rad_to_deg(absf(flat_face.signed_angle_to(direction / amount, Vector3.UP)))
			target_speed *= mode_tuning.direction_speed_scale(angle_deg)
	target_speed_mps = target_speed
	input_released = amount <= 0.0
	if _plant_left_s > 0.0:
		velocity = _step_plant(direction, amount, target_speed, delta)
	elif amount <= 0.0 or (mode_tuning != null and mode == MovementModeTuning.Mode.STOP):
		velocity = velocity.move_toward(Vector3.ZERO, tuning.deceleration() * delta)
	else:
		velocity = _steer(direction / amount, target_speed, delta)
	if hold_scale < 1.0:
		var cap := tuning.top_speed_mps * speed_scale * burst * hold_scale
		if _turbo_active:
			cap *= tuning.turbo_multiplier
		velocity = velocity.limit_length(cap)
	_update_turbo(delta)
	_burst_left_s = maxf(_burst_left_s - delta, 0.0)
	return velocity


func _steer(direction: Vector3, target_speed: float, delta: float) -> Vector3:
	var speed := velocity.length()
	var acceleration := tuning.acceleration() * accel_scale
	if is_zero_approx(speed):
		var launch := maxf(acceleration * delta, target_speed * tuning.launch_speed_share)
		return direction * minf(launch, target_speed)

	var heading := velocity / speed
	var angle := heading.signed_angle_to(direction, Vector3.UP)
	if absf(angle) >= deg_to_rad(tuning.reversal_angle_deg):
		# Brake straight before pivoting, then use any time left in this step to
		# launch into the new direction (#414).
		var braking := tuning.deceleration() * tuning.reversal_brake_multiplier
		var stop_time := speed / braking
		if delta < stop_time:
			return heading * (speed - braking * delta)
		var launch := maxf(acceleration * (delta - stop_time), target_speed * tuning.launch_speed_share)
		return direction * minf(launch, target_speed)

	var band := cut_table.pick_band(rad_to_deg(absf(angle))) if cut_table != null else null
	if band != null and speed >= cut_table.min_speed_mps and band.duration_s > 0.0:
		_active_cut_band = band
		_plant_left_s = maxf(band.duration_s - delta, 0.0)
		_plant_dir = direction
		_plant_start_speed = speed
		_plant_turn_sign = signf(angle)
		if momentum_carry != null:
			momentum_carry.capture(velocity)
		var base_vel := heading * (speed * band.speed_scale)
		if momentum_carry != null and momentum_carry.is_active():
			return (base_vel + momentum_carry.step(delta, target_speed)).limit_length(maxf(target_speed, speed))
		return base_vel
	if tuning.plant_duration_s > 0.0 and absf(angle) > deg_to_rad(tuning.plant_angle_deg) \
			and speed >= tuning.plant_min_speed_mps:
		_active_cut_band = null
		_plant_left_s = maxf(tuning.plant_duration_s - delta, 0.0)
		_plant_dir = direction
		_plant_start_speed = speed
		_plant_turn_sign = signf(angle)
		return heading * (speed * tuning.plant_speed_scale)

	var turbo_top := tuning.top_speed_mps * maxf(tuning.turbo_multiplier, 1.001)
	# The carve eases in from carve_start_speed_share of top speed up to full turbo speed (#492).
	var carve_from := tuning.top_speed_mps * tuning.carve_start_speed_share
	var sprint_share := clampf((speed - carve_from) / maxf(turbo_top - carve_from, 0.001), 0.0, 1.0)
	var effective_turn_deg_s := tuning.cut_turn_rate_deg_s * lerpf(1.0, tuning.sprint_turn_rate_scale, sprint_share)
	if mode_tuning != null and mode == MovementModeTuning.Mode.LIMITED_TURN:
		var speed_share := clampf(speed / maxf(tuning.top_speed_mps, 0.001), 0.0, 1.0)
		effective_turn_deg_s = minf(effective_turn_deg_s, mode_tuning.turn_cap_deg_s(agility_share, speed_share))
	var turn_limit := deg_to_rad(effective_turn_deg_s) * delta
	var turn := clampf(angle, -turn_limit, turn_limit)
	# Scale the loss to the angle actually turned. A shallow weave spends much
	# less speed than a square cut, regardless of the number of physics steps.
	var retained := speed * pow(tuning.cut_speed_retention, absf(turn) / (PI * 0.5))
	var rate := acceleration if retained < target_speed else tuning.deceleration()
	return heading.rotated(Vector3.UP, turn) * move_toward(retained, target_speed, rate * delta)


func _step_plant(direction: Vector3, amount: float, target_speed: float, delta: float) -> Vector3:
	if amount > 0.0:
		_plant_dir = direction / amount
	_plant_left_s = maxf(_plant_left_s - delta, 0.0)
	var scale := _active_cut_band.speed_scale if _active_cut_band != null else tuning.plant_speed_scale
	var duration := _active_cut_band.duration_s if _active_cut_band != null else tuning.plant_duration_s
	var boost_scale := _active_cut_band.exit_boost_scale if _active_cut_band != null else tuning.cut_boost_scale
	var boost_dur := _active_cut_band.exit_boost_duration_s if _active_cut_band != null else tuning.cut_boost_duration_s
	var plant_speed := minf(_plant_start_speed * scale, target_speed)
	if _plant_left_s > 0.0001:
		var cur_dir := velocity.normalized() if velocity.length_squared() > 0.0001 else _plant_dir
		var angle := cur_dir.signed_angle_to(_plant_dir, Vector3.UP)
		var step_turn := clampf(angle, -PI * delta / maxf(duration, 0.01),
				PI * delta / maxf(duration, 0.01))
		var base_vel := cur_dir.rotated(Vector3.UP, step_turn) * plant_speed
		if momentum_carry != null and momentum_carry.is_active():
			return (base_vel + momentum_carry.step(delta, target_speed)).limit_length(maxf(target_speed, _plant_start_speed))
		return base_vel
	_plant_left_s = 0.0
	_plant_turn_sign = 0.0
	_active_cut_band = null
	if momentum_carry != null:
		momentum_carry.clear()
	if boost_scale > 1.0 and boost_dur > 0.0 \
			and (_burst_left_s <= 0.0 or boost_scale >= _burst_scale):
		start_burst(boost_scale, boost_dur)
	var exit_speed := maxf(plant_speed, target_speed * tuning.launch_speed_share)
	return _plant_dir * minf(exit_speed, target_speed)


## Active CutBand id when inside a table-driven cut, or &"" otherwise (#608).
func active_cut_band_id() -> StringName:
	return _active_cut_band.id if _plant_left_s > 0.0 and _active_cut_band != null else &""


## True while the player is in the brief Plant/Cut state before exploding out of a sharp cut.
func is_planting() -> bool:
	return _plant_left_s > 0.0


## Sign of the active Plant/Cut turn (+1 left, -1 right, 0 when not planting).
func plant_turn_sign() -> float:
	return _plant_turn_sign if _plant_left_s > 0.0 else 0.0


## Speed on the field plane, in m/s.
func get_speed() -> float:
	return velocity.length()


## True when the last step ran with turbo (held, bar not empty, moving).
func is_turbo_active() -> bool:
	return _turbo_active


## Fills the turbo bar (between plays, docs/gdd/05).
func refill_turbo() -> void:
	turbo = 1.0


## Adds to the turbo bar, clamped to 0..1. Returns what was really added (#460).
func add_turbo(amount: float) -> float:
	var before := turbo
	turbo = clampf(turbo + amount, 0.0, 1.0)
	return turbo - before


## Speeds the player up by scale for duration_s seconds (#460). A new burst
## replaces a running one.
func start_burst(scale: float, duration_s: float) -> void:
	if scale <= 1.0 or duration_s <= 0.0:
		return
	_burst_scale = scale
	_burst_left_s = duration_s


## The speed factor of the running burst: 1.0 when there is none.
func burst_scale() -> float:
	return _burst_scale if _burst_left_s > 0.0 else 1.0


## Seconds left on the burst.
func burst_time_left() -> float:
	return _burst_left_s


## Ends any burst now (a new play).
func reset_burst() -> void:
	_burst_scale = 1.0
	_burst_left_s = 0.0
	_plant_left_s = 0.0
	_plant_turn_sign = 0.0
	_active_cut_band = null
	if momentum_carry != null:
		momentum_carry.clear()


## Applies role_speed_cap from mode_tuning for carrier vs non-carrier roles (#607).
func apply_role_speed_cap(is_carrier: bool) -> void:
	role_speed_cap = mode_tuning.speed_cap_for_role(is_carrier) if mode_tuning != null else 1.0


## Derives agility_share (0..1) from a PlayerData agility rating so LIMITED_TURN
## caps match the player's RatingMapping scale without double-multiplying.
func set_agility_rating(rating: int) -> void:
	agility_share = clampf(float(rating - PlayerData.RATING_MIN)
			/ float(PlayerData.RATING_MAX - PlayerData.RATING_MIN), 0.0, 1.0)


## Takes on a velocity the body really moved at (after walls stop it), so the
## next step accelerates from there.
func sync_velocity(actual: Vector3) -> void:
	velocity = Vector3(actual.x, 0.0, actual.z)


func _update_turbo(delta: float) -> void:
	if turbo_unlimited:
		turbo = 1.0
	elif _turbo_active:
		turbo = maxf(turbo - tuning.turbo_drain_per_s * delta, 0.0)
	elif get_speed() <= tuning.top_speed_mps * tuning.walk_speed_share:
		turbo = minf(turbo + tuning.turbo_walk_refill_per_s * delta, 1.0)
