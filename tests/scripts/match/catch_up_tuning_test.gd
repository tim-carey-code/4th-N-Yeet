# Tests for CatchUpTuning, MatchSetup.arcade_catch_up, Tackle & Ball hooks (issue #480).
extends GdUnitTestSuite

const TUNING_PATH := "res://data/rules/catch_up_tuning.tres"
const DEFAULTS_PATH := "res://data/settings/default_settings.tres"
const SIM_7V7_PATH := "res://data/sim/sim_7v7.tres"
const TACKLE_TUNING_PATH := "res://data/rules/tackle_tuning.tres"
const EventsScript := preload("res://scripts/autoload/events.gd")

var _nodes: Array[Node] = []


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func test_shipped_tuning_loads_and_validates() -> void:
	var tuning := load(TUNING_PATH) as CatchUpTuning
	assert_object(tuning).is_not_null()
	assert_array(tuning.validate()).is_empty()
	assert_int(tuning.min_deficit_points).is_greater(0)
	assert_int(tuning.max_deficit_points).is_greater_equal(tuning.min_deficit_points)


func test_script_defaults_are_zero_and_valid() -> void:
	var tuning := CatchUpTuning.new()
	assert_int(tuning.min_deficit_points).is_equal(0)
	assert_int(tuning.max_deficit_points).is_equal(0)
	assert_float(tuning.max_break_tackle_bonus).is_equal(0.0)
	assert_float(tuning.max_fumble_reduction).is_equal(0.0)
	assert_float(tuning.max_catch_bonus).is_equal(0.0)
	assert_float(tuning.max_def_fumble_bonus).is_equal(0.0)
	assert_float(tuning.max_def_breakup_bonus).is_equal(0.0)
	assert_array(tuning.validate()).is_empty()


func test_validate_catches_bad_values() -> void:
	var tuning := CatchUpTuning.new()
	tuning.min_deficit_points = -1
	assert_array(tuning.validate()).is_not_empty()

	tuning = CatchUpTuning.new()
	tuning.min_deficit_points = 14
	tuning.max_deficit_points = 7
	assert_array(tuning.validate()).is_not_empty()

	tuning = CatchUpTuning.new()
	tuning.max_break_tackle_bonus = -0.1
	assert_array(tuning.validate()).is_not_empty()

	tuning = CatchUpTuning.new()
	tuning.max_fumble_reduction = 1.5
	assert_array(tuning.validate()).is_not_empty()


func test_defaults_have_arcade_catch_up_off() -> void:
	var setup := MatchSetup.new()
	assert_bool(setup.arcade_catch_up).is_false()
	var sim_cfg := SimConfig.new()
	assert_bool(sim_cfg.arcade_catch_up).is_false()
	var shipped_sim := load(SIM_7V7_PATH) as SimConfig
	assert_object(shipped_sim).is_not_null()
	assert_bool(shipped_sim.arcade_catch_up).is_false()
	var defaults := load(DEFAULTS_PATH) as SettingsDefaults
	assert_object(defaults).is_not_null()
	assert_bool(defaults.values[&"gameplay"][&"arcade_catch_up"]).is_false()


func test_zero_effect_when_disabled() -> void:
	var tuning := load(TUNING_PATH) as CatchUpTuning
	var mods := tuning.modifiers_for(false, 0, 35)
	assert_float(mods["factor"]).is_equal(0.0)
	assert_float(mods["break_tackle_scale"]).is_equal(1.0)
	assert_float(mods["offense_fumble_scale"]).is_equal(1.0)
	assert_float(mods["offense_catch_scale"]).is_equal(1.0)
	assert_float(mods["defense_fumble_scale"]).is_equal(1.0)
	assert_float(mods["defense_breakup_scale"]).is_equal(1.0)


func test_zero_effect_when_tied_leading_or_below_threshold() -> void:
	var tuning := load(TUNING_PATH) as CatchUpTuning
	for scores: Array in [[14, 14], [21, 7], [10, 10 + tuning.min_deficit_points - 1]]:
		var mods := tuning.modifiers_for(true, int(scores[0]), int(scores[1]))
		assert_float(mods["factor"]).is_equal(0.0)
		assert_float(mods["break_tackle_scale"]).is_equal(1.0)
		assert_float(mods["offense_fumble_scale"]).is_equal(1.0)
		assert_float(mods["offense_catch_scale"]).is_equal(1.0)
		assert_float(mods["defense_fumble_scale"]).is_equal(1.0)
		assert_float(mods["defense_breakup_scale"]).is_equal(1.0)


func test_clamped_scaling_when_enabled() -> void:
	var tuning := load(TUNING_PATH) as CatchUpTuning
	var at_min := tuning.modifiers_for(true, 0, tuning.min_deficit_points)
	var at_mid := tuning.modifiers_for(true, 0, 14)
	var at_max := tuning.modifiers_for(true, 0, tuning.max_deficit_points)
	var above_max := tuning.modifiers_for(true, 0, tuning.max_deficit_points + 28)

	assert_float(at_min["factor"]).is_greater(0.0)
	assert_float(at_mid["factor"]).is_greater(float(at_min["factor"]))
	assert_float(at_max["factor"]).is_equal(1.0)
	assert_float(above_max["factor"]).is_equal(1.0)

	assert_float(at_max["break_tackle_scale"]).is_equal_approx(1.0 + tuning.max_break_tackle_bonus, 0.0001)
	assert_float(above_max["break_tackle_scale"]).is_equal_approx(float(at_max["break_tackle_scale"]), 0.0001)
	assert_float(at_max["offense_fumble_scale"]).is_equal_approx(1.0 - tuning.max_fumble_reduction, 0.0001)
	assert_float(above_max["offense_fumble_scale"]).is_equal_approx(float(at_max["offense_fumble_scale"]), 0.0001)
	assert_float(at_max["offense_catch_scale"]).is_equal_approx(1.0 + tuning.max_catch_bonus, 0.0001)
	assert_float(at_max["defense_fumble_scale"]).is_equal_approx(1.0 + tuning.max_def_fumble_bonus, 0.0001)
	assert_float(at_max["defense_breakup_scale"]).is_equal_approx(1.0 - tuning.max_def_breakup_bonus, 0.0001)


func test_tackle_zero_effect_when_off_and_assist_when_on() -> void:
	var bus := EventsScript.new()
	_nodes.append(bus)
	var msm := MatchStateMachine.new()
	msm.events = bus
	add_child(msm)
	_nodes.append(msm)
	var tackle := Tackle.new()
	tackle.events = bus
	tackle.tuning = (load(TACKLE_TUNING_PATH) as TackleTuning).duplicate()
	add_child(tackle)
	_nodes.append(tackle)
	var carrier_node := Node3D.new()
	var tackler_node := Node3D.new()
	add_child(carrier_node)
	add_child(tackler_node)
	_nodes.append(carrier_node)
	_nodes.append(tackler_node)
	tackle.team_of = func(n: Node3D) -> int: return 0 if n == carrier_node else 1

	var carrier := TackleParticipant.create(90.0, 7.0, 60.0, 70.0, 70.0, 70.0)
	var tackler := TackleParticipant.create(95.0, 7.0, 60.0, 70.0, 75.0, 75.0)

	var baseline := _run_tackle_trials(msm, bus, tackle, carrier_node, carrier, tackler_node, tackler, 200)
	# Explicitly reset to 1.0 (off) and re-run with same seed: must be 100% identical.
	tackle.catch_up_break_tackle_scales = [1.0, 1.0]
	tackle.catch_up_offense_fumble_scales = [1.0, 1.0]
	tackle.catch_up_defense_fumble_scales = [1.0, 1.0]
	var off_run := _run_tackle_trials(msm, bus, tackle, carrier_node, carrier, tackler_node, tackler, 200)
	assert_array(off_run).is_equal(baseline)

	# With catch-up enabled for team 0, broken tackles increase.
	tackle.catch_up_break_tackle_scales = [1.25, 1.0]
	var on_run := _run_tackle_trials(msm, bus, tackle, carrier_node, carrier, tackler_node, tackler, 200)
	var base_broken := baseline.count(Tackle.Outcome.BROKEN_TACKLE)
	var on_broken := on_run.count(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(on_broken).is_greater(base_broken)


func test_ball_effective_catch_scale() -> void:
	var ball := Ball.new()
	_nodes.append(ball)
	ball.team = 0
	ball.catch_chance_scale = 0.9
	assert_float(ball._effective_catch_scale()).is_equal_approx(0.9, 0.0001)
	ball.catch_up_catch_scales = [1.08, 0.90]
	assert_float(ball._effective_catch_scale()).is_equal_approx(0.9 * 1.08, 0.0001)
	ball.team = 1
	assert_float(ball._effective_catch_scale()).is_equal_approx(0.9 * 0.90, 0.0001)


func _run_tackle_trials(msm: MatchStateMachine, bus: Node, tackle: Tackle,
		c_node: Node3D, c: TackleParticipant, t_node: Node3D, t: TackleParticipant,
		count: int) -> Array[int]:
	tackle.rng.seed = 4242
	tackle.fumble_rng.seed = 9999
	var outcomes: Array[int] = []
	for i in count:
		if msm.get_phase() == MatchStateMachine.Phase.NONE:
			msm.start_match()
		elif msm.get_phase() == MatchStateMachine.Phase.WHISTLE:
			bus.match_play_outcome_decided.emit(MatchStateMachine.Outcome.NORMAL)
		if msm.get_phase() == MatchStateMachine.Phase.PLAY_CALL:
			msm.lock_play_calls()
			msm.snap_ball()
		outcomes.append(tackle.attempt_tackle(c_node, c, t_node, t, Tackle.Attempt.WRAP))
	return outcomes
