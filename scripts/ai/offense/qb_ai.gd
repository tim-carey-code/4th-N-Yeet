# Quarterback AI (issue #24, docs/gdd/07):
# - On run plays: drops toward the carrier and hands off.
# - On pass/trick plays: runs QB_DROP waypoints, reads receivers in Play.read_order
#   with per-read time windows, and checks pressure every tick to throw, scramble,
#   or throw away based on awareness and tuning data.
class_name QBAI
extends PlayerBrain

enum Decision { NONE, HANDOFF, THROW, SCRAMBLE, THROW_AWAY }

var drop_waypoints_yd: PackedVector2Array = PackedVector2Array()
var read_order: Array[StringName] = []
var handoff_role: StringName = &""

var drop_waypoint_index: int = 0
var drop_complete: bool = false
var current_read_index: int = 0
var read_timer_s: float = 0.0
var reads_checked: Array[StringName] = []
var last_decision: Decision = Decision.NONE
var target_role: StringName = &""

var _read_evaluated: bool = false
var _read_missed_open: bool = false


func is_under_pressure(ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	return ctx.nearest_defender_distance(position_yd) <= tuning.qb_pressure_radius_yd


func has_scramble_lane(ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	var probe := position_yd + Vector2(0.0, float(ctx.attack_dir) * (tuning.qb_scramble_lane_clear_yd * 0.5))
	return ctx.nearest_defender_distance(probe) >= tuning.qb_scramble_lane_clear_yd * 0.5


func is_receiver_open(rec_role: StringName, ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	if not ctx.offense_positions.has(rec_role):
		return false
	var rec_pos := ctx.offense_positions[rec_role]
	if position_yd.distance_to(rec_pos) > tuning.qb_max_throw_distance_yd:
		return false
	return ctx.nearest_defender_distance(rec_pos) >= tuning.qb_open_separation_yd


func step_qb(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> Decision:
	if state == State.PRE_SNAP:
		state = State.ASSIGNMENT
	if state == State.CELEBRATE:
		velocity_yd = Vector2.ZERO
		return last_decision
	# Already committed to throwing away or handing off/throwing: hold still or trail.
	if last_decision == Decision.THROW_AWAY or last_decision == Decision.THROW or last_decision == Decision.HANDOFF:
		velocity_yd = Vector2.ZERO
		return last_decision
	# Scrambling: follow the carrier potential field downfield.
	if last_decision == Decision.SCRAMBLE:
		var dir := CarrierAI.compute_potential_direction(
			position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
		steer_direction(dir, delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
		return last_decision

	# Run play: step toward the carrier and hand off cleanly.
	if handoff_role != &"" and ctx.offense_positions.has(handoff_role):
		var carrier_pos := ctx.offense_positions[handoff_role]
		if position_yd.distance_to(carrier_pos) <= tuning.handoff_distance_yd:
			last_decision = Decision.HANDOFF
			target_role = handoff_role
			velocity_yd = Vector2.ZERO
			return last_decision
		steer_toward(carrier_pos, delta, tuning.handoff_distance_yd * 0.5)
		return Decision.NONE

	# Pass/trick play: check urgent pressure first.
	if is_under_pressure(ctx, tuning):
		var hot_target := _find_any_open_read(ctx, tuning)
		if hot_target != &"":
			return _commit_throw(hot_target)
		return _commit_escape_pressure(ctx, tuning)

	# Run dropback waypoints before reading (or step through drop).
	if not drop_complete and drop_waypoint_index < drop_waypoints_yd.size():
		if steer_toward(drop_waypoints_yd[drop_waypoint_index], delta, tuning.waypoint_arrival_yd):
			drop_waypoint_index += 1
			if drop_waypoint_index >= drop_waypoints_yd.size():
				drop_complete = true
		return Decision.NONE

	# No read_order on this play: scramble into open space.
	if read_order.is_empty():
		return _commit_scramble()

	# Read receivers in read_order, one time window each.
	if current_read_index < read_order.size():
		var candidate := read_order[current_read_index]
		if not _read_evaluated:
			_read_evaluated = true
			_read_missed_open = false
			reads_checked.append(candidate)
		if not _read_missed_open and is_receiver_open(candidate, ctx, tuning):
			if _passes_read_check(ctx, tuning):
				return _commit_throw(candidate)
			_read_missed_open = true
		read_timer_s += delta
		velocity_yd = Vector2.ZERO
		if read_timer_s >= tuning.qb_read_window_s:
			read_timer_s = 0.0
			current_read_index += 1
			_read_evaluated = false
			_read_missed_open = false
		return Decision.NONE

	# Exhausted all reads with nobody open: scramble or throw away.
	return _commit_escape_pressure(ctx, tuning)


func _find_any_open_read(ctx: OffenseContext, tuning: OffenseAITuning) -> StringName:
	for rec_role: StringName in read_order:
		if rec_role not in reads_checked:
			reads_checked.append(rec_role)
		if is_receiver_open(rec_role, ctx, tuning):
			return rec_role
	return &""


func _passes_read_check(ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	if tuning.qb_read_accuracy >= 1.0:
		return true
	if tuning.qb_read_accuracy <= 0.0:
		return false
	if ctx.rng == null:
		return true
	return ctx.rng.randf() < tuning.qb_read_accuracy


func _commit_throw(rec_role: StringName) -> Decision:
	last_decision = Decision.THROW
	target_role = rec_role
	velocity_yd = Vector2.ZERO
	return last_decision


func _commit_scramble() -> Decision:
	last_decision = Decision.SCRAMBLE
	target_role = role
	return last_decision


func _commit_escape_pressure(ctx: OffenseContext, tuning: OffenseAITuning) -> Decision:
	if has_scramble_lane(ctx, tuning):
		return _commit_scramble()
	if awareness >= tuning.qb_throw_away_awareness_min:
		last_decision = Decision.THROW_AWAY
		target_role = &""
		velocity_yd = Vector2.ZERO
		return last_decision
	return _commit_scramble()
