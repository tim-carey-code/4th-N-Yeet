# Quarterback AI (issue #24, docs/gdd/07):
# - On run plays: drops toward the carrier and hands off.
# - On pass/trick plays: runs QB_DROP waypoints, reads receivers in Play.read_order
#   with per-read time windows, and checks pressure every tick to throw, scramble,
#   or throw away based on awareness and tuning data.
class_name QBAI
extends PlayerBrain

## How close a 3 / 5 / 7-step drop must get to its spot to count as landed (yards).
const DROP_ARRIVAL_YD := 0.1

enum Decision { NONE, HANDOFF, TOSS, THROW, SCRAMBLE, THROW_AWAY }

var drop_waypoints_yd: PackedVector2Array = PackedVector2Array()
var read_order: Array[StringName] = []
var handoff_role: StringName = &""
## Designed toss/pitch run play (#384): pitches to handoff_role after toss_release_delay_s.
var is_toss_play: bool = false
var toss_timer_s: float = 0.0
## Run play: seconds until he has caught the snap; he cannot hand off before (#739).
var handoff_wait_s: float = 0.0
## Option run (#477): he runs drop_waypoints_yd to the edge and reads the edge
## defender, pitching to handoff_role or keeping. option_side is +1 or -1 (field x).
var is_option_play: bool = false
var option_side := 1.0
var option_time_s := 0.0
## Flea Flicker (#831): after handing off to HB, QB drops behind mesh to catch the pitch-back and throw.
var is_flea_flicker: bool = false


## Designed QB run play (e.g. QB Draw, #822): fakes drop waypoint 0 then scrambles along remaining waypoints.
var is_qb_run: bool = false
## Run play: the spot the QB walks to while the carrier comes to meet him (#230).
var mesh_point_yd: Vector2 = Vector2.ZERO
var has_mesh := false
## A human plays this QB on a pass play (#28): the brain makes no decisions and
## never moves him. On a run play the AI still makes the handoff.
var human := false

## The 3 / 5 / 7-step drop (#439): 0 for a play with an authored path, and the speed
## that covers it in the step cadence. `_drop_cancelled` is a human QB who took the
## stick or began a throw.
var drop_steps: int = 0
var drop_speed_yd_s: float = 0.0
var _drop_cancelled := false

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
## Rollout (#432): rolling out behind the line while still reading, at most once a play.
var _rolling := false
var _roll_done := false
var _roll_dir := 1.0
var _roll_time_s := 0.0
## After a throw from a rollout he keeps his feet moving for a moment.
var _roll_throw_left_s := 0.0
## Quick release: seconds until his next look around the field, and until a missed
## read may be looked at again (OffenseAITuning.qb_look_interval_s).
var _look_left_s := 0.0
var _miss_left_s := 0.0
## The committed throw came from a scramble: if it can't be made he keeps running.
var _throw_from_scramble := false


## True while he is rolling out of the pocket (issue #432).
func is_rolling_out() -> bool:
	return _rolling


## True while a human QB's drop is still running by itself (issue #439).
func is_dropping() -> bool:
	return drop_steps > 0 and not drop_complete and not _drop_cancelled \
			and drop_waypoint_index < drop_waypoints_yd.size()


## Yards left along the stepped drop's remaining waypoints, 0 when it is not running
## (#711). The driver brakes the body into the drop's depth with it.
func drop_distance_left_yd() -> float:
	if not is_dropping():
		return 0.0
	var left := position_yd.distance_to(drop_waypoints_yd[drop_waypoint_index])
	for i in range(drop_waypoint_index + 1, drop_waypoints_yd.size()):
		left += drop_waypoints_yd[i - 1].distance_to(drop_waypoints_yd[i])
	return left


## A human QB took the stick or started a throw: the drop is over.
func cancel_drop() -> void:
	_drop_cancelled = true
	drop_complete = true


## Fraction of the drop done, 0 to 1, by distance covered.
func drop_progress() -> float:
	if drop_steps <= 0 or drop_waypoints_yd.is_empty():
		return 1.0
	return 1.0 if drop_complete else clampf(float(drop_waypoint_index) / float(drop_waypoints_yd.size()), 0.0, 1.0)


## Set in the pocket (#439): the drop is done, he has not run, rolled or decided to.
func is_set() -> bool:
	return drop_steps > 0 and drop_complete and not _drop_cancelled and not _rolling \
			and last_decision in [Decision.NONE, Decision.THROW, Decision.THROW_AWAY]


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
	_roll_throw_left_s = 0.0
	if _throw_from_scramble:
		_throw_from_scramble = false
		last_decision = Decision.SCRAMBLE
		target_role = role


func step_qb(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> Decision:
	if state == State.PRE_SNAP:
		state = State.ASSIGNMENT
	if state == State.CELEBRATE:
		velocity_yd = Vector2.ZERO
		return last_decision
	if human and (handoff_role == &"" or is_option_play):
		# A human QB makes no decisions; his drop runs until he takes the stick (#439).
		if not (is_dropping() and _step_drop(delta, tuning)):
			velocity_yd = Vector2.ZERO
		return Decision.NONE
	# Already committed to throwing away or handing off/tossing/throwing: hold still or trail.
	if is_flea_flicker and last_decision == Decision.HANDOFF:
		if ctx.ball_carrier_role == role:
			is_flea_flicker = false
			handoff_role = &""
			last_decision = Decision.NONE
			target_role = &""
			drop_complete = true
		else:
			if attack_thrown_ball(delta, ctx, tuning):
				return Decision.HANDOFF
			var drop_spot := drop_waypoints_yd[0] if not drop_waypoints_yd.is_empty() \
					else mesh_point_yd - Vector2(0.0, float(ctx.attack_dir) * tuning.handoff_distance_yd * 1.5)
			drop_spot.x = clampf(drop_spot.x, -ctx.half_width_yd, ctx.half_width_yd)
			drop_spot.y = clampf(drop_spot.y, -ctx.end_zone_depth_yd, ctx.field_length_yd + ctx.end_zone_depth_yd)
			steer_toward(drop_spot, delta, tuning.waypoint_arrival_yd * 0.5)
			return Decision.HANDOFF
	if last_decision == Decision.THROW_AWAY or last_decision == Decision.THROW \
			or last_decision == Decision.HANDOFF or last_decision == Decision.TOSS:
		if last_decision == Decision.THROW and _roll_throw_left_s > 0.0:
			# A throw on the run (#432): he does not stop his feet the moment he throws.
			_roll_throw_left_s -= delta
			_steer_roll(delta, ctx)
		else:
			velocity_yd = Vector2.ZERO
		return last_decision
	# Scrambling: follow the carrier potential field downfield.
	if last_decision == Decision.SCRAMBLE:
		# Still behind the line, he throws on the run to someone open (not on designed QB runs, #822).
		if not is_qb_run and _scramble_throw_target(delta, ctx, tuning) != &"":
			var rec := target_role
			_throw_from_scramble = true
			# He plants to throw: running on, he could cross the line mid windup.
			_rolling = false
			return _commit_throw(rec, ctx, tuning)
		if is_qb_run and drop_waypoint_index < drop_waypoints_yd.size():
			var wp := drop_waypoints_yd[drop_waypoint_index]
			var to_wp := (wp - position_yd).normalized() if position_yd.distance_to(wp) > 0.01 else Vector2(0.0, float(ctx.attack_dir))
			var pot := CarrierAI.compute_potential_direction(
				position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
			steer_direction((to_wp + pot * tuning.carrier_path_avoid_blend).normalized(),
				delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
			if position_yd.distance_to(wp) <= tuning.waypoint_arrival_yd:
				drop_waypoint_index += 1
				if drop_waypoint_index >= drop_waypoints_yd.size():
					drop_complete = true
			return last_decision
		var dir := CarrierAI.compute_potential_direction(
			position_yd, ctx.attack_dir, ctx.defender_positions, ctx.half_width_yd, tuning)
		steer_direction(dir, delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
		return last_decision

	# Run play: either pitch a designed toss (#384) or step toward the carrier and hand off.
	if handoff_role != &"" and ctx.offense_positions.has(handoff_role):
		if is_option_play:
			return _step_option(delta, ctx, tuning)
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
		handoff_wait_s -= delta
		# The back waits at the mesh point while the snap is still on its way (#739).
		if handoff_wait_s <= 0.0 and position_yd.distance_to(carrier_pos) <= tuning.handoff_distance_yd:
			last_decision = Decision.HANDOFF
			target_role = handoff_role
			velocity_yd = Vector2.ZERO
			return last_decision
		var meet := mesh_point_yd if has_mesh else carrier_pos
		steer_toward(meet, delta, tuning.handoff_distance_yd * tuning.handoff_approach_factor)
		return Decision.NONE

	# Designed QB run (QB Draw, #822): run the backward draw-fake waypoint first, then take off.
	if is_qb_run:
		if drop_waypoint_index == 0 and drop_waypoint_index < drop_waypoints_yd.size() \
				and (drop_waypoints_yd[0].y - position_yd.y) * float(ctx.attack_dir) < 0.0:
			if _step_drop(delta, tuning):
				return Decision.NONE
		return _commit_scramble()

	# No forward pass is allowed (a run play or a run try): the QB runs his
	# designed path, if he has one, then takes off with the ball.
	if ctx.passes_disabled:
		if _step_drop(delta, tuning):
			return Decision.NONE
		return _commit_scramble()

	# Pass/trick play: a quick look around the field first. A wide open receiver
	# gets the ball even mid drop, and a rusher closing in makes him get rid of it
	# before the hit lands in his windup.
	var quick := _quick_look(delta, ctx, tuning)
	if quick != &"":
		return _commit_throw(quick, ctx, tuning)
	if _miss_left_s > 0.0:
		_miss_left_s -= delta
		if _miss_left_s <= 0.0:
			_read_missed_open = false

	# Then check urgent pressure. One look at the current and
	# remaining reads, with the same read-accuracy roll as a normal read (GDD 07).
	if is_under_pressure(ctx, tuning):
		var hot_target := _find_open_remaining_read(ctx, tuning)
		if hot_target != &"" and _passes_read_check(ctx, tuning):
			return _commit_throw(hot_target, ctx, tuning)
		var blitzing := _pressure_rusher_count(ctx, tuning) >= 2
		if blitzing:
			# Against a blitz, get the ball out to a hot checkdown instead of rolling out (#432).
			var blitz_hot := _best_reachable_read(ctx, tuning, tuning.qb_checkdown_separation_yd, 0)
			if blitz_hot != &"" and _passes_read_check(ctx, tuning):
				return _commit_throw(blitz_hot, ctx, tuning)
		if not blitzing and not _roll_done and drop_complete:
			_try_start_rollout(ctx, tuning)
		if _rolling and _rollout_should_end(delta, ctx, tuning):
			_rolling = false
		if not _rolling:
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

	if _rolling and not is_under_pressure(ctx, tuning) and _rollout_should_end(delta, ctx, tuning):
		_rolling = false
	# A rollout keeps him reading: when he has looked at everyone he starts over.
	if _rolling and current_read_index >= read_order.size():
		current_read_index = 0
		_read_evaluated = false
		_read_missed_open = false
		read_timer_s = 0.0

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
			_miss_left_s = tuning.qb_look_interval_s
		# When defenders drop deep (All-Pro/Legend pocket awareness) and everyone is
		# blanketed after the first read, take the open running lane instead of waiting.
		if not _rolling and tuning.qb_pocket_move_share >= 0.7 and current_read_index >= 1 \
				and ctx.elapsed_s >= tuning.qb_min_pocket_time_s \
				and _best_reachable_read(ctx, tuning, tuning.qb_checkdown_separation_yd, current_read_index) == &"" \
				and has_scramble_lane(ctx, tuning):
			return _commit_scramble()
		read_timer_s += delta
		_step_pocket(delta, ctx, tuning)
		if read_timer_s >= tuning.qb_read_window_s:
			read_timer_s = 0.0
			current_read_index += 1
			_read_evaluated = false
			_read_missed_open = false
		return Decision.NONE

	# Exhausted all reads with nobody open and no pressure: take off running.
	# Throw-aways are for a QB under pressure with nowhere to go.
	return _commit_scramble()


## Option run (#477): run the edge path, then pitch or keep from what the edge defender
## does. A defender who crashes on the QB leaves the back free: pitch. One who widens
## to the back leaves the QB the lane: keep. No read by option_max_read_s, or at the
## end of the path, falls back to the nearer of the two. A read can be missed: it goes
## through the same accuracy roll as a pass read, and a miss takes the wrong choice.
func _step_option(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> Decision:
	option_time_s += delta
	var on_path := drop_waypoint_index < drop_waypoints_yd.size()
	if on_path:
		if steer_toward(drop_waypoints_yd[drop_waypoint_index], delta, tuning.waypoint_arrival_yd):
			drop_waypoint_index += 1
	else:
		velocity_yd = Vector2.ZERO
	var back_pos: Vector2 = ctx.offense_positions[handoff_role]
	var read := _option_read_defender(back_pos, ctx, tuning)
	var times_up := option_time_s >= tuning.option_max_read_s or drop_waypoint_index >= drop_waypoints_yd.size()
	var pitch := false
	if read != Vector2.INF:
		var d_qb := position_yd.distance_to(read)
		var d_back := back_pos.distance_to(read)
		if d_qb <= tuning.option_commit_yd and d_qb <= d_back:
			pitch = true
		elif d_back <= tuning.option_commit_yd and d_back < d_qb:
			pitch = false
		elif times_up:
			pitch = d_qb <= d_back
		else:
			return Decision.NONE
	elif not times_up:
		return Decision.NONE
	if not _passes_read_check(ctx, tuning):
		pitch = not pitch
	if pitch:
		last_decision = Decision.TOSS
		target_role = handoff_role
		velocity_yd = Vector2.ZERO
		return last_decision
	return _commit_scramble()


## The defender the QB reads: on the pitch side of him, not behind him, within the read
## radius, and nearest the spot between him and the back. Vector2.INF when there is none.
func _option_read_defender(back_pos: Vector2, ctx: OffenseContext, tuning: OffenseAITuning) -> Vector2:
	var mid := position_yd.lerp(back_pos, 0.5)
	var best := Vector2.INF
	var best_d := INF
	for d: Vector2 in ctx.defender_positions:
		if position_yd.distance_to(d) > tuning.option_read_radius_yd:
			continue
		if (d.x - position_yd.x) * option_side < 0.0:
			continue
		# A defender well behind the QB cannot be part of the read; the back's own depth counts.
		if (d.y - position_yd.y) * float(ctx.attack_dir) < -(tuning.option_pitch_depth_yd + 1.0):
			continue
		var dist := mid.distance_to(d)
		if dist < best_d:
			best_d = dist
			best = d
	return best


## Pocket presence (#432): between reads he slides off a close rusher, steps up into a
## clean pocket and drifts toward his read, never past the line. With the move share at 0
## he stands still, as he always did. While rolling out he runs the rollout instead.
func _step_pocket(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> void:
	if _rolling:
		_roll_time_s += delta
		_steer_roll(delta, ctx)
		return
	var share := tuning.qb_pocket_move_share
	if share <= 0.0:
		velocity_yd = Vector2.ZERO
		return
	var depth := _depth_behind_line(ctx)
	var rusher := _nearest_defender(ctx)
	var sideways := 0.0
	var forward := 0.0
	if rusher != Vector2.INF and position_yd.distance_to(rusher) <= tuning.qb_pocket_slide_radius_yd:
		sideways = -signf(rusher.x - position_yd.x) if not is_equal_approx(rusher.x, position_yd.x) else 1.0
		# Sliding away from a rusher who is in front of him also gives ground.
		forward = 0.0
	elif depth - tuning.qb_pocket_step_up_yd >= tuning.qb_pocket_min_depth_yd:
		forward = float(ctx.attack_dir)
	var drift := 0.0
	if current_read_index < read_order.size() and ctx.offense_positions.has(read_order[current_read_index]):
		drift = signf(ctx.offense_positions[read_order[current_read_index]].x - position_yd.x)
	var dir := Vector2(sideways * (1.0 - tuning.qb_pocket_drift_share) + drift * tuning.qb_pocket_drift_share,
			forward)
	if dir.length_squared() < 1e-4:
		velocity_yd = Vector2.ZERO
		return
	var before := position_yd
	var saved_speed := speed_yd_s
	speed_yd_s = saved_speed * share
	steer_direction(dir, delta, ctx.half_width_yd, ctx.field_length_yd, ctx.end_zone_depth_yd)
	speed_yd_s = saved_speed
	# Never leave the pocket depth: past the line he is a runner, not a passer.
	if _depth_behind_line(ctx) < tuning.qb_pocket_min_depth_yd and _depth_behind_line(ctx) < depth:
		position_yd = before
		velocity_yd = Vector2.ZERO


## Counts defenders threatening the pocket within 1.5x the pressure radius.
func _pressure_rusher_count(ctx: OffenseContext, tuning: OffenseAITuning) -> int:
	var radius := tuning.qb_pressure_radius_yd * 1.5
	var count := 0
	for d: Vector2 in ctx.defender_positions:
		if position_yd.distance_to(d) <= radius:
			count += 1
	return count


## Starts a rollout on the first pressure of the play, if the dice, the lane and the depth allow.
func _try_start_rollout(ctx: OffenseContext, tuning: OffenseAITuning) -> void:
	_roll_done = true
	if _pressure_rusher_count(ctx, tuning) >= 2:
		return
	if tuning.qb_rollout_chance <= 0.0 or ctx.rng == null or ctx.rng.randf() >= tuning.qb_rollout_chance:
		return
	if _depth_behind_line(ctx) < tuning.qb_rollout_min_depth_yd:
		return
	var rusher := _nearest_defender(ctx)
	var side := 1.0
	if rusher != Vector2.INF and not is_equal_approx(rusher.x, position_yd.x):
		side = -signf(rusher.x - position_yd.x)
	elif position_yd.x > 0.0:
		side = -1.0
	var lane := position_yd + Vector2(side * tuning.qb_rollout_lane_yd, 0.0)
	if absf(lane.x) > ctx.half_width_yd - 1.0 \
			or ctx.nearest_defender_distance(lane) < tuning.qb_rollout_lane_yd * 0.5:
		return
	_roll_dir = side
	_roll_time_s = 0.0
	_rolling = true


func _rollout_should_end(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> bool:
	return _roll_time_s + delta >= tuning.qb_rollout_max_s \
			or _depth_behind_line(ctx) < tuning.qb_rollout_min_depth_yd \
			or absf(position_yd.x) >= ctx.half_width_yd - 1.0


## Sideways and a little upfield, behind the line.
func _steer_roll(delta: float, ctx: OffenseContext) -> void:
	steer_direction(Vector2(_roll_dir, float(ctx.attack_dir) * 0.25), delta, ctx.half_width_yd,
			ctx.field_length_yd, ctx.end_zone_depth_yd)


## Yards behind the line of scrimmage (positive while a passer).
func _depth_behind_line(ctx: OffenseContext) -> float:
	return (ctx.los_yd - position_yd.y) * float(ctx.attack_dir)


func _nearest_defender(ctx: OffenseContext) -> Vector2:
	var best := Vector2.INF
	var best_d := INF
	for d: Vector2 in ctx.defender_positions:
		var dist := position_yd.distance_to(d)
		if dist < best_d:
			best_d = dist
			best = d
	return best


## One step along the dropback waypoints. True while there is still drop to run.
func _step_drop(delta: float, tuning: OffenseAITuning) -> bool:
	if drop_complete or drop_waypoint_index >= drop_waypoints_yd.size():
		return false
	# A stepped drop (#439) lands on its depth; the default radius would cut a short drop.
	var arrival := DROP_ARRIVAL_YD if drop_steps > 0 else tuning.waypoint_arrival_yd
	var saved_speed := speed_yd_s
	if drop_speed_yd_s > 0.0:
		speed_yd_s = drop_speed_yd_s
	var arrived := steer_toward(drop_waypoints_yd[drop_waypoint_index], delta, arrival)
	speed_yd_s = saved_speed
	if arrived:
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


## One look around the field (quick release), at most every qb_look_interval_s once
## qb_first_look_s has passed: a rusher inside qb_hot_pressure_radius_yd sends the ball
## to the best reachable read with checkdown room, else any read with
## qb_wide_open_separation_yd of room gets it. A look rolls the read accuracy once.
## Returns the receiver to throw to, or &"".
func _quick_look(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> StringName:
	if tuning.qb_wide_open_separation_yd <= 0.0 and tuning.qb_hot_pressure_radius_yd <= 0.0:
		return &""
	if read_order.is_empty() or ctx.elapsed_s < tuning.qb_first_look_s or not _look_ready(delta, tuning):
		return &""
	var target: StringName = &""
	if tuning.qb_hot_pressure_radius_yd > 0.0 \
			and ctx.nearest_defender_distance(position_yd) <= tuning.qb_hot_pressure_radius_yd:
		target = _best_reachable_read(ctx, tuning, tuning.qb_checkdown_separation_yd, 0, true)
	if target == &"" and tuning.qb_wide_open_separation_yd > 0.0:
		target = _best_reachable_read(ctx, tuning, tuning.qb_wide_open_separation_yd, 0, true)
	if target == &"" or not _passes_read_check(ctx, tuning):
		return &""
	return target


## A scrambling QB behind the line looks for a read with
## qb_scramble_throw_separation_yd of room every qb_look_interval_s. Sets target_role
## and returns it, or returns &"".
func _scramble_throw_target(delta: float, ctx: OffenseContext, tuning: OffenseAITuning) -> StringName:
	if tuning.qb_scramble_throw_separation_yd <= 0.0 or ctx.passes_disabled or read_order.is_empty() \
			or not ctx.is_behind_line(position_yd) or not _look_ready(delta, tuning):
		return &""
	var target := _best_reachable_read(ctx, tuning, tuning.qb_scramble_throw_separation_yd, 0, true)
	if target == &"" or not _passes_read_check(ctx, tuning):
		return &""
	target_role = target
	return target


## True when a look is due; counts down to the next one.
func _look_ready(delta: float, tuning: OffenseAITuning) -> bool:
	_look_left_s -= delta
	if _look_left_s > 0.0:
		return false
	_look_left_s = tuning.qb_look_interval_s
	return true


func _commit_throw(rec_role: StringName, ctx: OffenseContext, tuning: OffenseAITuning) -> Decision:
	last_decision = Decision.THROW
	target_role = rec_role
	throw_is_lob = wants_lob(rec_role, ctx, tuning)
	if _rolling:
		_roll_throw_left_s = tuning.qb_read_window_s
	else:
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
## With at_catch the room also counts at the spot the throw leads him to, so a
## receiver running into a defender's zone is not "open" (quick release).
func _best_reachable_read(ctx: OffenseContext, tuning: OffenseAITuning, min_separation_yd: float,
		from_index: int, at_catch := false) -> StringName:
	var best: StringName = &""
	var best_gap := -INF
	for i in range(from_index, read_order.size()):
		var rec_role := read_order[i]
		if not ctx.offense_positions.has(rec_role) or not ctx.is_behind_line(position_yd):
			continue
		var gap := ctx.nearest_defender_distance(ctx.offense_positions[rec_role])
		if gap < min_separation_yd or gap <= best_gap:
			continue
		var sol := ctx.solve_throw(position_yd, rec_role, wants_lob(rec_role, ctx, tuning))
		if not sol.valid:
			continue
		if at_catch:
			var m := ArenaData.YARDS_TO_METERS
			gap = minf(gap, ctx.nearest_defender_distance(Vector2(sol.target.x / m, sol.target.z / m)))
			if gap < min_separation_yd or gap <= best_gap:
				continue
		best = rec_role
		best_gap = gap
	return best
