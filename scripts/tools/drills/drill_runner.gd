# Runs one drill rep on the real field (issue #616). Builds a fresh field from
# an ArenaData, spawns the drill's bodies with human_controlled = false, feeds
# them the drill's command timeline one physics frame at a time, samples body 0
# through TelemetrySampler every frame, and measures the result.
#
# Everything happens inside real physics frames (_physics_process), never in a
# loop that calls body.physics_step() by hand: move_and_slide() uses the
# engine's own frame step. Run the scene with --fixed-fps 60 so every frame is
# exactly 1/60 s and the numbers do not depend on machine speed.
#
# This node is a child of the body parents, so on each frame it runs first:
# it reads the state left by the previous frame's step, then sets this frame's
# commands, then the bodies step.
class_name DrillRunner
extends Node

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FIELD_SCENE := preload("res://scenes/match/field.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const EventsBus := preload("res://scripts/autoload/events.gd")
## Frames the bodies stand still on the turf before frame 0, so they are on the
## floor and the match is live when the timeline starts.
const SETTLE_FRAMES := 5
## Spawn height above the turf, as the dev sandbox does.
const SPAWN_LIFT_M := 0.1
## The lob aim keeps this much clearance from every wall, as the wall-catch
## demo does.
const AIM_WALL_MARGIN_M := 0.6

signal finished(result: Dictionary)

var _world: Node3D
var _events: EventsBus
var _tackle: Tackle
var _ball: Ball
var _bodies: Array[PlayerController] = []
var _def: DrillDefinition
var _trace: DrillTrace
var _sampler := TelemetrySampler.new()
var _running := false
var _settle_left := 0
var _frame := 0
var _next_command := 0
var _static_commands: Array[DrillCommand] = []
var _repeaters: Array[DrillCommand] = []
var _dynamic: Array[DrillCommand] = []
var _dynamic_fired: Array[bool] = []
## [command, frame] pairs: a one-shot button command is released next frame.
var _releases: Array = []
var _wall_x := 0.0
## Half the field's width/length minus the aim margin, for the lob aim clamp.
var _half_width_m := 0.0
var _half_length_m := 0.0
var _wall_run_start := -1
var _contact_run_frame := -1
var _lob_thrown := false
var _move_seen := false
var _idle_frames := 0
var _lead_angle := 0.0
var _defense_tuning: DefenseAITuning
## Frames of quiet after a move finishes before an end_when_move_finished drill ends.
const MOVE_END_FRAMES := 10


## Runs one rep. Awaitable: `var result = await runner.run(...)`. The result is
## {metrics: {name: value}, frames: int, ended: String, trace: DrillTrace}.
## `ended` is "max_frames", "stopped" or "error".
func run(def: DrillDefinition, arena: ArenaData, preset: DrillRatingPreset,
		seed_value: int) -> Dictionary:
	_def = def
	_trace = DrillTrace.new()
	_build_world(arena, preset, seed_value)
	_settle_left = SETTLE_FRAMES
	_frame = 0
	_next_command = 0
	_sort_commands()
	_wall_run_start = -1
	_contact_run_frame = -1
	_lob_thrown = false
	_move_seen = false
	_idle_frames = 0
	_lead_angle = 0.0
	_releases.clear()
	_running = true
	var result: Dictionary = await finished
	_teardown()
	return result


func _build_world(arena: ArenaData, preset: DrillRatingPreset, seed_value: int) -> void:
	seed(seed_value)
	_world = Node3D.new()
	_world.name = "DrillWorld"
	add_child(_world)
	var field := FIELD_SCENE.instantiate()
	field.arena = arena
	field.dressing_enabled = false
	field.props_enabled = false
	_world.add_child(field)
	_events = EventsBus.new()
	_events.name = "DrillEvents"
	_world.add_child(_events)
	_tackle = Tackle.new()
	_tackle.name = "DrillTackle"
	_tackle.events = _events
	_tackle.rng.seed = seed_value
	_tackle.fumble_rng.seed = seed_value
	# Drills record the contact outcome of one call, so a wrap lands at once.
	_tackle.grab_enabled = false
	_world.add_child(_tackle)
	_bodies.clear()
	_wall_x = arena.total_width_m() / 2.0
	_half_width_m = _wall_x - AIM_WALL_MARGIN_M
	_half_length_m = arena.total_length_m() / 2.0 - AIM_WALL_MARGIN_M
	if _defense_tuning == null:
		_defense_tuning = load("res://data/difficulty/defense_ai_default.tres") as DefenseAITuning
	for spec in _def.bodies:
		var body := PLAYER_SCENE.instantiate() as PlayerController
		body.human_controlled = false
		body.carrier_moves_need_ball = spec.chase_target >= 0
		body.is_pursuing = spec.chase_target >= 0
		body.events = _events
		body.tackle = _tackle
		if preset != null:
			var data := PlayerData.new()
			preset.apply_to(data)
			body.player_data = data
		_world.add_child(body)
		var start := spec.start
		if spec.anchor_right_wall:
			start.x = _wall_x - spec.start.x
		body.global_position = start + Vector3(0.0, SPAWN_LIFT_M, 0.0)
		body.rotation.y = deg_to_rad(spec.facing_deg)
		_bodies.append(body)
	# Wall catch (#669): a ball the runner throws on the lob frame. Body 0 is
	# the receiver, body 1 the passer holding the ball until then. The capsule
	# scene spawns without a catcher, so each body gets a real same-team one,
	# the way the wall-catch demo's Receiver carries one.
	if _def.lob_frame >= 0:
		for body in _bodies:
			var catcher := BallCatcher.new()
			catcher.name = "Catcher"
			catcher.team = 0
			body.rating_mapping.apply_to_catcher(catcher, body.player_data)
			body.add_child(catcher)
		_ball = BALL_SCENE.instantiate() as Ball
		_ball.name = "DrillBall"
		_ball.events = _events
		_ball.rng.seed = seed_value
		_ball.team = 0
		if _def.ball_tuning != null:
			_ball.tuning = _def.ball_tuning
		_world.add_child(_ball)
		_bodies[0].incoming_ball = _ball
		_bodies[0].wall_catch_started.connect(_on_wall_catch_started)
		_ball.wall_caught.connect(_on_wall_caught)
		_ball.give_to(_bodies[1])
	_events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


## Wall catch drill: on the lob frame, solve an overhead lob to body 0's
## predicted spot the way the wall-catch demo does, and launch it IN_FLIGHT
## through the public Ball hook (#669).
func _throw_lob() -> void:
	if _ball == null or _lob_thrown or _frame < _def.lob_frame:
		return
	_lob_thrown = true
	var receiver := _bodies[0]
	var passer := _bodies[1]
	# Lead the receiver at the speed he is running right now, so the ball meets
	# him wherever the preset's acceleration has got him to.
	var run := Vector3(receiver.velocity.x, 0.0, receiver.velocity.z)
	var from := passer.global_position + Vector3.UP * _ball.tuning.release_height_m
	var g := _ball.pass_tuning.ball_gravity()
	var s: PassSolution = null
	var lead := 1.0
	for i in 4:
		var aim := receiver.global_position + run * lead
		aim.x = clampf(aim.x, -_half_width_m, _half_width_m)
		aim.z = clampf(aim.z, -_half_length_m, _half_length_m)
		aim.y = _def.lob_height_m
		s = PassSolver.solve_lob(from, aim, _ball.pass_tuning.lob_speed, g,
				_ball.pass_tuning.lob_min_apex_m)
		if s.valid:
			lead = s.flight_time
	if s == null or not s.valid:
		push_warning("DrillRunner: no lob solution for %s" % _def.id)
		return
	_ball.launch_solved_pass(from, s.velocity, g, s.flight_time)


func _on_wall_catch_started(_wall_normal: Vector3) -> void:
	# Overwritten per leap, so with re-leaps the window runs from the leap the
	# catch came from. The entry is the state sampled at the start of the frame
	# the signal fired in, like contact_frame.
	if _trace != null:
		_trace.leap_frame = _trace.size() - 1


func _on_wall_caught(catcher: BallCatcher) -> void:
	if _trace == null or _bodies.is_empty() or catcher == null:
		return
	var body := catcher.get_parent() as PlayerController
	if body == _bodies[0] and _trace.caught_frame < 0:
		_trace.caught_frame = _trace.size() - 1


func _teardown() -> void:
	_bodies.clear()
	_ball = null
	if _world != null:
		remove_child(_world)
		_world.free()
		_world = null


func _physics_process(_delta: float) -> void:
	if not _running:
		return
	if _settle_left > 0:
		_settle_left -= 1
		return
	# State after the previous frame's step.
	_sampler.sample(_bodies[0], null, _tackle)
	_trace.add(_sampler)
	if _bodies.size() > 1:
		_trace.other_positions.append(_bodies[1].global_position)
	if _wall_run_start < 0 and _sampler.wall_state == WallMoves.State.WALL_RUN:
		_wall_run_start = _frame
	_track_move_end()
	var why := _end_reason()
	if why != "":
		_running = false
		finished.emit.call_deferred(_result(why))
		return
	_chase()
	_check_contact()
	_throw_lob()
	_apply_commands()
	_frame += 1


func _track_move_end() -> void:
	var active := _sampler.move_state != CarrierMoves.State.NONE \
			or _sampler.wall_state != WallMoves.State.NONE or _sampler.dive_recover_s > 0.0
	if active:
		_move_seen = true
		_idle_frames = 0
	elif _move_seen:
		_idle_frames = _idle_frames + 1 if _sampler.on_floor else 0


func _sort_commands() -> void:
	_static_commands.clear()
	_repeaters.clear()
	_dynamic.clear()
	_dynamic_fired.clear()
	for c in _def.commands:
		if c.from_wall_run_start or c.when_wall_within_m > 0.0:
			_dynamic.append(c)
			_dynamic_fired.append(false)
		elif c.repeat_every > 0:
			_repeaters.append(c)
		else:
			_static_commands.append(c)


## Bodies with a chase target run at it with turbo held, the way the dev
## sandbox's charging tackler does. With chase_lead they aim at the pursuit
## intercept point (the CPU defender's math, read only).
func _chase() -> void:
	for i in _def.bodies.size():
		var spec := _def.bodies[i]
		if spec.chase_target < 0 or spec.chase_target >= _bodies.size():
			continue
		var me := _bodies[i]
		var quarry := _bodies[spec.chase_target]
		var from := Vector2(me.global_position.x, me.global_position.z)
		var at := Vector2(quarry.global_position.x, quarry.global_position.z)
		var aim := at
		if spec.chase_lead and _defense_tuning != null:
			var tun := me.movement.tuning
			var speed := tun.top_speed_mps * tun.turbo_multiplier * me.movement.role_speed_cap
			var vel := Vector2(quarry.velocity.x, quarry.velocity.z)
			aim = Pursuit.intercept_point(from, speed, at, vel,
					_defense_tuning.pursuit_angle_quality, _defense_tuning.pursuit_lookahead_max_s)
			if (aim - from).length() > 0.001 and (at - from).length() > 0.001:
				_lead_angle = maxf(_lead_angle, absf(rad_to_deg((at - from).angle_to(aim - from))))
		var dir := aim - from
		if dir.length() < 0.001:
			me.move_command = Vector3.ZERO
		else:
			dir = dir.normalized()
			me.move_command = Vector3(dir.x, 0.0, dir.y)
		me.turbo_command = true


## Tackle drills: once body 1 is within range of body 0, call the tackle once
## and note what happened. A negative attempt only notes the moment (pursuit).
func _check_contact() -> void:
	if _def.tackle_range_m <= 0.0 or _contact_run_frame >= 0 or _bodies.size() < 2:
		return
	var carrier := _bodies[0]
	var tackler := _bodies[1]
	var gap := Vector2(carrier.global_position.x - tackler.global_position.x,
			carrier.global_position.z - tackler.global_position.z)
	if gap.length() > _def.tackle_range_m:
		return
	_contact_run_frame = _frame
	_trace.contact_frame = _trace.size() - 1
	var rel := Vector2(tackler.velocity.x - carrier.velocity.x, tackler.velocity.z - carrier.velocity.z)
	var closing := maxf(rel.dot(gap.normalized()), 0.0) if gap.length() > 0.0001 else 0.0
	_trace.contact = {
		&"closing_speed": closing,
		&"angle_deg": ContactEvent.approach_angle_deg(tackler, carrier),
		&"tier": -1,
		&"outcome": -1,
		&"lead_angle_deg": _lead_angle,
	}
	if _def.tackle_attempt < 0:
		return
	var seen: Array = []
	var on_contact := func(e: ContactEvent) -> void: seen.append(e)
	_tackle.contact_made.connect(on_contact)
	# Contest inputs from the bodies' ratings at their current speeds (#670
	# cleanup): the preset's tackle ratings sit on PlayerData and flow through
	# the rating mapping, instead of fixed participant numbers.
	var c_part := _participant_of(carrier)
	var t_part := _participant_of(tackler)
	var outcome := _tackle.attempt_tackle(carrier, c_part, tackler, t_part,
			_def.tackle_attempt as Tackle.Attempt, 0)
	_tackle.contact_made.disconnect(on_contact)
	_trace.contact[&"outcome"] = int(outcome)
	if not seen.is_empty():
		var e: ContactEvent = seen[0]
		_trace.contact[&"tier"] = e.tier
		# closing_speed and angle are this runner's own measurement just before
		# the call. The event's tier comes from Tackle's own contact snapshot,
		# taken before the paired slide equalizes the velocities (#669).


## The tackle contest inputs of one body: its ratings at its current speed.
func _participant_of(body: PlayerController) -> TackleParticipant:
	return body.rating_mapping.tackle_participant_for(body.player_data,
			body.movement.get_speed())


func _end_reason() -> String:
	if _frame >= _def.max_frames:
		return "max_frames"
	if _def.end_when_stopped and _frame > _last_command_frame() \
			and _sampler.speed < DrillMeasure.STOPPED_MPS:
		return "stopped"
	if _def.end_when_move_finished and _idle_frames >= MOVE_END_FRAMES:
		return "move_finished"
	if _contact_run_frame >= 0 and _frame >= _contact_run_frame + _def.frames_after_contact:
		return "contact"
	# Wall catch (#669): a rep succeeds only after Ball.wall_caught fired for
	# the receiver and the receiver landed (leap over, back on the turf).
	if _def.end_when_wall_caught and _trace.caught_frame >= 0 and _frame > _trace.caught_frame \
			and _sampler.on_floor and _sampler.wall_state != WallMoves.State.WALL_CATCH:
		return "wall_caught"
	return ""


func _last_command_frame() -> int:
	return _static_commands[_static_commands.size() - 1].frame if not _static_commands.is_empty() else 0


func _apply_commands() -> void:
	while _next_command < _static_commands.size() and _static_commands[_next_command].frame <= _frame:
		_apply(_static_commands[_next_command])
		_next_command += 1
	for c in _repeaters:
		if _frame < c.frame or _frame > c.repeat_until:
			continue
		if _frame < c.repeat_until and (_frame - c.frame) % c.repeat_every == 0:
			_apply(c)
		else:
			_apply(c, 0.0)
	for i in _dynamic.size():
		if _dynamic_fired[i] or not _dynamic_ready(_dynamic[i]):
			continue
		_dynamic_fired[i] = true
		_apply(_dynamic[i])
		_releases.append([_dynamic[i], _frame + 1])
	var keep: Array = []
	for r in _releases:
		if r[1] <= _frame:
			_apply(r[0], 0.0)
		else:
			keep.append(r)
	_releases = keep


func _dynamic_ready(c: DrillCommand) -> bool:
	if c.from_wall_run_start:
		return _wall_run_start >= 0 and _frame >= _wall_run_start + c.frame
	return _frame >= c.frame and _wall_x - _bodies[c.body].global_position.x <= c.when_wall_within_m


func _apply(c: DrillCommand, value: float = NAN) -> void:
	var body := _bodies[c.body]
	var v := c.value if is_nan(value) else value
	var pressed := v > 0.5
	match c.command:
		&"move":
			# Strength 0 is a released stick; otherwise value is the heading in
			# degrees about the up axis, 0 downfield (+z).
			if c.strength <= 0.0:
				body.move_command = Vector3.ZERO
			else:
				var a := deg_to_rad(c.value)
				body.move_command = Vector3(sin(a), 0.0, cos(a)) * c.strength
		&"turbo":
			body.turbo_command = pressed
		&"juke":
			body.juke_command = int(v)
		&"spin":
			body.spin_command = pressed
		&"stiff_arm":
			body.stiff_arm_command = pressed
		&"dive":
			body.dive_command = pressed
		&"jump":
			body.jump_command = pressed


func _result(ended: String) -> Dictionary:
	_trace.lead_angle_deg = _lead_angle
	var ok := ended != "max_frames" or not (_def.end_when_stopped or _def.end_when_move_finished \
			or _def.tackle_range_m > 0.0 or _def.end_when_wall_caught)
	return {
		"metrics": DrillMeasure.measure(_def.id, _trace, _def),
		"frames": _frame,
		"ended": ended if ok else "error",
		"trace": _trace,
	}
