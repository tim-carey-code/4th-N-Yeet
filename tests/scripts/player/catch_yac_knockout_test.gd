# Tests for in-stride catch YAC speed burst and immediate big-hit knockout drops (#462).
class_name CatchYacKnockoutTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const STRIDE_TUNING_PATH := "res://data/players/catch_stride_tuning.tres"
const DT := 1.0 / 60.0


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	return body


func test_shipped_catch_stride_tuning_validates_and_rejects_bad_yac_or_knockout() -> void:
	var t := load(STRIDE_TUNING_PATH) as CatchStrideTuning
	assert_object(t).is_not_null()
	assert_array(t.validate()).is_empty()
	assert_float(t.in_stride_yac_boost_scale).is_greater(1.0)
	assert_float(t.in_stride_yac_boost_s).is_greater(0.0)
	assert_float(t.knockout_drop_window_s).is_greater(0.0)
	assert_float(t.knockout_drop_chance).is_between(0.0, 1.0)

	var bad := t.duplicate() as CatchStrideTuning
	bad.in_stride_yac_boost_scale = 0.9
	assert_array(bad.validate()).is_not_empty()
	bad = t.duplicate() as CatchStrideTuning
	bad.in_stride_yac_boost_s = -0.1
	assert_array(bad.validate()).is_not_empty()
	bad = t.duplicate() as CatchStrideTuning
	bad.knockout_drop_window_s = -0.1
	assert_array(bad.validate()).is_not_empty()
	bad = t.duplicate() as CatchStrideTuning
	bad.knockout_drop_chance = 1.2
	assert_array(bad.validate()).is_not_empty()


func test_in_stride_catch_activates_yac_burst_and_expires_hard_catch_does_not() -> void:
	var body := _player()
	body.catch_stride_tuning = (load(STRIDE_TUNING_PATH) as CatchStrideTuning).duplicate() as CatchStrideTuning
	body.move_command = Vector3(0.0, 0.0, 1.0)
	for i in 60:
		body.physics_step(DT)
	var base_speed := body.get_speed()

	body.on_catch(true, true)
	assert_bool(body.is_in_yac_burst()).is_true()
	assert_float(body.yac_speed_scale()).is_equal_approx(body.catch_stride_tuning.in_stride_yac_boost_scale, 0.001)
	assert_bool(body.is_in_knockout_window()).is_true()
	body.physics_step(DT)
	assert_float(body.get_speed()).is_greater(base_speed * 1.05)

	# Advance past both windows.
	for i in 45:
		body.physics_step(DT)
	assert_bool(body.is_in_yac_burst()).is_false()
	assert_float(body.yac_speed_scale()).is_equal(1.0)
	assert_bool(body.is_in_knockout_window()).is_false()

	# Hard catch never activates YAC burst.
	body.on_catch(false, true)
	assert_bool(body.is_in_yac_burst()).is_false()
	assert_bool(body.is_in_knockout_window()).is_true()


func test_big_hit_inside_knockout_window_emits_knockout_drop_without_fumble_or_down() -> void:
	var carrier := _player()
	carrier.catch_stride_tuning = (load(STRIDE_TUNING_PATH) as CatchStrideTuning).duplicate() as CatchStrideTuning
	carrier.catch_stride_tuning.knockout_drop_chance = 1.0
	var tackler := _player()
	tackler.global_position = Vector3(0.0, 0.0, 1.0)

	var tackle := auto_free(Tackle.new()) as Tackle
	tackle.tuning = (tackle.tuning as TackleTuning).duplicate() as TackleTuning
	tackle.tuning.big_hit_attempt_big_hit_bonus = 100.0
	tackle.tuning.big_hit_fumble_chance = 1.0
	add_child(tackle)
	tackle._on_phase_changed(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)

	var knockouts := [0]
	var fumbles := [0]
	var downs := [0]
	tackle.knockout_drop.connect(func(_c: Node3D, _t: Node3D) -> void: knockouts[0] += 1)
	tackle.forced_fumble.connect(func(_c: Node3D, _t: Node3D, _v: Vector3) -> void: fumbles[0] += 1)
	tackle.carrier_down.connect(func(_c: Node3D, _o: int) -> void: downs[0] += 1)

	var cp := TackleParticipant.new()
	cp.strength = 10.0
	var tp := TackleParticipant.new()
	tp.tackling = 99.0
	tp.hit_power = 99.0
	# A running tackler: a big hit needs big_hit_min_tackler_mps (Haymaker).
	tp.speed_mps = 8.0

	# WRAP outcome inside the window does not trigger a knockout drop.
	tackle.tuning.big_hit_base = 0.0
	tackle.tuning.big_hit_shift = 0.0
	tackle.tuning.big_hit_attempt_big_hit_bonus = 0.0
	carrier.on_catch(true, true)
	var wrap_out := tackle.attempt_tackle(carrier, cp, tackler, tp, Tackle.Attempt.WRAP)
	assert_int(knockouts[0]).is_equal(0)
	assert_int(wrap_out).is_not_equal(Tackle.Outcome.NONE)

	# Fresh play: BIG_HIT inside the window triggers knockout_drop instead of fumble/down.
	downs[0] = 0
	tackle.tuning.big_hit_attempt_big_hit_bonus = 100.0
	tackle._on_phase_changed(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	carrier.on_catch(true, true)
	var ko_out := tackle.attempt_tackle(carrier, cp, tackler, tp, Tackle.Attempt.BIG_HIT)
	assert_int(ko_out).is_equal(Tackle.Outcome.BIG_HIT)
	assert_int(knockouts[0]).is_equal(1)
	assert_int(fumbles[0]).is_equal(0)
	assert_int(downs[0]).is_equal(0)
	assert_bool(carrier.is_in_knockout_window()).is_false()

	# BIG_HIT after the window expires uses normal fumble/down rules.
	tackle._on_phase_changed(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	carrier.clear_knockout_window()
	tackle.attempt_tackle(carrier, cp, tackler, tp, Tackle.Attempt.BIG_HIT)
	assert_int(knockouts[0]).is_equal(1)
	assert_int(fumbles[0]).is_equal(1)
