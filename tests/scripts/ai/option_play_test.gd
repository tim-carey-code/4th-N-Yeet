# Tests for the option run plays and the QB's pitch read (issue #477).
extends GdUnitTestSuite

const MATCH_SETUP := preload("res://data/match/capsule_match.tres")
const PLAYS := [
	preload("res://data/plays/offense/speed_option.tres"),
	preload("res://data/plays/offense/spread_option.tres"),
	preload("res://data/plays/offense/trips_option.tres"),
]
const DT := 0.05


func _tuning() -> OffenseAITuning:
	var t := MATCH_SETUP.offense_ai.duplicate() as OffenseAITuning
	t.qb_read_accuracy = 1.0  # a sure read, so the tests are not about the dice
	return t


func _coord(play: Play, human := false) -> OffenseCoordinator:
	var coord := OffenseCoordinator.new()
	coord.human_qb = human
	assert_bool(coord.setup(play, MATCH_SETUP.arena, _tuning(), 20.0, 1, 0.0, 7)).is_true()
	coord.snap()
	return coord


## One step with a defender placed relative to the QB (offset in yards, x toward the pitch side).
func _step_with_defender(coord: OffenseCoordinator, from_qb: Vector2, from_back := false) -> void:
	var anchor := coord.brains[&"HB"].position_yd if from_back else coord.qb.position_yd
	var d := anchor + Vector2(from_qb.x * coord.qb.option_side, from_qb.y * float(coord.attack_dir))
	coord.step(DT, [d] as Array[Vector2])


func test_shipped_option_plays_are_valid_and_flip() -> void:
	for play: Play in PLAYS:
		assert_bool(play.is_option_play).is_true()
		assert_array(Array(play.validate())).is_empty()
		assert_bool(play.flipped().is_option_play).is_true()
		assert_array(Array(play.flipped().validate())).is_empty()
		assert_array(Array(play.validate(7))).is_empty()


func test_option_validation_catches_mistakes() -> void:
	var bad := (PLAYS[0] as Play).duplicate() as Play
	bad.category = Play.Category.SHORT
	assert_int(bad.validate().size()).is_greater(0)
	bad = (PLAYS[0] as Play).duplicate() as Play
	bad.is_toss_play = true
	assert_int(bad.validate().size()).is_greater(0)
	bad = (PLAYS[0] as Play).duplicate() as Play
	bad.assignments = bad.assignments.filter(
		func(a: PlayAssignment) -> bool: return a.kind != PlayAssignment.Kind.CARRY)
	assert_int(bad.validate().size()).is_greater(0)


func test_option_tuning_validation() -> void:
	var t := _tuning()
	assert_array(Array(t.validate())).is_empty()
	t.option_commit_yd = 0.0
	t.option_pitch_depth_yd = -1.0
	t.option_back_speed_scale = 0.5
	assert_int(t.validate().size()).is_equal(3)


func test_the_back_trails_outside_and_behind_the_qb_until_the_decision() -> void:
	for play: Play in PLAYS:
		var coord := _coord(play)
		var side := coord.qb.option_side
		for i in 22:
			coord.step(DT, [] as Array[Vector2])
		var back := coord.brains[&"HB"].position_yd
		var qb := coord.qb.position_yd
		assert_int(coord.qb.last_decision).override_failure_message(play.display_name).is_equal(QBAI.Decision.NONE)
		assert_float((back.x - qb.x) * side).override_failure_message(play.display_name).is_between(2.0, 5.0)
		assert_float((qb.y - back.y) * float(coord.attack_dir)).override_failure_message(play.display_name).is_between(-0.5, 3.0)


func test_a_defender_crashing_on_the_qb_gets_the_pitch() -> void:
	var coord := _coord(PLAYS[0])
	for i in 4:
		_step_with_defender(coord, Vector2(1.5, 1.0))
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.TOSS)
	assert_str(String(coord.ball_carrier_role)).is_equal("HB")
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.LATERAL_RUNNING)


func test_a_defender_widening_to_the_back_gets_a_keep() -> void:
	var coord := _coord(PLAYS[0])
	for i in 12:  # the back swings into the pitch spot first
		coord.step(DT, [] as Array[Vector2])
	for i in 4:
		_step_with_defender(coord, Vector2(1.5, 0.5), true)
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.SCRAMBLE)
	assert_str(String(coord.ball_carrier_role)).is_equal("QB")
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.QB_SCRAMBLING)


func test_nobody_to_read_keeps_it_when_the_clock_runs_out() -> void:
	var coord := _coord(PLAYS[1])
	var steps := ceili(coord.tuning.option_max_read_s / DT) + 2
	for i in steps:
		coord.step(DT, [] as Array[Vector2])
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.SCRAMBLE)


func test_a_missed_read_takes_the_wrong_choice() -> void:
	var coord := OffenseCoordinator.new()
	var t := _tuning()
	t.qb_read_accuracy = 0.0
	assert_bool(coord.setup(PLAYS[0], MATCH_SETUP.arena, t, 20.0, 1, 0.0, 7)).is_true()
	coord.snap()
	for i in 4:
		_step_with_defender(coord, Vector2(1.5, 1.0))
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.SCRAMBLE)


func test_a_human_qb_decides_nothing_and_keeps_the_stick_from_the_snap() -> void:
	var coord := _coord(PLAYS[0], true)
	assert_bool(coord.handoff_pending()).is_false()
	for i in 60:
		_step_with_defender(coord, Vector2(1.0, 0.5))
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.NONE)
	assert_str(String(coord.ball_carrier_role)).is_equal("QB")


func test_the_pitch_back_runs_on_past_the_qb_after_the_toss() -> void:
	var coord := _coord(PLAYS[0])
	for i in 4:
		_step_with_defender(coord, Vector2(1.5, 1.0))
	var start_y := coord.brains[&"HB"].position_yd.y
	for i in 30:
		coord.step(DT, [] as Array[Vector2])
	assert_float((coord.brains[&"HB"].position_yd.y - start_y) * float(coord.attack_dir)).is_greater(3.0)


func test_option_plays_count_as_qb_runs_for_the_spy_tendency() -> void:
	for play: Play in PLAYS:
		assert_bool(play.is_qb_run).override_failure_message(play.display_name).is_true()


func test_the_pitch_back_never_trails_outside_the_walls() -> void:
	var coord := _coord(PLAYS[0])
	var limit := coord.arena.field_width_yd / 2.0 + coord.arena.apron_yd - 1.0
	coord.qb.position_yd = Vector2(limit + 0.5, coord.qb.position_yd.y)
	for i in 30:
		coord.step(DT, [] as Array[Vector2])
	assert_float(absf(coord.brains[&"HB"].position_yd.x)).is_less_equal(limit + 0.2)
