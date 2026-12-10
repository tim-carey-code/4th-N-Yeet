# Quarterback AI (issue #24, docs/gdd/07):
# - On run plays: drops toward the carrier and hands off.
# - On pass/trick plays: runs QB_DROP waypoints, reads receivers in Play.read_order
#   with per-read time windows, and checks pressure every tick to throw, scramble,
#   or throw away based on awareness and tuning data.
class_name QBAI
extends PlayerBrain

enum Decision { NONE, HANDOFF, TOSS, THROW, SCRAMBLE, THROW_AWAY }

var drop_waypoints_yd: PackedVector2Array = PackedVector2Array()
var read_order: Array[StringName] = []
var handoff_role: StringName = &""
## Designed toss/pitch run play (#384): pitches to handoff_role after toss_release_delay_s.
var is_toss_play: bool = false
var toss_timer_s: float = 0.0
## Run play: the spot the QB walks to while the carrier comes to meet him (#230).
var mesh_point_yd: Vector2 = Vector2.ZERO
var has_mesh := false
## A human plays this QB on a pass play (#28): the brain makes no decisions and
## never moves him. On a run play the AI still makes the handoff.
var human := false

var drop_waypoint_index: int = 0
var drop_complete: bool = false
var current_read_index: int = 0
var read_timer_s: float = 0.0
var reads_checked: Array[StringName] = []
var last_decision: Decision = Decision.NONE
var target_role: StringName = &""
## True when the committed throw is a lob, false for a bullet.
var throw_is_lob: bool = false

var _read_evaluated: bool = false
var _read_missed_open: bool = false


func is_under_pressure(ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	return ctx.nearest_defender_distance(position_yd) <= tuning.qb_pressure_radius_yd


func has_scramble_lane(ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	var reach := tuning.qb_scramble_lane_clear_yd * tuning.qb_scramble_probe_factor
	var probe := position_yd + Vector2(0.0, float(ctx.attack_dir) * reach)
	return ctx.nearest_defender_distance(probe) >= reach


## True if the QB can throw to this receiver now: behind the line of
## scrimmage, the real pass physics can reach him, and he has separation.
func is_receiver_open(rec_role: StringName, ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	if not ctx.offense_positions.has(rec_role) or not ctx.is_behind_line(position_yd):
		return false
	var rec_pos := ctx.offense_positions[rec_role]
	if ctx.nearest_defender_distance(rec_pos) < tuning.qb_open_separation_yd:
		return false
	return ctx.solve_throw(position_yd, rec_role, wants_lob(rec_role, ctx, tuning)).valid


## Deep receivers get a lob, near ones a bullet.
func wants_lob(rec_role: StringName, ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	if not ctx.offense_positions.has(rec_role):
		return true
	return position_yd.distance_to(ctx.offense_positions[rec_role]) >= tuning.qb_lob_min_distance_yd


## The committed pass couldn't be made after all. Let the QB choose again.
func cancel_throw() -> void:
	if last_decision != Decision.THROW and last_decision != Decision.THROW_AWAY:
		return
	last_decision = Decision.NONE
	target_role = &""
	_read_missed_open = true


func step_qb(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> Decision:
	if state == State.PRE_SNAP:
		state = State.ASSIGNMENT
	if state == State.CELEBRATE:
		velocity_yd = Vector2.ZERO
		return last_decision
	if human and handoff_role == &"":
		velocity_yd = Vector2.ZERO
		return Decision.NONE
	# Already committed to throwing away or handing off/tossing/throwing: hold still or trail.
	if last_decision == Decision.THROW_AWAY or last_decision == Decision.THROW \
			or last_decision == Decision.HANDOFF or last_decision == Decision.TOSS:
		velocity_yd = Vector2.ZERO
		return last_decision
	# Scrambling: follow the carrier potential field downfield.
	if last_decision == Decision.SCRAMBLE:
		var dir := CarrierAI.compute_potential_direction(
			position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
		steer_direction(dir, delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
		return last_decision

	# Run play: either pitch a designed toss (#384) or step toward the carrier and hand off.
	if handoff_role != &"" and ctx.offense_positions.has(handoff_role):
		if is_toss_play:
			toss_timer_s += delta
			if drop_waypoint_index < drop_waypoints_yd.size():
				if steer_toward(drop_waypoints_yd[drop_waypoint_index], delta, tuning.waypoint_arrival_yd):
					drop_waypoint_index += 1
			else:
				velocity_yd = Vector2.ZERO
			if toss_timer_s >= tuning.toss_release_delay_s:
				last_decision = Decision.TOSS
				target_role = handoff_role
				return last_decision
			return Decision.NONE
		var carrier_pos := ctx.offense_positions[handoff_role]
		if position_yd.distance_to(carrier_pos) <= tuning.handoff_distance_yd:
			last_decision = Decision.HANDOFF
			target_role = handoff_role
			velocity_yd = Vector2.ZERO
			return last_decision
		var meet := mesh_point_yd if has_mesh else carrier_pos
		steer_toward(meet, delta, tuning.handoff_distance_yd * tuning.handoff_approach_factor)
		return Decision.NONE

	# No forward pass is allowed (a run play or a run try): the QB runs his
	# designed path, if he has one, then takes off with the ball.
	if ctx.passes_disabled:
		if _step_drop(delta, tuning):
			return Decision.NONE
		return _commit_scramble()

	# Pass/trick play: check urgent pressure first. One look at the current and
	# remaining reads, with the same read-accuracy roll as a normal read (GDD 07).
	if is_under_pressure(ctx, tuning):
		var hot_target := _find_open_remaining_read(ctx, tuning)
		if hot_target != &"" and _passes_read_check(ctx, tuning):
			return _commit_throw(hot_target, ctx, tuning)
		var escape := _commit_escape_pressure(ctx, tuning)
		if escape != Decision.NONE:
			return escape
		# Too early to give up on the play (#234): keep dropping and reading.

	# Run dropback waypoints before reading (or step through drop).
	if _step_drop(delta, tuning):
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
				return _commit_throw(candidate, ctx, tuning)
			_read_missed_open = true
		read_timer_s += delta
		velocity_yd = Vector2.ZERO
		if read_timer_s >= tuning.qb_read_window_s:
			read_timer_s = 0.0
			current_read_index += 1
			_read_evaluated = false
			_read_missed_open = false
		return Decision.NONE

	# Exhausted all reads with nobody open and no pressure: take off running.
	# Throw-aways are for a QB under pressure with nowhere to go.
	return _commit_scramble()


## One step along the dropback waypoints. True while there is still drop to run.
func _step_drop(delta: float, tuning: OffenseAITuning) -> bool:
	if drop_complete or drop_waypoint_index >= drop_waypoints_yd.size():
		return false
	if steer_toward(drop_waypoints_yd[drop_waypoint_index], delta, tuning.waypoint_arrival_yd):
		drop_waypoint_index += 1
		if drop_waypoint_index >= drop_waypoints_yd.size():
			drop_complete = true
	return true


## The first open receiver from the current read on. Doesn't touch reads_checked,
## which records the normal progression.
func _find_open_remaining_read(ctx: OffenseContext, tuning: OffenseAITuning) -> StringName:
	for i in range(current_read_index, read_order.size()):
		if is_receiver_open(read_order[i], ctx, tuning):
			return read_order[i]
	return &""


func _passes_read_check(ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	if tuning.qb_read_accuracy >= 1.0:
		return true
	if tuning.qb_read_accuracy <= 0.0:
		return false
	if ctx.rng == null:
		return true
	return ctx.rng.randf() < tuning.qb_read_accuracy


func _commit_throw(rec_role: StringName, ctx: OffenseContext, tuning: OffenseAITuning) -> Decision:
	last_decision = Decision.THROW
	target_role = rec_role
	throw_is_lob = wants_lob(rec_role, ctx, tuning)
	velocity_yd = Vector2.ZERO
	return last_decision


func _commit_scramble() -> Decision:
	last_decision = Decision.SCRAMBLE
	target_role = role
	return last_decision


## What the QB does when a rusher is on him and nobody is open (#234). A throw
## away is the last resort:
## 1. a clear lane: scramble;
## 2. a receiver with at least qb_checkdown_separation_yd on him: throw to him;
## 3. on a try or the last down (must_complete), where an incompletion is a
##    turnover or a failed try: force the throw to the best reachable receiver,
##    else scramble, never a throw away;
## 4. a QB aware enough, trapped, and past qb_min_pocket_time_s: throw it away;
## 5. before that, NONE: he holds so the routes can develop;
## 6. a QB not aware enough: scramble.
func _commit_escape_pressure(ctx: OffenseContext, tuning: OffenseAITuning) -> Decision:
	if has_scramble_lane(ctx, tuning):
		return _commit_scramble()
	var checkdown := _best_reachable_read(ctx, tuning, tuning.qb_checkdown_separation_yd, current_read_index)
	if checkdown != &"" and _passes_read_check(ctx, tuning):
		return _commit_throw(checkdown, ctx, tuning)
	if ctx.must_complete:
		var forced := _best_reachable_read(ctx, tuning, -INF, 0)
		if forced != &"":
			return _commit_throw(forced, ctx, tuning)
		return _commit_scramble()
	if awareness < tuning.qb_throw_away_awareness_min:
		return _commit_scramble()
	if ctx.elapsed_s < tuning.qb_min_pocket_time_s:
		return Decision.NONE
	last_decision = Decision.THROW_AWAY
	target_role = &""
	velocity_yd = Vector2.ZERO
	return last_decision


## The read-order receiver (from read index from_index on) the QB can reach with
## the most room around him, who has at least min_separation_yd on him. A
## checkdown only looks at the reads he has not passed yet, like the hot read;
## a forced throw on the last down looks at all of them. &"" when there is none.
func _best_reachable_read(ctx: OffenseContext, tuning: OffenseAITuning, min_separation_yd: float,
		from_index: int) -> StringName:
	var best: StringName = &""
	var best_gap := -INF
	for i in range(from_index, read_order.size()):
		var rec_role := read_order[i]
		if not ctx.offense_positions.has(rec_role) or not ctx.is_behind_line(position_yd):
			continue
		var gap := ctx.nearest_defender_distance(ctx.offense_positions[rec_role])
		if gap < min_separation_yd or gap <= best_gap:
			continue
		if not ctx.solve_throw(position_yd, rec_role, wants_lob(rec_role, ctx, tuning)).valid:
			continue
		best = rec_role
		best_gap = gap
	return best
