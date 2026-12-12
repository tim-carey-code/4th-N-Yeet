# Tests for live AI defenders using the 3-phase active tackle lunge (issue #579).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const ARENA := "res://data/arenas/capsule_7v7.tres"
const INSIDE_ZONE := "res://data/plays/offense/inside_zone.tres"
const COVER_3 := "res://data/plays/defense/cover_3.tres"
const OFFENSE := 0
const DEFENSE := 1
const STEP := 1.0 / 60.0
const LOS := 25.0

var _bus: Node
var _msm: MatchStateMachine
var _ball: Ball
var _tackle: Tackle
var _defense_driver: AIDefenseDriver
var _arena: ArenaData
var _nodes: Array[Node] = []
var _offense: Dictionary[StringName, PlayerController] = {}
var _defense: Dictionary[StringName, PlayerController] = {}
var _downs: Array = []
var _resolved: Array = []


func before_test() -> void:
	await get_tree().physics_frame
	_downs.clear()
	_resolved.clear()
	_offense.clear()
	_defense.clear()
	_arena = load(ARENA)
	_bus = EventsScript.new()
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
	var t := (_tackle.tuning as TackleTuning).duplicate() as TackleTuning
	t.broken_tackle_base = 0.0
	t.stumble_base = 0.0
	t.wrap_base = 1.0
	t.big_hit_base = 0.0
	t.broken_tackle_shift = 0.0
	t.stumble_shift = 0.0
	t.wrap_shift = 0.0
	t.big_hit_shift = 0.0
	t.big_hit_attempt_whiff_bonus = 0.0
	t.dive_attempt_whiff_bonus = 0.0
	t.wrap_fumble_chance = 0.0
	t.big_hit_fumble_chance = 0.0
	t.lunge_windup_s = 0.1
	t.lunge_active_s = 0.25
	t.lunge_speed_mps = 11.0
	t.lunge_whiff_recover_s = 0.5
	t.lunge_whiff_speed_scale = 0.35
	t.lunge_reach_m = 1.6
	t.dive_tackle_cooldown_s = 1.5
	_tackle.tuning = t
	add_child(_tackle)
	_tackle.carrier_down.connect(func(c: Node3D, o: int) -> void: _downs.append([c, o]))
	_tackle.tackle_resolved.connect(func(c: Node3D, d: Node3D, o: int) -> void: _resolved.append([c, d, o]))


func after_test() -> void:
	for n in [_defense_driver] + _nodes + [_tackle, _ball, _msm]:
		if n != null and is_instance_valid(n) and n.get_parent() != null:
			n.get_parent().remove_child(n)
			n.free()
	_defense_driver = null
	_nodes.clear()
	_bus.free()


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
	p.collision_layer = 0
	p.collision_mask = 0
	p.global_position = LiveBallPort.yd_to_world(at_yd, _arena)
	_nodes.append(p)
	return p


func _setup_live_play() -> Array:
	var o: Play = load(INSIDE_ZONE)
	for slot: FormationSlot in o.formation.slots:
		_offense[slot.role] = _player(OFFENSE, Formation.to_field(slot.offset_yd, LOS, 1, 0.0), true)
	var d: Play = load(COVER_3)
	for slot: FormationSlot in d.formation.slots:
		_defense[slot.role] = _player(DEFENSE, Formation.to_field(slot.offset_yd, LOS, -1, 0.0), false)
	_defense_driver = AIDefenseDriver.new()
	_defense_driver.events = _bus
	add_child(_defense_driver)
	_defense_driver.set_physics_process(false)
	var dt := (load("res://data/difficulty/defense_ai_default.tres") as DefenseAITuning).duplicate() as DefenseAITuning
	dt.missed_tackle_recover_s = 0.45
	dt.reaction_delay_s = 0.0
	assert_bool(_defense_driver.setup(d, _arena, dt, _ball, _defense, _offense, o,
			DEFENSE, LOS, 1, _tackle, 0.0, 5)).is_true()
	var carrier: PlayerController = _offense[&"HB"]
	_ball.team = OFFENSE
	_ball.give_to(carrier)
	_msm.start_match()
	_msm.lock_play_calls()
	_msm.snap_ball()
	# Isolate one AI defender and move everyone else far away.
	var defender_role: StringName = _defense.keys()[0]
	var defender: PlayerController = _defense[defender_role]
	for role: StringName in _defense:
		if role != defender_role:
			_defense[role].global_position = Vector3(-50.0, 0.0, 50.0)
	var brain: DefenderAI = null
	for b in _defense_driver.coordinator.brains:
		if b.role == defender_role:
			brain = b
			break
	return [carrier, defender, defender_role, brain]


func _step_live(frames: int, each_frame := Callable()) -> void:
	for _i in frames:
		if _msm.get_phase() != MatchStateMachine.Phase.LIVE:
			return
		if each_frame.is_valid():
			each_frame.call()
		_defense_driver.step(STEP)
		for body: PlayerController in _offense.values() + _defense.values():
			body.physics_step(STEP)
		_ball.advance(STEP)


func test_ai_defender_dive_triggers_active_tackle_lunge_instead_of_instant_tackle() -> void:
	var setup := _setup_live_play()
	var carrier: PlayerController = setup[0]
	var defender: PlayerController = setup[1]
	# Place defender in dive range (1.6 yd = 1.463 m, between wrap_range_yd 1.2 and dive_range_yd 2.0)
	# with low closing speed (carrier moving away slightly faster than defender closes).
	var dive_dist_m := 1.6 * ArenaData.YARDS_TO_METERS
	defender.global_position = Vector3(0.0, 0.0, 0.0)
	carrier.global_position = Vector3(0.0, 0.0, dive_dist_m)
	carrier.velocity = Vector3(0.0, 0.0, 8.0)

	_defense_driver.step(STEP)

	assert_array(_resolved).is_empty()
	assert_array(_downs).is_empty()
	assert_bool(defender.is_in_tackle_lunge()).is_true()
	assert_bool(defender.is_lunging()).is_true()
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.WINDUP)

	# While lunging, AIDefenseDriver must not overwrite defender.move_command.
	var sentinel := Vector3(0.25, 0.0, 0.5)
	defender.move_command = sentinel
	carrier.global_position = Vector3(4.0, 0.0, dive_dist_m)
	_defense_driver.step(STEP)
	assert_vector(defender.move_command).is_equal(sentinel)
	assert_bool(defender.swat_command).is_false()


func test_ai_defender_wrap_outside_wrap_range_triggers_lunge_and_uses_wrap_cooldown() -> void:
	var setup := _setup_live_play()
	var carrier: PlayerController = setup[0]
	var defender: PlayerController = setup[1]
	var role: StringName = setup[2]
	var brain: DefenderAI = setup[3]

	defender.global_position = Vector3(0.0, 0.0, 0.0)
	carrier.global_position = Vector3(0.0, 0.0, 1.6 * ArenaData.YARDS_TO_METERS)
	_defense_driver.step(STEP)
	# Reset lunge if step already started a dive so we can test direct WRAP outside wrap_range_yd.
	defender._reset_tackle_lunge()
	brain.recover_s = 0.0

	var cp := TackleParticipant.new()
	var tp := TackleParticipant.new()
	var outcome := _defense_driver._resolve_tackle(role, cp, tp, Tackle.Attempt.WRAP)
	assert_int(outcome).is_equal(Tackle.Outcome.NONE)
	assert_bool(defender.is_in_tackle_lunge()).is_true()
	assert_array(_resolved).is_empty()

	# Move carrier far away so the wrap lunge whiffs.
	carrier.global_position = Vector3(12.0, 0.0, 0.0)
	_step_live(25)
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.RECOVER)
	# Wrap lunge miss uses missed_tackle_recover_s (0.45s), not dive_tackle_cooldown_s (1.5s).
	assert_float(brain.recover_s).is_greater(0.0)
	assert_float(brain.recover_s).is_less_equal(_defense_driver.tuning.missed_tackle_recover_s + 0.01)


func test_mid_lunge_ai_defender_does_not_double_trigger_instant_tackle() -> void:
	var setup := _setup_live_play()
	var carrier: PlayerController = setup[0]
	var defender: PlayerController = setup[1]
	var role: StringName = setup[2]

	defender.global_position = Vector3(0.0, 0.0, 0.0)
	carrier.global_position = Vector3(0.0, 0.0, 0.4)
	assert_bool(defender.start_tackle_lunge(Vector3(0, 0, 1), carrier, _tackle,
			_defense_driver.tuning, Tackle.Attempt.DIVE)).is_true()
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.WINDUP)

	# Carrier is point-blank (0.4 m <= wrap_range_yd), but defender is winding up a lunge:
	# AIDefenseDriver must NOT fire an instant tackle while in lunge.
	for _i in 3:
		_defense_driver.step(STEP)
		assert_array(_resolved).is_empty()
		assert_array(_downs).is_empty()
		var cp := TackleParticipant.new()
		var tp := TackleParticipant.new()
		assert_int(_defense_driver._resolve_tackle(role, cp, tp, Tackle.Attempt.WRAP)).is_equal(Tackle.Outcome.NONE)

	# Also verify during whiff RECOVER phase: point-blank carrier does not bypass whiff recovery.
	carrier.global_position = Vector3(12.0, 0.0, 0.0)
	for _i in 24:
		defender.physics_step(STEP)
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.RECOVER)
	carrier.global_position = defender.global_position + Vector3(0.4, 0.0, 0.0)
	_defense_driver.step(STEP)
	assert_array(_resolved).is_empty()
	assert_array(_downs).is_empty()


func test_ai_lunge_whiff_when_carrier_jukes_flies_past_enters_recover_and_sets_brain_cooldown() -> void:
	var setup := _setup_live_play()
	var carrier: PlayerController = setup[0]
	var defender: PlayerController = setup[1]
	var brain: DefenderAI = setup[3]

	var dive_dist_m := 1.6 * ArenaData.YARDS_TO_METERS
	defender.global_position = Vector3(0.0, 0.0, 0.0)
	carrier.global_position = Vector3(0.0, 0.0, dive_dist_m)
	carrier.velocity = Vector3(0.0, 0.0, 8.0)

	# Frame 1: AI defender initiates dive lunge aimed along +Z.
	_defense_driver.step(STEP)
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.WINDUP)

	# Carrier jukes/sidesteps far to the side out of the lunge vector.
	carrier.global_position = Vector3(5.0, 0.0, dive_dist_m)
	carrier.velocity = Vector3(6.0, 0.0, 0.0)

	# Step through wind-up (0.1s = 6 frames) into ACTIVE lunge.
	_step_live(7)
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.ACTIVE)
	assert_float(defender.velocity.z).is_equal_approx(_tackle.tuning.lunge_speed_mps, 0.05)
	assert_float(defender.velocity.x).is_equal_approx(0.0, 0.05)

	# Step through ACTIVE phase (0.25s = 15 frames) -> defender flies past along +Z and whiffs.
	_step_live(16)
	assert_float(defender.global_position.z).is_greater(dive_dist_m)
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.RECOVER)
	assert_bool(defender.is_lunge_recovering()).is_true()
	assert_array(_downs).is_empty()
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.LIVE)
	# Brain recover_s must reflect dive_tackle_cooldown_s (1.5s).
	assert_float(brain.recover_s).is_greater(1.2)
	assert_float(brain.recover_s).is_less_equal(_tackle.tuning.dive_tackle_cooldown_s + 0.01)


func test_ai_lunge_connects_in_range_and_resolves_cleanly_through_tackle() -> void:
	var setup := _setup_live_play()
	var carrier: PlayerController = setup[0]
	var defender: PlayerController = setup[1]
	var role: StringName = setup[2]

	var dive_dist_m := 1.6 * ArenaData.YARDS_TO_METERS
	defender.global_position = Vector3(0.0, 0.0, 0.0)
	carrier.global_position = Vector3(0.0, 0.0, dive_dist_m)
	carrier.velocity = Vector3(0.0, 0.0, 8.0)

	# Frame 1: triggers dive lunge (wind-up), no instant tackle.
	_defense_driver.step(STEP)
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.WINDUP)
	assert_array(_resolved).is_empty()

	# Carrier stays directly in the lunge path; active lunge closes into lunge_reach_m and connects.
	carrier.velocity = Vector3.ZERO
	_step_live(20)

	assert_int(_resolved.size()).is_equal(1)
	assert_object(_resolved[0][0]).is_same(carrier)
	assert_object(_resolved[0][1]).is_same(defender)
	assert_int(_downs.size()).is_equal(1)
	assert_int(_msm.get_phase()).is_equal(MatchStateMachine.Phase.WHISTLE)
	assert_int(_defense_driver.coordinator.status).is_equal(DefenseCoordinator.Status.TACKLED)
	assert_str(String(_defense_driver.coordinator.tackled_by_role)).is_equal(String(role))
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.NONE)


func test_ai_lunge_broken_tackle_sets_brain_recover_s_without_double_resolving() -> void:
	var setup := _setup_live_play()
	var carrier: PlayerController = setup[0]
	var defender: PlayerController = setup[1]
	var brain: DefenderAI = setup[3]

	# Force BROKEN_TACKLE so lunge contact fails to down the carrier.
	_tackle.tuning.broken_tackle_base = 1.0
	_tackle.tuning.wrap_base = 0.0

	var dive_dist_m := 1.6 * ArenaData.YARDS_TO_METERS
	defender.global_position = Vector3(0.0, 0.0, 0.0)
	carrier.global_position = Vector3(0.0, 0.0, dive_dist_m)
	carrier.velocity = Vector3(0.0, 0.0, 8.0)

	_defense_driver.step(STEP)
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.WINDUP)

	carrier.velocity = Vector3.ZERO
	_step_live(25)

	assert_int(_resolved.size()).is_equal(1)
	assert_int(_resolved[0][2]).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_array(_downs).is_empty()
	assert_int(defender.lunge_phase).is_equal(PlayerController.LungePhase.RECOVER)
	assert_float(brain.recover_s).is_greater(1.0)


func test_lunge_miss_signal_not_duplicated_across_multiple_lunges() -> void:
	var setup := _setup_live_play()
	var carrier: PlayerController = setup[0]
	var defender: PlayerController = setup[1]
	var role: StringName = setup[2]

	defender.global_position = Vector3(0.0, 0.0, 0.0)
	carrier.global_position = Vector3(0.0, 0.0, 1.6 * ArenaData.YARDS_TO_METERS)
	_defense_driver.step(STEP)

	var cp := TackleParticipant.new()
	var tp := TackleParticipant.new()
	for _i in 3:
		defender._reset_tackle_lunge()
		_defense_driver._resolve_tackle(role, cp, tp, Tackle.Attempt.DIVE)
	var conns := defender.tackle_lunge_missed.get_connections()
	assert_int(conns.size()).is_equal(1)


func test_lunge_disabled_when_lunge_active_s_is_zero_resolves_immediately() -> void:
	var setup := _setup_live_play()
	var carrier: PlayerController = setup[0]
	var defender: PlayerController = setup[1]

	_tackle.tuning.lunge_active_s = 0.0
	defender.global_position = Vector3(0.0, 0.0, 0.0)
	carrier.global_position = Vector3(0.0, 0.0, 1.6 * ArenaData.YARDS_TO_METERS)
	carrier.velocity = Vector3(0.0, 0.0, 8.0)

	_defense_driver.step(STEP)
	assert_bool(defender.is_in_tackle_lunge()).is_false()
	assert_int(_downs.size()).is_equal(1)
