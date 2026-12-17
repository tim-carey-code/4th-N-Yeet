# Tests for the defense AI in a live match (issue #91): AIDefenseDriver with a
# real Ball, PlayerControllers with BallCatchers, the live Tackle node and the
# MatchStateMachine on a test bus, against the AI offense (AIOffenseDriver) and
# against a human offense. Also OffenseView, which the headless harness now
# reads through too.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const ARENA := "res://data/arenas/capsule_7v7.tres"
const INSIDE_ZONE := "res://data/plays/offense/inside_zone.tres"
const SLANT_FLAT := "res://data/plays/offense/slant_flat.tres"
const COVER_1 := "res://data/plays/defense/cover_1_man.tres"
const COVER_3 := "res://data/plays/defense/cover_3.tres"
const OFFENSE := 0
const DEFENSE := 1
const STEP := 1.0 / 60.0
const LOS := 25.0

var _bus: Node
var _msm: MatchStateMachine
var _ball: Ball
var _tackle: Tackle
var _offense_driver: AIOffenseDriver
var _defense_driver: AIDefenseDriver
var _arena: ArenaData
var _nodes: Array[Node] = []
var _offense: Dictionary[StringName, PlayerController] = {}
var _defense: Dictionary[StringName, PlayerController] = {}
var _downs: Array = []
var _resolved: Array = []
var _whistles := 0


func before_test() -> void:
	# Bodies are stepped by hand, and CharacterBody3D.move_and_slide moves them by
	# the real frame time when it is called outside a physics frame. Resume inside
	# one, so every step is exactly STEP and the play is the same on every machine.
	await get_tree().physics_frame
	_downs.clear()
	_resolved.clear()
	_offense.clear()
	_defense.clear()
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
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.rng.seed = 3
	# Every contest ends in a down, so the tests don't depend on the dice.
	var t := (_tackle.tuning as TackleTuning).duplicate() as TackleTuning
	t.broken_tackle_base = 0.0
	t.stumble_base = 0.0
	t.broken_tackle_shift = 0.0
	t.stumble_shift = 0.0
	t.big_hit_attempt_whiff_bonus = 0.0
	t.dive_attempt_whiff_bonus = 0.0
	_tackle.tuning = t
	add_child(_tackle)
	_tackle.carrier_down.connect(func(c: Node3D, o: int) -> void: _downs.append([c, o]))
	_tackle.tackle_resolved.connect(func(c: Node3D, d: Node3D, o: int) -> void: _resolved.append([c, d, o]))


func after_test() -> void:
	for n in [_offense_driver, _defense_driver] + _nodes + [_tackle, _ball, _msm]:
		if n != null and is_instance_valid(n) and n.get_parent() != null:
			n.get_parent().remove_child(n)
			n.free()
	_offense_driver = null
	_defense_driver = null
	_nodes.clear()
	_bus.free()


## A body with a BallCatcher at a field spot (yards).
func _player(team: int, at_yd: Vector2, human := false) -> PlayerController:
	var p := PlayerController.new()
	p.tuning = (PlayerController.DEFAULT_TUNING as MovementTuning).duplicate()
	p.tuning.gravity_mps2 = 0.0
	p.events = _bus
	p.human_controlled = human
	var c := BallCatcher.new()
	c.team = team
	p.add_child(c)
	add_child(p)
	p.set_physics_process(false)
	# Nothing here relies on physics collisions: every body is stepped by hand,
	# and move_and_slide's depenetration against teammates only sees transforms
	# synced on real physics ticks, so the runs are repeatable with collisions
	# off whatever suite ran before this one.
	p.collision_layer = 0
	p.collision_mask = 0
	p.global_position = LiveBallPort.yd_to_world(at_yd, _arena)
	_nodes.append(p)
	return p


## Both teams lined up at the line of scrimmage; the offense attacks +Z.
func _line_up(offense_path: String, defense_path: String, human_offense := false) -> void:
	var o: Play = load(offense_path)
	for slot: FormationSlot in o.formation.slots:
		_offense[slot.role] = _player(OFFENSE, Formation.to_field(slot.offset_yd, LOS, 1, 0.0), human_offense)
	var d: Play = load(defense_path)
	for slot: FormationSlot in d.formation.slots:
		_defense[slot.role] = _player(DEFENSE, Formation.to_field(slot.offset_yd, LOS, -1, 0.0))
	if not human_offense:
		var ot: OffenseAITuning = (load("res://data/difficulty/offense_ai_default.tres") as OffenseAITuning).duplicate()
		_offense_driver = AIOffenseDriver.new()
		_offense_driver.events = _bus
		add_child(_offense_driver)
		_offense_driver.set_physics_process(false)
		assert_bool(_offense_driver.setup(o, _arena, ot, _ball, _offense, OFFENSE, LOS, 1)).is_true()
	_defense_driver = AIDefenseDriver.new()
	_defense_driver.events = _bus
	add_child(_defense_driver)
	_defense_driver.set_physics_process(false)
	var dt: DefenseAITuning = load("res://data/difficulty/defense_ai_default.tres")
	assert_bool(_defense_driver.setup(d, _arena, dt, _ball, _defense, _offense, o, DEFENSE, LOS, 1,
			_tackle, 0.0, 5, _offense_driver)).is_true()


func _snap() -> void:
	_msm.start_match()
	_msm.lock_play_calls()
	_msm.snap_ball()


## Steps the live play until the match leaves LIVE or frames run out.
func _run(frames: int, each_frame := Callable()) -> void:
	for i in frames:
		if _msm.get_phase() != MatchStateMachine.Phase.LIVE:
			return
		if each_frame.is_valid():
			each_frame.call()
		if _offense_driver != null:
			_offense_driver.step(STEP)
		_defense_driver.step(STEP)
		for body: PlayerController in _offense.values() + _defense.values():
			body.physics_step(STEP)
		_ball.advance(STEP)


func _all_still(team: Dictionary[StringName, PlayerController]) -> bool:
	for body: PlayerController in team.values():
		if body.move_command != Vector3.ZERO:
			return false
	return true


# --- Driver flow ---

func test_pre_snap_builds_the_defense_on_the_bodies_and_live_moves_them() -> void:
	_line_up(SLANT_FLAT, COVER_1)
	_snap()
	var coord := _defense_driver.coordinator
	assert_object(coord).is_not_null()
	assert_int(coord.brains.size()).is_equal(_defense.size())
	# Man coverage paired with receivers this offense really has.
	var eligible := _defense_driver.view.eligible_roles
	for b in coord.brains:
		if b is ManCoverageAI:
			assert_bool(eligible.has((b as ManCoverageAI).target_role)).is_true()
	var starts := {}
	for role: StringName in _defense:
		starts[role] = _defense[role].global_position
	_run(60)
	var moved := 0
	for role: StringName in _defense:
		if _defense[role].global_position.distance_to(starts[role]) > 1.0:
			moved += 1
	assert_int(moved).is_greater(0)
	# The brains follow the real bodies.
	for b in coord.brains:
		assert_vector(b.position_yd).is_equal_approx(
			LiveBallPort.world_to_yd(_defense[b.role].global_position, _arena), Vector2(0.6, 0.6))


func test_rejects_an_offensive_play() -> void:
	_line_up(SLANT_FLAT, COVER_1)
	var o: Play = load(SLANT_FLAT)
	assert_bool(_defense_driver.setup(o, _arena, load("res://data/difficulty/defense_ai_default.tres"),
			_ball, _defense, _offense, o, DEFENSE, LOS, 1, _tackle)).is_false()
	assert_bool(_defense_driver.active).is_false()


func test_leaving_live_stops_every_defender() -> void:
	_line_up(SLANT_FLAT, COVER_3)
	_snap()
	_run(30)
	assert_bool(_all_still(_defense)).is_false()
	_msm.end_play()
	assert_bool(_all_still(_defense)).is_true()
	_defense_driver.step(STEP)
	assert_bool(_all_still(_defense)).is_true()


func test_cpu_defenders_get_slower_starts_and_give_them_back_at_the_whistle() -> void:
	_line_up(SLANT_FLAT, COVER_3)
	var human_role: StringName = _defense.keys()[0]
	_defense[human_role].human_controlled = true
	_snap()
	_run(2)
	var scale := _defense_driver.tuning.chaser_accel_scale
	assert_float(scale).is_less(1.0)
	for role: StringName in _defense:
		var want := 1.0 if role == human_role else scale
		assert_float(_defense[role].movement.accel_scale).override_failure_message(String(role)).is_equal(want)
	# The offense keeps its own acceleration (#711).
	for role: StringName in _offense:
		assert_float(_offense[role].movement.accel_scale).is_equal(1.0)
	_msm.end_play()
	_defense_driver.step(STEP)
	for role: StringName in _defense:
		assert_float(_defense[role].movement.accel_scale).is_equal(1.0)


# --- Tackles through the live Tackle node ---

func test_ai_defense_tackles_an_ai_run_and_the_whistle_blows() -> void:
	_line_up(INSIDE_ZONE, COVER_3)
	_snap()
	_run(900)
	assert_int(_downs.size()).is_equal(1)
	var carrier: Node3D = _downs[0][0]
	assert_bool(_offense.values().has(carrier)).is_true()
	assert_bool(Tackle.is_down_outcome(_downs[0][1])).is_true()
	assert_int(_whistles).is_equal(1)
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.WHISTLE)
	assert_int(_defense_driver.coordinator.status).is_equal(DefenseCoordinator.Status.TACKLED)
	assert_bool(_all_still(_defense)).is_true()
	# The tackler is one of the defense's bodies.
	assert_bool(_defense.values().has(_resolved[0][1])).is_true()


func test_ai_defense_tackles_a_human_carrier() -> void:
	_line_up(INSIDE_ZONE, COVER_3, true)
	var rb: PlayerController = _offense[&"HB"]
	_ball.team = OFFENSE
	_ball.give_to(rb)
	_snap()
	# The human runs straight upfield (moved by hand: no input in tests).
	_run(900, func() -> void:
		rb.global_position += Vector3(0, 0, 6.0 * STEP))
	assert_int(_downs.size()).is_equal(1)
	assert_object(_downs[0][0]).is_same(rb)
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.WHISTLE)


func test_a_human_defender_is_never_steered_and_never_auto_tackles() -> void:
	_line_up(INSIDE_ZONE, COVER_3, true)
	var rb: PlayerController = _offense[&"HB"]
	for role: StringName in _defense:
		_defense[role].human_controlled = true
	_ball.team = OFFENSE
	_ball.give_to(rb)
	_snap()
	# Carrier inside wrap_range_yd (1.2 yd ~= 1.10 m) but outside direct body overlap (0.70 m):
	# human defender is never steered and never auto-tackles at range.
	var target := _defense.values()[0] as PlayerController
	rb.global_position = target.global_position + Vector3(0.9, 0, 0)
	_run(120)
	assert_bool(_all_still(_defense)).is_true()
	assert_array(_resolved).is_empty()
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func _put_on_floor(p: PlayerController) -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.collision_layer = 1
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)
	_nodes.append(floor_body)
	var body_shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.85
	body_shape.shape = cap
	body_shape.position = Vector3(0, 0.925, 0)
	p.add_child(body_shape)
	p.collision_mask = 1
	await get_tree().physics_frame
	p.velocity.y = -1.0
	p.physics_step(STEP)


func test_human_defender_in_direct_body_overlap_triggers_point_blank_wrap() -> void:
	_line_up(INSIDE_ZONE, COVER_3, true)
	var rb: PlayerController = _offense[&"HB"]
	for role: StringName in _defense:
		_defense[role].human_controlled = true
	var target := _defense.values()[0] as PlayerController
	await _put_on_floor(target)
	assert_bool(target.is_on_floor()).is_true()
	_ball.team = OFFENSE
	_ball.give_to(rb)
	_snap()
	# Carrier reaches realistic capsule contact (0.75 m ~= 0.82 yd <= human_overlap_yd 0.85 yd)
	# with a human-controlled defender: triggers an automatic point-blank wrap.
	rb.global_position = target.global_position + Vector3(0.75, 0, 0)
	_run(5)
	assert_bool(_all_still(_defense)).is_true()
	assert_array(_resolved).is_not_empty()
	assert_object(_resolved[0][1]).is_same(target)


func test_human_defender_airborne_in_overlap_does_not_auto_tackle() -> void:
	_line_up(INSIDE_ZONE, COVER_3, true)
	var rb: PlayerController = _offense[&"HB"]
	for role: StringName in _defense:
		_defense[role].human_controlled = true
	var target := _defense.values()[0] as PlayerController
	await _put_on_floor(target)
	target.apply_knockback(Vector3(0, 3.0, 0))
	_ball.team = OFFENSE
	_ball.give_to(rb)
	_snap()
	rb.global_position = target.global_position + Vector3(0.75, 0, 0)
	_run(5)
	assert_bool(_all_still(_defense)).is_true()
	assert_array(_resolved).is_empty()
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func test_ai_defender_in_recover_triggers_point_blank_wrap_with_real_bodies() -> void:
	_line_up(INSIDE_ZONE, COVER_3, true)
	var rb: PlayerController = _offense[&"HB"]
	var target_role := _defense.keys()[0] as StringName
	var target := _defense[target_role] as PlayerController
	await _put_on_floor(target)
	assert_bool(target.is_on_floor()).is_true()
	_ball.team = OFFENSE
	_ball.give_to(rb)
	_snap()
	for b in _defense_driver.coordinator.brains:
		if b.role == target_role:
			b.recover_s = 0.4
		else:
			_defense[b.role].global_position = Vector3(-50, 0, 50)
	# Realistic capsule contact (0.75 m ~= 0.82 yd <= contact_overlap_yd 0.85 yd)
	# must still trigger a point-blank WRAP even while the AI defender is in recover_s.
	rb.global_position = target.global_position + Vector3(0.75, 0, 0)
	_run(5)
	assert_array(_resolved).is_not_empty()
	assert_object(_resolved[0][1]).is_same(target)
	assert_int(_defense_driver.coordinator.tackle_log[0][1]).is_equal(Tackle.Attempt.WRAP)


# --- What the defense sees ---

func test_view_reads_the_carrier_the_pass_in_the_air_and_its_target() -> void:
	_line_up(SLANT_FLAT, COVER_3, true)
	var qb: PlayerController = _offense[&"QB"]
	_ball.team = OFFENSE
	_ball.attack_dir = 1
	_ball.line_of_scrimmage_z = LiveBallPort.yd_to_world(Vector2(0, LOS), _arena).z
	var wr: PlayerController = _offense[&"WR1"]
	_ball.receivers_by_slot = [wr.get_catcher()]
	_ball.give_to(qb)
	_snap()
	_run(1)
	var view := _defense_driver.view
	assert_str(view.carrier_role).is_equal("QB")
	assert_str(view.qb_role).is_equal("QB")
	assert_bool(view.qb_scrambling).is_false()
	assert_bool(view.eligible_roles.has(&"WR1")).is_true()
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	_run(1)
	assert_bool(view.ball_in_flight).is_true()
	assert_str(view.carrier_role).is_equal("")
	assert_str(view.ball_target_role).is_equal("WR1")
	var landing := LiveBallPort.world_to_yd(_ball.position_in(_ball.flight_time_left()), _arena)
	assert_vector(view.ball_landing_yd).is_equal_approx(landing, Vector2(0.5, 0.5))


func test_human_qb_past_the_line_counts_as_a_scramble() -> void:
	_line_up(SLANT_FLAT, COVER_3, true)
	var qb: PlayerController = _offense[&"QB"]
	_ball.team = OFFENSE
	_ball.attack_dir = 1
	_ball.line_of_scrimmage_z = LiveBallPort.yd_to_world(Vector2(0, LOS), _arena).z
	_ball.give_to(qb)
	_snap()
	_run(1)
	assert_bool(_defense_driver.view.qb_scrambling).is_false()
	qb.global_position = LiveBallPort.yd_to_world(Vector2(0, LOS + 2.0), _arena)
	_run(1)
	assert_bool(_defense_driver.view.qb_scrambling).is_true()


func test_human_qb_scramble_uses_the_drivers_line_not_the_balls() -> void:
	# A human offense: nobody sets the Ball's line of scrimmage (it stays at
	# midfield, z = 0) or direction. The driver's own line still decides.
	_line_up(SLANT_FLAT, COVER_3, true)
	var qb: PlayerController = _offense[&"QB"]
	_ball.team = OFFENSE
	_ball.give_to(qb)
	assert_float(_ball.line_of_scrimmage_z).is_equal(0.0)
	_snap()
	# Behind our line (own 25) and behind the Ball's default midfield line.
	qb.global_position = LiveBallPort.yd_to_world(Vector2(0, LOS - 3.0), _arena)
	_run(1)
	assert_bool(_defense_driver.view.qb_scrambling).is_false()
	# Past our line but still behind midfield: a scramble.
	qb.global_position = LiveBallPort.yd_to_world(Vector2(0, LOS + 2.0), _arena)
	_run(1)
	assert_bool(_defense_driver.view.qb_scrambling).is_true()


func test_after_a_takeaway_the_ai_carrier_heads_for_the_other_goal() -> void:
	_line_up(SLANT_FLAT, COVER_3, true)
	_snap()
	_run(20)
	var picker := _defense.values()[0] as PlayerController
	_ball.give_to(picker)
	_defense_driver.step(STEP)
	# The defense attacks -Z (the offense attacked +Z); the rest block (#229).
	assert_vector(picker.move_command).is_equal_approx(Vector3(0, 0, -1), Vector3(0.001, 0.001, 0.001))
	var moving := 0
	for body: PlayerController in _defense.values():
		if body != picker and body.move_command != Vector3.ZERO:
			moving += 1
	assert_int(moving).is_greater(0)


func test_view_from_the_headless_offense_matches_its_brains() -> void:
	var o := OffenseCoordinator.new()
	assert_bool(o.setup(load(SLANT_FLAT), _arena, load("res://data/difficulty/offense_ai_default.tres"), LOS)).is_true()
	var view := OffenseView.from_coordinator(o)
	assert_int(view.positions.size()).is_equal(o.brains.size())
	assert_str(view.qb_role).is_equal(String(o.qb.role))
	for role: StringName in o.brains:
		assert_vector(view.positions[role]).is_equal(o.brains[role].position_yd)
		var eligible := o.brains[role] is ReceiverAI or o.brains[role] is CarrierAI
		assert_bool(view.eligible_roles.has(role)).is_equal(eligible)
	# The live view's roles from the play data agree with the coordinator's.
	var from_play := OffenseView.new()
	from_play.set_roles_from_play(load(SLANT_FLAT))
	assert_array(from_play.eligible_roles).contains_exactly(view.eligible_roles)
	assert_str(from_play.qb_role).is_equal(String(view.qb_role))


# --- Fumbles and turnovers keep the field alive (issue #229) ---

## Step both drivers once, as the match scene's physics frame does.
func _step_drivers() -> void:
	_offense_driver.step(STEP)
	_defense_driver.step(STEP)


## Direction from a body to a world point, flat.
func _toward(body: PlayerController, point: Vector3) -> Vector3:
	var d := point - body.global_position
	d.y = 0.0
	return d.normalized()


## A body not already on top of the carrier is running (a body on top of him has arrived).
func _assert_closing_in(body: PlayerController, carrier: PlayerController) -> void:
	if body.global_position.distance_to(carrier.global_position) > 1.0:
		assert_vector(body.move_command).is_not_equal(Vector3.ZERO)


func test_a_fumble_sends_both_teams_after_the_ball() -> void:
	_line_up(INSIDE_ZONE, COVER_3)
	_snap()
	_run(20)
	var spot := LiveBallPort.yd_to_world(Vector2(3.0, LOS + 6.0), _arena)
	_ball.fumble(Vector3.ZERO)
	assert_int(_ball.state).is_equal(Ball.State.LOOSE)
	_ball.global_position = spot
	_step_drivers()
	for body: PlayerController in _offense.values() + _defense.values():
		assert_float(_toward(body, spot).dot(body.move_command)).is_greater(0.99)


func test_qb_fumble_behind_the_line_spreads_the_pile_and_keeps_a_same_team_recovery_live() -> void:
	_line_up(SLANT_FLAT, COVER_3)
	_snap()
	_defense_driver.tackle = null
	var qb := _offense[&"QB"]
	var spot := LiveBallPort.yd_to_world(Vector2(0.0, LOS - 12.0), _arena)
	qb.global_position = spot
	var support := _offense[&"C"]
	var rusher := _defense.values()[0] as PlayerController
	var second_rusher := _defense.values()[1] as PlayerController
	support.global_position = spot + Vector3(0.0, 0.0, 0.8)
	rusher.global_position = spot + Vector3(0.7, 0.0, 0.0)
	second_rusher.global_position = spot + Vector3(0.0, 0.0, -0.9)
	_ball.give_to(qb)
	_ball.advance(STEP)
	_ball.fumble(Vector3.UP * _tackle.tuning.fumble_pop_mps)
	assert_float(_ball.global_position.y).is_greater(_ball.lateral_tuning.recover_height_m)
	_step_drivers()
	assert_vector(qb.move_command).is_not_equal(Vector3.ZERO)
	for body: PlayerController in [support, rusher, second_rusher]:
		assert_float(_toward(body, spot).dot(body.move_command)).is_less(-0.99)

	# The real loose-ball pickup runs once the bounce comes down.
	var loose_body := _ball.get_node(^"Loose") as RigidBody3D
	loose_body.global_position = spot + Vector3.UP * _ball.lateral_tuning.recover_height_m
	_ball.advance(STEP)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_object(TurnoverScramble.carrier_body(_ball)).is_same(qb)
	_step_drivers()
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	assert_vector(qb.move_command).is_equal(Vector3.BACK)
	assert_float(_toward(rusher, spot).dot(rusher.move_command)).is_greater(0.99)
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func test_after_an_interception_the_old_offense_pursues_the_returner() -> void:
	_line_up(SLANT_FLAT, COVER_3)
	_snap()
	_run(20)
	var picker := _defense.values()[0] as PlayerController
	_ball.give_to(picker)
	_step_drivers()
	for body: PlayerController in _offense.values():
		_assert_closing_in(body, picker)
	# Someone behind the returner chases him, not the other way round.
	# The farthest body, since one already on top of the returner has no move command.
	var chaser := _offense.values()[0] as PlayerController
	for body: PlayerController in _offense.values():
		if body.global_position.distance_to(picker.global_position) > chaser.global_position.distance_to(picker.global_position):
			chaser = body
	assert_float(_toward(chaser, picker.global_position).dot(chaser.move_command)).is_greater(0.0)


func test_lateral_after_an_offensive_fumble_recovery_stays_in_scramble() -> void:
	_assert_scramble_lateral(true)


func test_lateral_after_a_takeaway_stays_in_scramble() -> void:
	_assert_scramble_lateral(false)


func _assert_scramble_lateral(offense_recovers: bool) -> void:
	_line_up(SLANT_FLAT, COVER_3)
	_snap()
	_offense_driver.tackle = _tackle
	_offense_driver.defense_tuning = _defense_driver.tuning
	_ball.lateral_tuning.pitch_scatter_m = 0.0
	_ball.lateral_tuning.catch_base = 1.0
	var carrier := _offense[&"QB"] if offense_recovers else _defense[&"DL1"]
	var receiver := _offense[&"C"] if offense_recovers else _defense[&"DL2"]
	var chaser := _defense[&"DL1"] if offense_recovers else _offense[&"QB"]
	var spot := LiveBallPort.yd_to_world(Vector2(0.0, LOS - 20.0), _arena)
	var direction := 1.0 if offense_recovers else -1.0
	carrier.global_position = spot
	receiver.global_position = spot + Vector3(0.0, 0.0, -3.0 * direction)
	chaser.global_position = receiver.global_position + Vector3(0.5, 0.0, 0.0)
	_ball.give_to(carrier)
	if offense_recovers:
		_ball.fumble()
		_ball.get_node(^"Loose").global_position = spot
		_ball.advance(STEP)
		assert_object(TurnoverScramble.carrier_body(_ball)).is_same(carrier)
	assert_bool(_ball.lateral()).is_true()
	assert_object(_ball.flight_target().get_parent()).is_same(receiver)
	var elapsed := _offense_driver.coordinator.elapsed_s
	var landing := receiver.global_position
	receiver.global_position.x -= 0.5
	for frame in 3:
		_ball.advance(STEP)
		_step_drivers()
		assert_int(_ball.state).is_equal(Ball.State.LATERAL)
		assert_float(_offense_driver.coordinator.elapsed_s).is_equal(elapsed)
		assert_float(_toward(receiver, landing).dot(receiver.move_command)).is_greater(0.99)
		assert_float(_toward(chaser, receiver.global_position).dot(chaser.move_command)).is_greater(0.99)
		assert_array(_resolved).is_empty()
	_ball.advance(_ball.flight_time_left())
	assert_object(TurnoverScramble.carrier_body(_ball)).is_same(receiver)
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)


func test_after_a_fumble_recovery_the_old_offense_keeps_chasing_and_the_new_offense_blocks() -> void:
	_line_up(INSIDE_ZONE, COVER_3)
	_snap()
	_run(20)
	_ball.fumble(Vector3.ZERO)
	var picker := _defense.values()[0] as PlayerController
	_ball.give_to(picker)
	_step_drivers()
	assert_vector(picker.move_command).is_equal_approx(Vector3(0, 0, -1), Vector3(0.001, 0.001, 0.001))
	for body: PlayerController in _offense.values():
		_assert_closing_in(body, picker)
	var blockers := 0
	for body: PlayerController in _defense.values():
		if body != picker and body.move_command != Vector3.ZERO:
			blockers += 1
	assert_int(blockers).is_greater(0)


func test_a_human_body_is_left_alone_in_a_scramble() -> void:
	_line_up(INSIDE_ZONE, COVER_3)
	_snap()
	_run(20)
	var human := _defense.values()[1] as PlayerController
	human.human_controlled = true
	human.move_command = Vector3.ZERO
	_ball.fumble(Vector3.ZERO)
	_step_drivers()
	assert_vector(human.move_command).is_equal(Vector3.ZERO)


func test_the_old_offense_tackles_the_returner_when_close() -> void:
	_line_up(SLANT_FLAT, COVER_3)
	_snap()
	_run(20)
	var picker := _defense.values()[0] as PlayerController
	_ball.give_to(picker)
	var chaser := _offense.values()[0] as PlayerController
	chaser.global_position = picker.global_position + Vector3(0.0, 0.0, -0.5)
	_offense_driver.tackle = _tackle
	_offense_driver.defense_tuning = load("res://data/difficulty/defense_ai_default.tres")
	_step_drivers()
	assert_int(_downs.size()).is_equal(1)
	assert_object(_downs[0][0]).is_same(picker)


func test_ai_defender_triggers_swat_in_final_flight_window() -> void:
	_line_up(SLANT_FLAT, COVER_1, true)
	_no_press()
	var qb: PlayerController = _offense[&"QB"]
	var wr: PlayerController = _offense[&"WR1"]
	qb.global_position = LiveBallPort.yd_to_world(Vector2(0, LOS - 3.0), _arena)
	wr.global_position = LiveBallPort.yd_to_world(Vector2(0, LOS + 18.0), _arena)
	_ball.team = OFFENSE
	_ball.attack_dir = 1
	_ball.line_of_scrimmage_z = LiveBallPort.yd_to_world(Vector2(0, LOS), _arena).z
	_ball.receivers_by_slot = [wr.get_catcher()]
	_ball.give_to(qb)
	_snap()
	_run(1)
	assert_bool(_ball.throw_to_slot(0, true)).is_true()
	assert_float(_ball.flight_time_left()).is_greater(_defense_driver.tuning.swat_lead_s)

	var landing := _ball.position_in(_ball.flight_time_left())
	var defender: PlayerController = _defense[&"CB1"]
	defender.ball = _ball
	defender.global_position = landing + Vector3(0.5, 0.0, 0.0)
	_defense_driver.step(STEP)
	assert_bool(defender.swat_command).is_false()

	_ball.advance(maxf(_ball.flight_time_left() - 0.15, 0.01))
	_defense_driver.step(STEP)
	assert_bool(defender.swat_command).is_true()

	defender.global_position = landing + Vector3(10.0, 0.0, 0.0)
	_defense_driver.step(STEP)
	assert_bool(defender.swat_command).is_false()


func test_ai_defense_driver_passes_nearby_defenders_on_gang_tackle() -> void:
	_line_up(INSIDE_ZONE, COVER_1, true)
	var meter := YeetMeter.new()
	meter.tuning = YeetMeterTuning.new()
	meter.tuning.max_value = 100.0
	meter.tuning.max_active_plays = 3
	meter.add_points(OFFENSE, 100.0)
	meter.activate(OFFENSE)
	_tackle.yeet = meter
	_tackle.team_of = func(n: Node3D) -> int:
		var c := (n as PlayerController).get_catcher() if n is PlayerController else null
		return c.team if c != null else -1
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.big_hit_fumble_chance = 0.0
	var qb: PlayerController = _offense[&"QB"]
	qb.human_controlled = true
	_ball.give_to(qb)
	_snap()
	var keys := _defense.keys()
	var tackler: PlayerController = _defense[keys[0]]
	var helper: PlayerController = _defense[keys[1]]
	for k: StringName in keys:
		_defense[k].global_position = qb.global_position + Vector3(20.0, 0.0, 0.0)
	tackler.global_position = qb.global_position + Vector3(0.3, 0.0, 0.0)
	helper.global_position = qb.global_position + Vector3(0.0, 0.0, 1.0)
	_defense_driver.step(STEP)
	# Gang tackle (2 defenders within gang_tackle_radius_m) bypasses Yeet armor and downs QB.
	assert_int(_downs.size()).is_equal(1)


func test_the_live_view_carries_the_carriers_turbo_and_the_driver_can_strip_him() -> void:
	_line_up(SLANT_FLAT, COVER_3, true)
	var qb: PlayerController = _offense[&"QB"]
	_ball.team = OFFENSE
	_ball.attack_dir = 1
	_ball.give_to(qb)
	_snap()
	_run(1)
	# Full Turbo, not taunting or styling: the view's defaults.
	assert_float(_defense_driver.view.carrier_turbo).is_equal(1.0)
	assert_bool(_defense_driver.view.carrier_taunting).is_false()
	assert_bool(_defense_driver.view.carrier_styling).is_false()
	# Out of Turbo shows up as a tired carrier.
	qb.movement.turbo = 0.1
	_run(1)
	assert_float(_defense_driver.view.carrier_turbo).is_equal_approx(0.1, 0.01)
	# The strip goes to the live Tackle node; with no live play on a bare tackle it makes no attempt.
	var carrier := TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 50.0, 50.0)
	var tackler := TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 70.0, 70.0)
	var role: StringName = _defense.keys()[0]
	var outcome := _defense_driver._resolve_strip(role, carrier, tackler)
	assert_bool(outcome == Tackle.Outcome.NONE or outcome == Tackle.Outcome.BROKEN_TACKLE \
			or outcome == Tackle.Outcome.FUMBLE).is_true()
	_defense_driver.tackle = null
	assert_int(_defense_driver._resolve_strip(role, carrier, tackler)).is_equal(Tackle.Outcome.NONE)


func test_human_qb_crossing_los_triggers_run_defense_with_active_offense_driver() -> void:
	_ball.human_team = OFFENSE
	_line_up(SLANT_FLAT, COVER_3)
	var qb: PlayerController = _offense[&"QB"]
	qb.human_controlled = true
	assert_bool(_offense_driver.active).is_true()
	_snap()
	_run(2)
	assert_bool(_defense_driver.view.qb_scrambling).is_false()
	for b in _defense_driver.coordinator.brains:
		if b is ZoneAI:
			assert_int(b.state).is_equal(DefenderAI.State.ASSIGNMENT)

	# Human QB scrambles past LOS (away from blitzers so he isn't tackled before reaction_delay_s).
	qb.global_position = LiveBallPort.yd_to_world(Vector2(-12.0, LOS + 2.0), _arena)
	_run(25)
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)
	assert_bool(_defense_driver.view.qb_scrambling).is_true()
	var pursuing := 0
	for b in _defense_driver.coordinator.brains:
		if b is ZoneAI and b.state == DefenderAI.State.PURSUE:
			pursuing += 1
	assert_int(pursuing).is_greater(0)


# --- Press jam ---

## Presses off, for tests that place bodies by hand.
func _no_press() -> void:
	_defense_driver.press.tuning = _defense_driver.press.tuning.duplicate()
	_defense_driver.press.tuning.press_chance = 0.0


func test_man_defenders_in_range_jam_their_receivers_at_the_snap() -> void:
	_line_up(SLANT_FLAT, COVER_1)
	_defense_driver.press.tuning = _defense_driver.press.tuning.duplicate()
	_defense_driver.press.tuning.press_chance = 1.0
	var jams: Array = []
	_defense_driver.press.jam_started.connect(func(d: PlayerController, r: PlayerController, _h: float) -> void:
		jams.append([d, r]))
	_snap()
	for pair: Array in jams:
		assert_float((pair[0] as PlayerController).global_position.distance_to((pair[1] as PlayerController).global_position)).is_less(2.4)
	_run(30)
	assert_int(jams.size()).is_greater(0)


func test_a_ball_knocked_up_live_draws_the_nearest_players_of_both_teams() -> void:
	# #866: a pass popped up off a hand is anyone's ball until it comes down.
	_line_up(SLANT_FLAT, COVER_3)
	_snap()
	_run(20)
	var from := Vector3(0, 2.0, _ball.global_position.z + 6.0)
	var gravity := _ball.pass_tuning.ball_gravity()
	_ball.launch_solved_pass(from, Vector3(1.0, 4.0, 1.0), gravity, 1.0)
	_ball.set("_tipped", true)
	assert_bool(_ball.is_tipped()).is_true()
	var spot := _ball.position_in(_ball.flight_time_left())
	_step_drivers()
	for team: Dictionary in [_offense, _defense]:
		var nearest: PlayerController = null
		for body: PlayerController in team.values():
			if nearest == null or Vector2(body.global_position.x - spot.x, body.global_position.z - spot.z).length() \
					< Vector2(nearest.global_position.x - spot.x, nearest.global_position.z - spot.z).length():
				nearest = body
		assert_float(_toward(nearest, spot).dot(nearest.move_command)).is_greater(0.99)


func test_player_data_ratings_flow_to_coordinators_and_overrides_win() -> void:
	_line_up(SLANT_FLAT, COVER_3)
	var wr: PlayerController = _offense[&"WR1"]
	var qb: PlayerController = _offense[&"QB"]
	var cb: PlayerController = _defense[&"CB1"]
	var lb: PlayerController = _defense[&"LB1"]

	var wr_data := PlayerData.new()
	wr_data.speed = 99
	wr_data.catching = 93
	wr_data.awareness = 88
	wr.player_data = wr_data

	var qb_data := PlayerData.new()
	qb_data.throw_power = 95
	qb_data.awareness = 91
	qb.player_data = qb_data

	var cb_data := PlayerData.new()
	cb_data.speed = 99
	cb_data.tackling = 84
	cb_data.hit_power = 79
	cb_data.weight_lb = 190
	cb.player_data = cb_data

	var lb_data := PlayerData.new()
	lb_data.tackling = 72
	lb_data.hit_power = 96
	lb_data.weight_lb = 245
	lb.player_data = lb_data

	_offense_driver.ratings = {&"QB": {"awareness": 55.0}}
	_defense_driver.ratings = {&"LB1": {"hit_power": 44.0}}
	assert_bool(_offense_driver.prepare()).is_true()
	assert_bool(_defense_driver.prepare()).is_true()

	var wr_brain: PlayerBrain = _offense_driver.coordinator.brains[&"WR1"]
	var expected_wr_speed := wr.rating_mapping.top_speed_mps(wr_data, wr.tuning.top_speed_mps) / ArenaData.YARDS_TO_METERS
	assert_float(wr_brain.speed_yd_s).is_equal_approx(expected_wr_speed, 0.001)
	assert_float(wr_brain.catching).is_equal_approx(93.0, 0.001)
	assert_float(wr_brain.awareness).is_equal_approx(88.0, 0.001)
	assert_int(_offense_driver.coordinator.qb_throw_power).is_equal(95)
	assert_float(_offense_driver.coordinator.qb.awareness).is_equal_approx(55.0, 0.001)

	var cb_brain: DefenderAI = null
	var lb_brain: DefenderAI = null
	for b in _defense_driver.coordinator.brains:
		if b.role == &"CB1":
			cb_brain = b
		elif b.role == &"LB1":
			lb_brain = b
	var expected_cb_speed := cb.rating_mapping.top_speed_mps(cb_data, cb.tuning.top_speed_mps) / ArenaData.YARDS_TO_METERS
	assert_float(cb_brain.speed_yd_s).is_equal_approx(expected_cb_speed, 0.001)
	assert_float(cb_brain.tackling).is_equal_approx(84.0, 0.001)
	assert_float(cb_brain.hit_power).is_equal_approx(79.0, 0.001)
	assert_float(cb_brain.mass_kg).is_equal_approx(cb_data.mass_kg(), 0.001)
	assert_float(lb_brain.tackling).is_equal_approx(72.0, 0.001)
	assert_float(lb_brain.hit_power).is_equal_approx(44.0, 0.001)
	assert_float(lb_brain.mass_kg).is_equal_approx(lb_data.mass_kg(), 0.001)


func test_blocked_defender_at_rest_tackles_with_body_speed_not_planned_velocity() -> void:
	_line_up(INSIDE_ZONE, COVER_1, true)
	_snap()
	var coord := _defense_driver.coordinator
	var carrier_body: PlayerController = _offense[&"HB"]
	var def_role: StringName = coord.brains[0].role
	var def_body: PlayerController = _defense[def_role]
	_ball.give_to(carrier_body)
	carrier_body.global_position = LiveBallPort.yd_to_world(Vector2(0.0, LOS + 1.0), _arena)
	carrier_body.velocity = Vector3.ZERO
	def_body.global_position = LiveBallPort.yd_to_world(Vector2(0.0, LOS + 1.4), _arena)
	def_body.velocity = Vector3.ZERO
	coord.elapsed_s = 1.0
	coord._ctx.run_started_s = -10.0
	var b := coord.brains[0]
	b.velocity_yd = Vector2(0.0, -9.0)
	var seen_speeds: Array[float] = []
	var orig := coord.tackle_resolver
	coord.tackle_resolver = func(role: StringName, c: TackleParticipant, t: TackleParticipant, att: Tackle.Attempt) -> Tackle.Outcome:
		seen_speeds.append(t.speed_mps)
		return orig.call(role, c, t, att)
	_defense_driver._sync_brains()
	assert_bool(b.has_body_velocity).is_true()
	assert_vector(b.body_velocity_yd).is_equal(Vector2.ZERO)
	coord.step_view(STEP, _defense_driver._fill_view())
	assert_int(seen_speeds.size()).is_greater(0)
	assert_float(seen_speeds[0]).is_equal_approx(0.0, 0.0001)
