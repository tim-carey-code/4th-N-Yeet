# Tests for the offense AI on the live Ball and match flow (issue #72):
# AIOffenseDriver + LiveBallPort with a real Ball, PlayerControllers with
# BallCatchers, a test Events bus and the MatchStateMachine. Also the lateral
# decision that moved out of Ball into scripts/ai (CarrierDecision).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const ARENA := "res://data/arenas/capsule_7v7.tres"
const SLANT_FLAT := "res://data/plays/offense/slant_flat.tres"
const INSIDE_ZONE := "res://data/plays/offense/inside_zone.tres"
const OFFENSE := 0
const DEFENSE := 1
const STEP := 1.0 / 60.0
const LOS := 25.0

var _bus: Node
var _msm: MatchStateMachine
var _ball: Ball
var _driver: AIOffenseDriver
var _arena: ArenaData
var _nodes: Array[Node] = []
var _players: Dictionary[StringName, PlayerController] = {}
var _log: Array = []
var _whistles := 0


func before_test() -> void:
	# Bodies are stepped by hand, and CharacterBody3D.move_and_slide moves them by
	# the real frame time when it is called outside a physics frame. Resume inside
	# one, so every step is exactly STEP and the play is the same on every machine.
	await get_tree().physics_frame
	_log.clear()
	_players.clear()
	_whistles = 0
	_arena = load(ARENA)
	_bus = EventsScript.new()
	_bus.match_play_ended.connect(func() -> void: _whistles += 1)
	_msm = MatchStateMachine.new()
	_msm.events = _bus
	add_child(_msm)
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.rng.seed = 1
	_ball.tuning = _ball.tuning.duplicate()
	_ball.lateral_tuning = _ball.lateral_tuning.duplicate()
	_ball.human_team = -1
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	for sig in ["caught", "incomplete", "intercepted", "lateraled", "lateral_caught"]:
		_ball.connect(sig, func(a: Variant = null, b: Variant = null) -> void: _log.append([sig, a, b]))


func after_test() -> void:
	for n in [_driver] + _nodes + [_ball, _msm]:
		if n != null and is_instance_valid(n) and n.get_parent() != null:
			n.get_parent().remove_child(n)
			n.free()
	_driver = null
	_nodes.clear()
	_bus.free()


func _events(kind: String) -> Array:
	return _log.filter(func(e: Array) -> bool: return e[0] == kind)


## A body with a BallCatcher at a field spot (yards).
func _player(team: int, at_yd: Vector2, catching := 50) -> PlayerController:
	var p := PlayerController.new()
	p.tuning = (PlayerController.DEFAULT_TUNING as MovementTuning).duplicate()
	p.tuning.gravity_mps2 = 0.0
	p.events = _bus
	p.human_controlled = false
	var c := BallCatcher.new()
	c.team = team
	c.catching = catching
	p.add_child(c)
	add_child(p)
	p.set_physics_process(false)
	# Nothing here relies on physics collisions: every body is stepped by hand,
	# and move_and_slide's depenetration against teammates (the slot receiver
	# stands under a metre from WR1) only sees transforms synced on real physics
	# ticks, so the runs are repeatable with collisions off.
	p.collision_layer = 0
	p.collision_mask = 0
	p.global_position = LiveBallPort.yd_to_world(at_yd, _arena)
	_nodes.append(p)
	return p


## The offense for a play, lined up at the line of scrimmage, driven by the AI.
func _offense(play_path: String, catching := 50, tuning_edit := Callable()) -> Play:
	var play: Play = load(play_path)
	for slot: FormationSlot in play.formation.slots:
		_players[slot.role] = _player(OFFENSE, Formation.to_field(slot.offset_yd, LOS, 1, 0.0), catching)
	var t: OffenseAITuning = (load("res://data/difficulty/offense_ai_default.tres") as OffenseAITuning).duplicate()
	t.qb_read_accuracy = 1.0
	if tuning_edit.is_valid():
		tuning_edit.call(t)
	_driver = AIOffenseDriver.new()
	_driver.events = _bus
	add_child(_driver)
	_driver.set_physics_process(false)
	assert_bool(_driver.setup(play, _arena, t, _ball, _players, OFFENSE, LOS, 1)).is_true()
	return play


## PLAY_CALL -> PRE_SNAP -> LIVE through the real state machine.
func _snap() -> void:
	_msm.start_match()
	_msm.lock_play_calls()
	_msm.snap_ball()


## Steps the live play until the match leaves LIVE or frames run out.
func _run(frames: int, until := Callable()) -> void:
	for i in frames:
		if _msm.get_phase() != MatchStateMachine.Phase.LIVE:
			return
		_driver.step(STEP)
		for role: StringName in _players:
			_players[role].physics_step(STEP)
		_ball.advance(STEP)
		if until.is_valid() and until.call():
			# Let the AI read what the ball just did.
			_driver.step(STEP)
			return


# --- The driver readies the match and moves real bodies ---

func test_pre_snap_readies_the_ball_and_live_play_moves_the_bodies() -> void:
	_offense(SLANT_FLAT)
	_snap()
	assert_object(_driver.coordinator).is_not_null()
	assert_object(_ball.holder).is_same(_players[&"QB"])
	assert_int(_ball.team).is_equal(OFFENSE)
	# Receiver buttons became the Ball's pass slots.
	for slot: FormationSlot in (load(SLANT_FLAT) as Play).formation.slots:
		if slot.receiver_button > 0:
			assert_object(_ball.receivers_by_slot[slot.receiver_button - 1].get_parent()).is_same(_players[slot.role])
	var start := _players[&"WR1"].global_position
	_run(60)
	assert_float(_players[&"WR1"].global_position.distance_to(start)).is_greater(1.0)
	# The brains follow the real bodies.
	var wr1 := _driver.coordinator.brains[&"WR1"]
	assert_vector(wr1.position_yd).is_equal_approx(
		LiveBallPort.world_to_yd(_players[&"WR1"].global_position, _arena), Vector2(0.6, 0.6))


func test_yards_and_world_meters_round_trip() -> void:
	for p in [Vector2(0, 0), Vector2(5, 40), Vector2(-12, 73.5)]:
		assert_vector(LiveBallPort.world_to_yd(LiveBallPort.yd_to_world(p, _arena), _arena)).is_equal_approx(p, Vector2(0.0001, 0.0001))
	# The home goal line (yard 0) is the -Z end; yard +x (a team's right attacking +Z) is world -X.
	assert_float(LiveBallPort.yd_to_world(Vector2(0, 0), _arena).z).is_less(0.0)
	assert_float(LiveBallPort.yd_to_world(Vector2(3, 40), _arena).x).is_less(0.0)


# --- Passes through the real Ball ---

func test_ai_pass_is_thrown_through_the_ball_and_caught() -> void:
	_ball.tuning.catch_base = 1.0
	_offense(SLANT_FLAT, 100)
	_snap()
	_run(400, func() -> bool: return not _events("caught").is_empty())
	assert_int(_events("caught").size()).is_equal(1)
	var catcher: BallCatcher = _events("caught")[0][1]
	assert_int(catcher.team).is_equal(OFFENSE)
	assert_int(_driver.coordinator.status).is_equal(OffenseCoordinator.PlayStatus.PASS_CAUGHT)
	# The carrier is whoever holds the real ball.
	assert_object(_players[_driver.coordinator.ball_carrier_role]).is_same(catcher.get_parent())
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func test_dropped_ai_pass_is_incomplete_and_ends_the_play() -> void:
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_rating_weight = 0.0
	_ball.tuning.clean_catch_radius_m = 0.0  # no sure hands: this one must drop
	_offense(SLANT_FLAT, 0)
	_snap()
	_run(400)
	assert_int(_events("incomplete").size()).is_equal(1)
	assert_int(_whistles).is_equal(1)
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.WHISTLE)
	# The drop wins over the whistle that follows it, and everyone stops.
	assert_int(_driver.coordinator.status).is_equal(OffenseCoordinator.PlayStatus.INCOMPLETE)
	for role: StringName in _players:
		assert_vector(_players[role].move_command).is_equal(Vector3.ZERO)


func test_ai_pass_is_intercepted_by_a_defender_on_the_spot() -> void:
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_rating_weight = 0.0
	_ball.tuning.interception_base = 1.0
	_offense(SLANT_FLAT, 0)
	_snap()
	# Put a defender on whoever the ball is thrown to.
	var defender := _player(DEFENSE, Vector2(0, 60), 100)
	_ball.thrown.connect(func(r: BallCatcher, _lob: bool) -> void:
		defender.global_position = r.global_position)
	_run(400, func() -> bool:
		if _ball.state == Ball.State.IN_FLIGHT:
			var r: BallCatcher = _ball.receivers_by_slot.filter(func(c: BallCatcher) -> bool:
				return c != null and c.get_parent().get_instance_id() == _players[_driver.coordinator.ball_target_role].get_instance_id())[0]
			defender.global_position = r.global_position
		return not _events("intercepted").is_empty())
	assert_int(_events("intercepted").size()).is_equal(1)
	assert_int(_driver.coordinator.status).is_equal(OffenseCoordinator.PlayStatus.INTERCEPTED)


func test_live_ai_uses_the_current_holders_throw_power() -> void:
	_offense(SLANT_FLAT)
	var qb := _players[&"QB"]
	var data := PlayerData.new()
	data.throw_power = 55
	qb.set_player_data(data)
	_snap()
	var coord := _driver.coordinator
	_players[&"WR1"].global_position = qb.global_position + Vector3.BACK * 44.0
	coord.sync_positions({&"WR1": coord.qb.position_yd + Vector2(0, 44.0 / ArenaData.YARDS_TO_METERS)})
	assert_bool(coord._build_context([]).solve_throw(coord.qb.position_yd, &"WR1", true).valid).is_false()
	assert_bool(_driver.port.throw_to(&"WR1", true, coord._build_context([]))).is_false()
	data.throw_power = 95
	assert_bool(coord._build_context([]).solve_throw(coord.qb.position_yd, &"WR1", true).valid).is_true()
	assert_bool(_driver.port.throw_to(&"WR1", true, coord._build_context([]))).is_true()


func test_a_refused_throw_keeps_the_qb_reading() -> void:
	_offense(SLANT_FLAT, 50)
	_snap()
	var coord := _driver.coordinator
	var qb: QBAI = coord.qb
	# Past the line of scrimmage the Ball refuses every forward pass.
	_players[&"QB"].global_position = LiveBallPort.yd_to_world(Vector2(0, LOS + 3.0), _arena)
	coord.sync_positions({&"QB": Vector2(0, LOS + 3.0)})
	qb.target_role = &"WR1"
	qb.last_decision = QBAI.Decision.THROW
	coord._handle_qb_decision(qb, QBAI.Decision.THROW, coord._build_context([]))
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_object(_ball.holder).is_same(_players[&"QB"])
	assert_array(_events("caught") + _events("incomplete")).is_empty()
	# cancel_throw(): the QB is reading again and the play goes on.
	assert_int(qb.last_decision).is_not_equal(QBAI.Decision.THROW)
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.IN_PROGRESS)


func test_a_throw_away_whistles_after_everyone_has_stopped() -> void:
	_offense(SLANT_FLAT, 50)
	_snap()
	assert_bool(_ball.can_throw()).is_true()
	var coord := _driver.coordinator
	coord._handle_qb_decision(coord.qb, QBAI.Decision.THROW_AWAY, coord._build_context([]))
	# No whistle in the middle of the AI's step: it comes from the driver.
	assert_int(_whistles).is_equal(0)
	_driver.step(STEP)
	assert_int(_whistles).is_equal(1)
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.WHISTLE)
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.THROW_AWAY)
	for role: StringName in _players:
		assert_vector(_players[role].move_command).is_equal(Vector3.ZERO)


func test_a_live_ai_cannot_throw_away_after_retreating_behind_the_line() -> void:
	_offense(SLANT_FLAT, 50)
	_snap()
	var coord := _driver.coordinator
	var qb := _players[&"QB"]
	qb.global_position = LiveBallPort.yd_to_world(Vector2(0, LOS + 2.0), _arena)
	_ball.advance(STEP)
	qb.global_position = LiveBallPort.yd_to_world(Vector2(0, LOS - 2.0), _arena)
	var ctx := coord._build_context([])
	assert_bool(ctx.passes_disabled).is_true()
	coord.qb.last_decision = QBAI.Decision.THROW_AWAY
	coord._handle_qb_decision(coord.qb, QBAI.Decision.THROW_AWAY, ctx)
	_driver.port.flush_whistle()
	assert_int(_whistles).is_equal(0)
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.IN_PROGRESS)
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.NONE)


## Every offense body not on top of the returner runs at him (issue #229).
func _assert_chasing(returner: PlayerController) -> void:
	for role: StringName in _players:
		var body: PlayerController = _players[role]
		if body.human_controlled:
			continue
		var to := returner.global_position - body.global_position
		to.y = 0.0
		if to.length() > 1.0:
			assert_float(to.normalized().dot(body.move_command)).is_greater(0.5)


func test_after_an_interception_the_offense_chases_the_returner() -> void:
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_rating_weight = 0.0
	_ball.tuning.interception_base = 1.0
	_offense(SLANT_FLAT, 0)
	_snap()
	var defender := _player(DEFENSE, Vector2(0, 60), 100)
	_run(400, func() -> bool:
		if _ball.state == Ball.State.IN_FLIGHT:
			defender.global_position = _players[_driver.coordinator.ball_target_role].global_position
		return not _events("intercepted").is_empty())
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)
	_run(30)
	# The routes are over: nobody runs them, the old offense pursues (#229).
	_assert_chasing(defender)


func test_only_the_active_driver_takes_the_ball() -> void:
	_offense(SLANT_FLAT)
	# The other AI team's driver, set up last play, now on defense.
	var other := AIOffenseDriver.new()
	other.events = _bus
	add_child(other)
	other.set_physics_process(false)
	_nodes.append(other)
	var their: Dictionary[StringName, PlayerController] = {}
	var play: Play = load(SLANT_FLAT)
	for slot: FormationSlot in play.formation.slots:
		their[slot.role] = _player(DEFENSE, Formation.to_field(slot.offset_yd, LOS, -1, 0.0))
	assert_bool(other.setup(play, _arena, (load("res://data/difficulty/offense_ai_default.tres") as OffenseAITuning),
		_ball, their, DEFENSE, LOS, -1)).is_true()
	other.deactivate()
	_snap()
	assert_object(_ball.holder).is_same(_players[&"QB"])
	assert_int(_ball.team).is_equal(OFFENSE)
	assert_object(other.coordinator).is_null()


func test_the_humans_team_gets_routes_but_the_qb_is_left_to_the_human() -> void:
	_ball.human_team = OFFENSE
	_offense(SLANT_FLAT)
	var qb_body := _players[&"QB"]
	qb_body.human_controlled = true
	_players[&"WR1"].human_controlled = false
	assert_bool(_driver.active).is_true()
	assert_bool(_driver.human_team).is_true()
	_snap()
	# The match, not the driver, says who the human plays.
	assert_bool(qb_body.human_controlled).is_true()
	assert_bool(_driver.coordinator.qb.human).is_true()
	var start := qb_body.global_position
	_run(120)
	# The human QB drops back on the snap (#439) by the play's depth, and then stands
	# still: he never throws or runs on his own.
	var drop_m := QBDropTuning.new().depth_yd(3) * 0.9144
	assert_float(start.z - qb_body.global_position.z).is_equal_approx(drop_m, 0.8)
	# His receivers ran their routes. Checked before the extra frames below: a slant
	# crosses back over the line of scrimmage point by then.
	assert_float(_players[&"WR1"].global_position.distance_to(
			LiveBallPort.yd_to_world(Vector2(0, LOS), _arena))).is_greater(2.0)
	var after_drop := qb_body.global_position
	_run(60)
	assert_vector(qb_body.global_position).is_equal(after_drop)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_array(_events("caught") + _events("incomplete") + _events("intercepted")).is_empty()


func test_a_humans_throw_sends_the_receivers_after_it() -> void:
	_ball.human_team = OFFENSE
	_offense(SLANT_FLAT, 100)
	_players[&"QB"].human_controlled = true
	_snap()
	_run(20)
	var slot := _ball.receivers_by_slot.find(CarrierDecision._catcher_of(_players[&"WR1"]))
	assert_int(slot).is_greater_equal(0)
	assert_bool(_ball.throw_to_slot(slot, false)).is_true()
	_driver.step(STEP)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_str(_driver.port.target_role).is_equal("WR1")
	assert_vector(_driver.port.landing_yd).is_not_equal(Vector2.ZERO)


## The human's team has the ball and the human QB throws to WR1 (the pass is in the air).
func _human_throws_to_wr1(catching: int) -> BallCatcher:
	_ball.human_team = OFFENSE
	_offense(SLANT_FLAT, catching)
	_players[&"QB"].human_controlled = true
	_snap()
	_run(20)
	var wr1 := CarrierDecision._catcher_of(_players[&"WR1"])
	var slot := _ball.receivers_by_slot.find(wr1)
	assert_int(slot).is_greater_equal(0)
	assert_bool(_ball.throw_to_slot(slot, false)).is_true()
	_driver.step(STEP)
	assert_int(_ball.state).is_equal(Ball.State.IN_FLIGHT)
	return wr1


func test_a_humans_pass_in_the_air_leaves_who_the_human_plays_to_the_match() -> void:
	_human_throws_to_wr1(100)
	_run(5)
	# The driver steers the receivers but never flips human_controlled: the match
	# (HumanControl) moves the human to the receiver, not the driver.
	assert_bool(_players[&"QB"].human_controlled).is_true()
	assert_bool(_players[&"WR1"].human_controlled).is_false()
	# The receiver the ball is going to runs to where it comes down.
	assert_str(_driver.port.target_role).is_equal("WR1")
	assert_int(_driver.coordinator.status).is_not_equal(OffenseCoordinator.PlayStatus.PASS_CAUGHT)


func test_a_humans_pass_that_lands_is_caught_by_the_receiver_who_becomes_the_carrier() -> void:
	_ball.tuning.catch_base = 1.0
	var wr1 := _human_throws_to_wr1(100)
	_run(400, func() -> bool: return not _events("caught").is_empty())
	assert_int(_events("caught").size()).is_equal(1)
	assert_object(_events("caught")[0][1]).is_same(wr1)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_int(_driver.coordinator.status).is_equal(OffenseCoordinator.PlayStatus.PASS_CAUGHT)
	assert_str(String(_driver.coordinator.ball_carrier_role)).is_equal("WR1")
	# The AI leaves the human QB alone and the play stays live for the catch's run.
	assert_bool(_players[&"QB"].human_controlled).is_true()
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func test_a_humans_pass_that_lands_incomplete_ends_the_play_and_stops_the_offense() -> void:
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_rating_weight = 0.0
	_ball.tuning.clean_catch_radius_m = 0.0  # no sure hands: this one must drop
	_human_throws_to_wr1(0)
	_run(400)
	assert_int(_events("incomplete").size()).is_equal(1)
	assert_int(_whistles).is_equal(1)
	assert_int(_driver.coordinator.status).is_equal(OffenseCoordinator.PlayStatus.INCOMPLETE)
	for role: StringName in _players:
		assert_vector(_players[role].move_command).is_equal(Vector3.ZERO)
	assert_bool(_players[&"QB"].human_controlled).is_true()


func test_a_humans_pass_picked_off_by_a_defender_sends_the_offense_after_him() -> void:
	_ball.tuning.catch_base = 0.0
	_ball.tuning.catch_rating_weight = 0.0
	_ball.tuning.interception_base = 1.0
	var wr1 := _human_throws_to_wr1(0)
	var defender := _player(DEFENSE, Vector2(0, 60), 100)
	_run(400, func() -> bool:
		if _ball.state == Ball.State.IN_FLIGHT:
			defender.global_position = wr1.global_position
		return not _events("intercepted").is_empty())
	assert_int(_events("intercepted").size()).is_equal(1)
	assert_object(_events("intercepted")[0][1]).is_same(CarrierDecision._catcher_of(defender))
	assert_int(_driver.coordinator.status).is_equal(OffenseCoordinator.PlayStatus.INTERCEPTED)
	_driver.step(STEP)
	_assert_chasing(defender)


# --- Laterals: scripts/ai decides, Ball executes ---

## A bare catcher (no body) for lateral tests.
func _c(team: int, pos: Vector3) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = team
	add_child(c)
	c.global_position = pos
	_nodes.append(c)
	return c


func _live_with(carrier: Node3D) -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_ball.team = OFFENSE
	_ball.attack_dir = 1
	_ball.line_of_scrimmage_z = 0.0
	_ball.give_to(carrier)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _tick(decision: CarrierDecision, frames: int, stop_when_not_held := false,
		tackle: Tackle = null) -> void:
	for i in frames:
		_ball.advance(STEP)
		decision.step(STEP, _ball, tackle)
		if stop_when_not_held and _ball.state != Ball.State.HELD:
			return


func _always_pitch() -> CarrierDecision:
	_ball.lateral_tuning.ai_lateral_chance = 1.0
	_ball.lateral_tuning.catch_base = 1.0
	_ball.lateral_tuning.catch_rating_weight = 0.0
	var d := CarrierDecision.new()
	d.rng.seed = 1
	return d


func test_ball_no_longer_pitches_by_itself() -> void:
	_always_pitch()
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(4, 0, 6))
	_c(DEFENSE, Vector3(0, 0, 11))
	_live_with(carrier)
	for i in 120:
		_ball.advance(STEP)
	assert_array(_events("lateraled")).is_empty()


func test_ai_carrier_pitches_when_a_tackler_closes_in() -> void:
	var d := _always_pitch()
	_ball.human_team = DEFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(4, 0, 6))
	var tackler := _c(DEFENSE, Vector3(0, 0, 20))
	_live_with(carrier)
	_tick(d, 60)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	tackler.global_position = Vector3(0, 0, 11.5)
	_tick(d, 60, true)
	assert_array(_events("lateraled")).has_size(1)
	assert_object(_events("lateraled")[0][1]).is_same(carrier)
	assert_object(_events("lateraled")[0][2]).is_same(back)


## A Tackle that holds `carrier` in a grab (Haymaker), without the contest.
func _grabbing(carrier: Node3D, tackler: Node3D) -> Tackle:
	var t := Tackle.new()
	add_child(t)
	t.set_physics_process(false)
	_nodes.append(t)
	t._grab = {"carrier": carrier, "tackler": tackler, "left_s": 1.0, "presses": 0,
			"closing": 0.0, "cpu_escape_at_s": -1.0, "cpu_throw_at_s": -1.0}
	return t


func _grab_pitch(chance: float) -> CarrierDecision:
	var d := _always_pitch()
	_ball.lateral_tuning.ai_lateral_chance = 0.0
	_ball.lateral_tuning.ai_grab_lateral_chance = chance
	return d


func test_lateral_tuning_has_a_grabbed_pitch() -> void:
	var t: LateralTuning = load("res://data/rules/lateral_tuning.tres")
	assert_array(t.validate()).is_empty()
	assert_float(t.ai_grab_lateral_chance).is_greater(0.0)
	var bad := t.duplicate() as LateralTuning
	bad.ai_grab_lateral_max_s = bad.ai_grab_lateral_min_s - 0.1
	assert_array(bad.validate()).is_not_empty()


func test_a_grabbed_cpu_carrier_pitches_to_a_trailing_teammate() -> void:
	var d := _grab_pitch(1.0)
	_ball.human_team = DEFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(3, 0, 7))
	var tackler := _c(DEFENSE, Vector3(0, 0, 10.7))
	_live_with(carrier)
	var t := _grabbing(carrier, tackler)
	var frames := ceili(_ball.lateral_tuning.ai_grab_lateral_max_s / STEP) + 3
	_tick(d, frames, true, t)
	assert_array(_events("lateraled")).has_size(1)
	assert_object(_events("lateraled")[0][2]).is_same(back)


func test_a_grabbed_cpu_carrier_waits_a_beat_before_the_pitch() -> void:
	var d := _grab_pitch(1.0)
	_ball.human_team = DEFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(3, 0, 7))
	var tackler := _c(DEFENSE, Vector3(0, 0, 10.7))
	_live_with(carrier)
	var t := _grabbing(carrier, tackler)
	_tick(d, floori(_ball.lateral_tuning.ai_grab_lateral_min_s / STEP) - 1, true, t)
	assert_array(_events("lateraled")).is_empty()


func test_a_grabbed_cpu_carrier_who_rolls_no_holds_on() -> void:
	var d := _grab_pitch(0.0)
	_ball.human_team = DEFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(3, 0, 7))
	var tackler := _c(DEFENSE, Vector3(0, 0, 10.7))
	_live_with(carrier)
	# The usual pitch under pressure is off while he is held, even at chance 1.
	_ball.lateral_tuning.ai_lateral_chance = 1.0
	_tick(d, 90, true, _grabbing(carrier, tackler))
	assert_array(_events("lateraled")).is_empty()


func test_a_grabbed_carrier_with_nobody_to_take_it_holds_on() -> void:
	var d := _grab_pitch(1.0)
	_ball.human_team = DEFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var tackler := _c(DEFENSE, Vector3(0, 0, 10.7))
	_live_with(carrier)
	_tick(d, 90, true, _grabbing(carrier, tackler))
	assert_array(_events("lateraled")).is_empty()


func test_a_grabbed_human_carrier_is_never_auto_pitched() -> void:
	var d := _grab_pitch(1.0)
	_ball.human_team = OFFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(3, 0, 7))
	var tackler := _c(DEFENSE, Vector3(0, 0, 10.7))
	_live_with(carrier)
	_tick(d, 90, true, _grabbing(carrier, tackler))
	assert_array(_events("lateraled")).is_empty()


func test_human_carrier_is_never_auto_pitched() -> void:
	var d := _always_pitch()
	_ball.human_team = OFFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(4, 0, 6))
	_c(DEFENSE, Vector3(0, 0, 11))
	_live_with(carrier)
	_tick(d, 120)
	assert_array(_events("lateraled")).is_empty()


func test_ai_defender_who_intercepts_the_human_still_pitches() -> void:
	# The human has the ball, so the AI team's driver is deactivated; it still
	# decides laterals for its defenders after a takeaway (the #31 rule).
	_always_pitch()
	_ball.human_team = OFFENSE
	var d := AIOffenseDriver.new()
	d.events = _bus
	add_child(d)
	d.set_physics_process(false)
	_nodes.append(d)
	# The human had the first possession: this driver never ran setup().
	d.deactivate(_ball, DEFENSE)
	d.carrier_decision.rng.seed = 1
	var picker := _c(DEFENSE, Vector3(0, 0, 10))
	var mate := _c(DEFENSE, Vector3(1, 0, 13))
	var tackler := _c(OFFENSE, Vector3(0, 0, 0))
	_live_with(picker)
	assert_int(_ball.team).is_equal(OFFENSE)
	for i in 40:
		_ball.advance(STEP)
		d.step(STEP)
	tackler.global_position = Vector3(0, 0, 8.5)
	for i in 60:
		_ball.advance(STEP)
		d.step(STEP)
		if _ball.state != Ball.State.HELD:
			break
	assert_array(_events("lateraled")).has_size(1)
	assert_object(_events("lateraled")[0][2]).is_same(mate)


func test_an_inactive_driver_leaves_ai_vs_ai_laterals_to_the_active_one() -> void:
	_always_pitch()
	_ball.human_team = -1
	var d := AIOffenseDriver.new()
	d.events = _bus
	add_child(d)
	d.set_physics_process(false)
	_nodes.append(d)
	var none: Dictionary[StringName, PlayerController] = {}
	d.setup(load(SLANT_FLAT), _arena, load("res://data/difficulty/offense_ai_default.tres"), _ball, none, DEFENSE, LOS, -1)
	d.deactivate()
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(4, 0, 6))
	_c(DEFENSE, Vector3(0, 0, 11))
	_live_with(carrier)
	for i in 120:
		_ball.advance(STEP)
		d.step(STEP)
	assert_array(_events("lateraled")).is_empty()


func test_decision_only_pitches_for_its_own_team() -> void:
	var d := _always_pitch()
	d.team = DEFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	_c(OFFENSE, Vector3(4, 0, 6))
	_c(DEFENSE, Vector3(0, 0, 11))
	_live_with(carrier)
	_tick(d, 120)
	assert_array(_events("lateraled")).is_empty()


func test_ai_qb_who_can_still_pass_does_not_pitch() -> void:
	var d := _always_pitch()
	var qb := _c(OFFENSE, Vector3(0, 0, -3))
	_c(OFFENSE, Vector3(3, 0, -6))
	_c(DEFENSE, Vector3(0, 0, -1.5))
	_live_with(qb)
	_tick(d, 120)
	assert_array(_events("lateraled")).is_empty()
	# Once past the line he is a runner, and the rule applies (AI vs AI too).
	qb.global_position = Vector3(0, 0, 1)
	_tick(d, 60, true)
	assert_array(_events("lateraled")).has_size(1)


func test_new_carrier_waits_before_the_ai_pitches_again() -> void:
	var d := _always_pitch()
	_ball.human_team = DEFENSE
	var carrier := _c(OFFENSE, Vector3(0, 0, 10))
	var back := _c(OFFENSE, Vector3(1, 0, 8))
	_c(OFFENSE, Vector3(2, 0, 5))
	_c(DEFENSE, Vector3(0, 0, 11))
	_live_with(carrier)
	for i in 90:
		_ball.advance(STEP)
		d.step(STEP, _ball)
		if _ball.state == Ball.State.HELD and _ball.holder == back:
			break
	assert_object(_ball.holder).is_same(back)
	_tick(d, int(_ball.lateral_tuning.ai_decision_interval_s / STEP) - 2)
	assert_array(_events("lateraled")).has_size(1)


func test_live_driver_decides_laterals_for_its_carrier() -> void:
	_offense(INSIDE_ZONE)
	_ball.lateral_tuning.ai_lateral_chance = 1.0
	_ball.lateral_tuning.catch_base = 1.0
	_ball.lateral_tuning.catch_rating_weight = 0.0
	_snap()
	# Wait for the handoff, then put a tackler on the runner with a teammate behind.
	_run(200, func() -> bool: return _driver.coordinator.status == OffenseCoordinator.PlayStatus.HANDOFF_RUNNING)
	var runner := _players[_driver.coordinator.ball_carrier_role]
	var tackler := _player(DEFENSE, Vector2(0, 60))
	_run(120, func() -> bool:
		tackler.global_position = runner.global_position + Vector3(0, 0, 1.5)
		return not _events("lateraled").is_empty())
	assert_array(_events("lateraled")).has_size(1)
	assert_object(_events("lateraled")[0][1].get_parent()).is_same(runner)


func test_human_offense_driver_does_not_also_step_cpu_returner_after_turnover() -> void:
	_ball.human_team = OFFENSE
	_offense(SLANT_FLAT)
	assert_bool(_driver.active).is_true()
	assert_bool(_driver.human_team).is_true()
	_driver.carrier_decision.rng.seed = 1
	_ball.lateral_tuning.ai_lateral_chance = 1.0
	_ball.lateral_tuning.ai_decision_interval_s = 0.0
	_driver.tuning.carrier_move_chance = 0.0
	_snap()
	var picker := _player(DEFENSE, Vector2(0.0, LOS + 5.0))
	_c(DEFENSE, Vector3(picker.global_position.x + 2.0, 0.0, picker.global_position.z + 2.0))
	_c(OFFENSE, Vector3(picker.global_position.x, 0.0, picker.global_position.z - 1.0))
	_ball.give_to(picker)
	picker.juke_command = -1
	_driver.step(STEP)
	# Human offense driver must leave CPU returner moves and lateral decisions to the CPU driver.
	assert_int(picker.juke_command).is_equal(-1)
	assert_array(_events("lateraled")).is_empty()
