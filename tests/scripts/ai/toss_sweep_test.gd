# Tests for Toss Sweep designed pitch mechanic (issue #384).
extends GdUnitTestSuite

const TOSS_PLAY := preload("res://data/plays/offense/toss_sweep.tres")
const MATCH_SETUP := preload("res://data/match/capsule_match.tres")
const LAT_TUNING := preload("res://data/rules/lateral_tuning.tres")


func test_shipped_lateral_tuning_and_toss_play_are_valid() -> void:
	assert_array(Array(LAT_TUNING.validate())).is_empty()
	assert_bool(TOSS_PLAY.is_toss_play).is_true()
	assert_bool(TOSS_PLAY.flipped().is_toss_play).is_true()
	var bad := LAT_TUNING.duplicate() as LateralTuning
	bad.toss_catch_base = 1.5
	bad.toss_defense_yeet_penalty = -0.1
	bad.toss_lead_time_s = -1.0
	assert_int(bad.validate().size()).is_greater_equal(3)


func test_designed_toss_catch_chance_depends_on_low_accuracy_and_defense_yeet() -> void:
	# Normal QB (> 50 accuracy), no defense Yeet Meter -> 100% clean catch.
	assert_float(Lateral.designed_toss_catch_chance(75, false, LAT_TUNING)).is_equal_approx(1.0, 0.001)
	# Defense Yeet Meter active -> slight 1-5% mishandle chance (default 3% -> 0.97).
	var vs_yeet := Lateral.designed_toss_catch_chance(75, true, LAT_TUNING)
	assert_float(vs_yeet).is_between(0.95, 0.99)
	# Very low QB throw_accuracy (<= 50) -> noticeable mishandle risk.
	var low_acc := Lateral.designed_toss_catch_chance(40, false, LAT_TUNING)
	assert_float(low_acc).is_less(1.0)
	assert_float(Lateral.designed_toss_catch_chance(40, true, LAT_TUNING)).is_less(low_acc)


func test_toss_sweep_rb_swings_immediately_and_qb_pitches_after_delay() -> void:
	var coord := OffenseCoordinator.new()
	var ok := coord.setup(TOSS_PLAY, MATCH_SETUP.arena, MATCH_SETUP.offense_ai, 20.0, 1, 7)
	assert_bool(ok).is_true()
	coord.snap()
	var hb := coord.brains[&"HB"] as CarrierAI
	assert_object(hb).is_not_null()
	assert_bool(hb.has_mesh).is_false()
	var start_x := hb.position_yd.x
	# First tick: HB already moves toward the sweep path instead of waiting at a mesh spot.
	coord.step(0.05, [])
	assert_float(absf(hb.position_yd.x - start_x)).is_greater(0.05)
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.NONE)
	# Once the snap is caught and toss_release_delay_s passes, QB pitches the designed toss to HB.
	var wait_s := -coord.qb.toss_timer_s + coord.tuning.toss_release_delay_s
	for i in ceili(wait_s / 0.05) + 1:
		coord.step(0.05, [])
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.TOSS)
	assert_str(String(coord.ball_carrier_role)).is_equal("HB")
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.LATERAL_RUNNING)


func test_validator_enforces_the_issue_caps() -> void:
	var t := LAT_TUNING.duplicate() as LateralTuning
	t.toss_low_accuracy_penalty = 0.2
	assert_int(t.validate().size()).is_equal(1)
	t = LAT_TUNING.duplicate() as LateralTuning
	t.toss_defense_yeet_penalty = 0.08
	assert_int(t.validate().size()).is_equal(1)
	t.toss_defense_yeet_penalty = 0.0
	assert_int(t.validate().size()).is_equal(1)
	t = LAT_TUNING.duplicate() as LateralTuning
	t.toss_reach_multiplier = 0.5
	assert_int(t.validate().size()).is_equal(1)


func test_human_qb_with_a_handoff_role_still_pitches_the_toss() -> void:
	var coord := OffenseCoordinator.new()
	coord.human_qb = true
	assert_bool(coord.setup(TOSS_PLAY, MATCH_SETUP.arena, MATCH_SETUP.offense_ai, 20.0, 1, 7)).is_true()
	coord.snap()
	assert_bool(coord.qb.human).is_true()
	assert_str(String(coord.qb.handoff_role)).is_not_empty()
	for i in 10:
		coord.step(0.05, [])
	assert_int(coord.qb.last_decision).is_equal(QBAI.Decision.TOSS)
	assert_str(String(coord.ball_carrier_role)).is_equal("HB")


## A port that refuses the pitch: the coordinator must fall back to a handoff.
class RefusingPort extends BallPort:
	var handed: Array[StringName] = []
	func toss_to(_role: StringName, _ctx: OffenseContext) -> bool:
		return false
	func hand_to(role: StringName) -> void:
		handed.append(role)


func test_a_failed_toss_becomes_a_handoff() -> void:
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(TOSS_PLAY, MATCH_SETUP.arena, MATCH_SETUP.offense_ai, 20.0, 1, 7)).is_true()
	var port := RefusingPort.new()
	coord.set_port(port)
	coord.snap()
	for i in 10:
		coord.step(0.05, [])
	assert_array(port.handed).is_equal([&"HB"])
	assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.HANDOFF_RUNNING)


## The CPU counts the toss from the catch of the center's snap (#739).
func test_the_cpu_toss_waits_for_the_snap() -> void:
	var coord := OffenseCoordinator.new()
	assert_bool(coord.setup(TOSS_PLAY, load("res://data/arenas/capsule_7v7.tres"),
			load("res://data/difficulty/offense_ai_default.tres"), 25.0)).is_true()
	var apart: float = coord.brains[&"C"].position_yd.distance_to(coord.qb.position_yd) * ArenaData.YARDS_TO_METERS
	var arrival := SnapAirClips.snap_time_s(apart, coord.ball_tuning)
	assert_float(coord.qb.toss_timer_s).is_equal_approx(-arrival, 0.001)
	assert_float(arrival).is_greater(SnapAirClips.CENTER_SNAP_RELEASE_S)


## A run play's handoff waits until the QB has caught the snap (#739).
func test_the_handoff_waits_for_the_snap() -> void:
	for path: String in ["res://data/plays/offense/inside_zone.tres", "res://data/plays/offense/power_wall.tres"]:
		var coord := OffenseCoordinator.new()
		assert_bool(coord.setup(load(path), load("res://data/arenas/capsule_7v7.tres"),
				load("res://data/difficulty/offense_ai_default.tres"), 25.0)).is_true()
		var arrival := coord.qb.handoff_wait_s
		assert_float(arrival).is_greater(SnapAirClips.CENTER_SNAP_RELEASE_S)
		coord.snap()
		var waited := 0.0
		while coord.status == OffenseCoordinator.PlayStatus.IN_PROGRESS and waited < 3.0:
			coord.step(1.0 / 60.0, [] as Array[Vector2])
			waited += 1.0 / 60.0
		assert_int(coord.status).is_equal(OffenseCoordinator.PlayStatus.HANDOFF_RUNNING)
		assert_float(waited).override_failure_message(path).is_between(arrival - 0.001, arrival + 0.5)
