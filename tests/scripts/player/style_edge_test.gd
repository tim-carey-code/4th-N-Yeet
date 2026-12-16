# Tests for the style edge (decision 0022): what LT + move buys over the plain
# move. Better evade odds, the style juke's longer freeze, the style stiff arm's
# and dive's longer reach, the beaten tackler left on the turf, the bigger speed
# burst and the style flare (afterimages) behind the carrier.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/players/carrier_move_tuning.tres"
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const DT := 1.0 / 60.0
const RUN := Vector3(0, 0, 8.0)
const FRAME := 1.0 / 60.0

var _tuning: CarrierMoveTuning
var _bus: Node
var _freeable: Array[Node] = []


func before_test() -> void:
	_tuning = (load(TUNING_PATH) as CarrierMoveTuning).duplicate() as CarrierMoveTuning
	_bus = EventsScript.new()


func after_test() -> void:
	for n in _freeable:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_freeable.clear()
	_bus.free()


func _moves(tuning := _tuning) -> CarrierMoves:
	return CarrierMoves.new(tuning)


func _body(team: int) -> PlayerController:
	var body := PLAYER_SCENE.instantiate() as PlayerController
	body.events = _bus
	body.human_controlled = false
	var catcher := BallCatcher.new()
	catcher.team = team
	body.add_child(catcher)
	add_child(body)
	_freeable.append(body)
	return body


func _tackle() -> Tackle:
	var tackle := Tackle.new()
	tackle.events = _bus
	tackle.rng.seed = 5
	add_child(tackle)
	_freeable.append(tackle)
	return tackle


func _live() -> void:
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


# --- Data ---

func test_the_data_turns_the_style_edge_on() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	assert_float(_tuning.style_evade_bonus).is_greater(0.0)
	assert_float(_tuning.style_beat_speed_scale).is_greater(_tuning.ankle_breaker_speed_scale)
	assert_bool(_tuning.style_beat_knocks_down).is_true()


func test_bad_style_edge_values_are_reported() -> void:
	_tuning.style_evade_bonus = 1.5
	_tuning.style_beat_speed_scale = 0.5
	_tuning.style_beat_turbo_refund = -0.1
	_tuning.style_flare_tail_s = -1.0
	assert_int(_tuning.validate().size()).is_greater_equal(4)


# --- Evade odds ---

func test_every_style_move_evades_more_than_the_plain_move() -> void:
	for attempt: int in [Tackle.Attempt.WRAP, Tackle.Attempt.BIG_HIT, Tackle.Attempt.DIVE]:
		var plain := _moves()
		var style := _moves()
		plain.start_spin(RUN)
		style.start_spin(RUN, true)
		assert_float(style.evade_chance(attempt, 1.0)).is_greater_equal(plain.evade_chance(attempt, 1.0))
		plain = _moves()
		style = _moves()
		plain.start_hurdle()
		style.start_hurdle(true)
		assert_float(style.evade_chance(attempt, 1.0)).is_greater(plain.evade_chance(attempt, 1.0))
	var plain_juke := _moves()
	var style_juke := _moves()
	plain_juke.start_juke(1, RUN)
	style_juke.start_juke(1, RUN, true)
	assert_float(style_juke.evade_chance(Tackle.Attempt.WRAP, 1.0)).is_equal_approx(
			_tuning.juke_evade_chance + _tuning.style_evade_bonus, 0.0001)
	assert_float(plain_juke.evade_chance(Tackle.Attempt.WRAP, 1.0)).is_equal_approx(
			_tuning.juke_evade_chance, 0.0001)
	var plain_truck := _moves()
	var style_truck := _moves()
	plain_truck.start_truck()
	style_truck.start_truck(true)
	assert_float(style_truck.evade_chance(Tackle.Attempt.WRAP, 1.0)).is_greater(
			plain_truck.evade_chance(Tackle.Attempt.WRAP, 1.0))


func test_a_style_spin_beats_big_hits_far_more_often() -> void:
	var plain := _moves()
	var style := _moves()
	plain.start_spin(RUN)
	style.start_spin(RUN, true)
	assert_float(style.evade_chance(Tackle.Attempt.BIG_HIT, 1.0)).is_equal_approx(
			_tuning.spin_evade_chance_big_hit + _tuning.style_evade_bonus, 0.0001)
	assert_float(plain.evade_chance(Tackle.Attempt.BIG_HIT, 1.0)).is_equal_approx(
			_tuning.spin_evade_chance_big_hit, 0.0001)


func test_no_bonus_keeps_the_old_plain_odds() -> void:
	_tuning.style_evade_bonus = 0.0
	var plain := _moves()
	var style := _moves()
	plain.start_spin(RUN)
	style.start_spin(RUN, true)
	assert_float(style.evade_chance(Tackle.Attempt.BIG_HIT, 1.0)).is_equal(
			plain.evade_chance(Tackle.Attempt.BIG_HIT, 1.0))


func test_the_bonus_never_pushes_a_chance_past_one() -> void:
	_tuning.style_evade_bonus = 1.0
	var style := _moves()
	style.start_spin(RUN, true)
	assert_float(style.evade_chance(Tackle.Attempt.WRAP, 1.0)).is_equal(1.0)


# --- Reach and windows ---

func test_a_style_juke_freezes_longer_and_wider() -> void:
	var plain := _moves()
	var style := _moves()
	plain.start_juke(1, RUN)
	style.start_juke(1, RUN, true)
	assert_float(style.freeze_range_m()).is_equal(_tuning.style_juke_freeze_range_m)
	assert_float(plain.freeze_range_m()).is_equal(_tuning.juke_freeze_range_m)
	var mid := (_tuning.juke_freeze_window_s + _tuning.style_juke_freeze_window_s) * 0.5
	for i in roundi(mid / DT):
		plain.step(RUN, DT)
		style.step(RUN, DT)
	assert_bool(plain.is_freezing()).is_false()
	assert_bool(style.is_freezing()).is_true()
	# A defender between the two ranges is caught only by the style juke's freeze.
	var between := (_tuning.juke_freeze_range_m + _tuning.style_juke_freeze_range_m) * 0.5
	var fresh := _moves()
	fresh.start_juke(1, RUN, true)
	assert_float(fresh.evade_chance(Tackle.Attempt.WRAP, between)).is_greater(0.0)
	var plain_fresh := _moves()
	plain_fresh.start_juke(1, RUN)
	assert_float(plain_fresh.evade_chance(Tackle.Attempt.WRAP, between)).is_equal(0.0)


func test_a_style_stiff_arm_reaches_farther() -> void:
	var dist := (_tuning.stiff_arm_range_m + _tuning.style_stiff_arm_range_m) * 0.5
	var plain := _moves()
	var style := _moves()
	plain.step(RUN, DT)
	style.step(RUN, DT)
	plain.start_stiff_arm(RUN)
	style.start_stiff_arm(RUN, true)
	assert_float(plain.evade_chance(Tackle.Attempt.WRAP, dist)).is_equal(0.0)
	assert_float(style.evade_chance(Tackle.Attempt.WRAP, dist)).is_greater(0.0)


func test_a_style_dive_reaches_farther() -> void:
	var plain := _moves()
	var style := _moves()
	plain.start_dive(RUN)
	style.start_dive(RUN, true)
	var p := plain.step(RUN, DT)
	var s := style.step(RUN, DT)
	assert_float(s.z).is_greater(p.z)
	assert_float((s.z - p.z) * _tuning.dive_duration_s).is_equal_approx(
			_tuning.style_dive_extra_reach_m - _tuning.dive_extra_reach_m, 0.001)


# --- On the field: the beaten tackler, the burst and the flare ---

func _contest(style: bool, kind := CarrierMoves.State.SPIN) -> Array:
	var tackle := _tackle()
	var carrier := _body(0)
	var defender := _body(1)
	carrier.global_position = Vector3.ZERO
	defender.global_position = Vector3(0.6, 0.0, 0.6)
	_live()
	var beats := []
	carrier.style_beat.connect(func(k: int) -> void: beats.append(k))
	match kind:
		CarrierMoves.State.SPIN:
			carrier.carrier_moves.start_spin(RUN, style)
		CarrierMoves.State.STIFF_ARM:
			carrier.carrier_moves.step(RUN, DT)
			carrier.carrier_moves.start_stiff_arm(RUN, style)
	var outcome := tackle.attempt_tackle(carrier, TackleParticipant.create(50.0, 8.0),
			defender, TackleParticipant.create(50.0, 8.0), Tackle.Attempt.WRAP)
	return [outcome, tackle, carrier, defender, beats]


func test_a_style_spin_that_beats_a_tackle_drops_him_and_pays_the_big_burst() -> void:
	var r := _contest(true)
	assert_int(r[0]).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	var tackle: Tackle = r[1]
	var carrier: PlayerController = r[2]
	assert_bool(tackle.is_hurdled(r[3])).is_true()
	# The ankle breaker that follows a spin must not shrink the style burst.
	assert_float(carrier.movement.burst_scale()).is_equal(_tuning.style_beat_speed_scale)
	assert_float(carrier.movement.burst_time_left()).is_equal(_tuning.style_beat_burst_s)
	assert_bool(carrier.is_style_flaring()).is_true()
	assert_array(r[4]).is_equal([CarrierMoves.State.SPIN])


func test_a_plain_spin_that_beats_a_tackle_keeps_the_old_reward() -> void:
	var r := _contest(false)
	assert_int(r[0]).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	var tackle: Tackle = r[1]
	var carrier: PlayerController = r[2]
	assert_bool(tackle.is_hurdled(r[3])).is_false()
	assert_float(carrier.movement.burst_scale()).is_equal(_tuning.ankle_breaker_speed_scale)
	assert_bool(carrier.is_style_flaring()).is_false()
	assert_array(r[4]).is_empty()


func test_a_style_stiff_arm_tosses_instead_of_dropping() -> void:
	var r := _contest(true, CarrierMoves.State.STIFF_ARM)
	assert_int(r[0]).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	var tackle: Tackle = r[1]
	assert_bool(tackle.is_hurdled(r[3])).is_false()


func test_knock_down_can_be_turned_off() -> void:
	var r_tuning := _tuning.duplicate() as CarrierMoveTuning
	r_tuning.style_beat_knocks_down = false
	var tackle := _tackle()
	var carrier := _body(0)
	carrier.carrier_tuning = r_tuning
	carrier.carrier_moves.tuning = r_tuning
	var defender := _body(1)
	defender.global_position = Vector3(0.6, 0.0, 0.6)
	_live()
	carrier.carrier_moves.start_spin(RUN, true)
	tackle.attempt_tackle(carrier, TackleParticipant.create(50.0, 8.0),
			defender, TackleParticipant.create(50.0, 8.0), Tackle.Attempt.WRAP)
	assert_bool(tackle.is_hurdled(defender)).is_false()


func test_the_flare_draws_gold_afterimages_outside_yeet_mode_and_fades() -> void:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.yeet_active = false
	add_child(body)
	var visual := body.get_node("Visual") as PlayerVisual
	body.movement.velocity = Vector3(0.0, 0.0, 7.0)
	body._on_carrier_move_resolved(CarrierMoveRecord.new(CarrierMoves.State.SPIN,
			CarrierMoveRecord.NO_VARIANT, CarrierMoveRecord.Result.BEAT_TACKLE, true, 1))
	assert_bool(body.is_style_flaring()).is_true()
	for i in 10:
		body.global_position += Vector3(0.0, 0.0, 7.0 * FRAME)
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	assert_bool(visual.yeet_trail.is_flaring()).is_true()
	assert_bool(visual.yeet_trail.is_glowing()).is_false()
	# The flare ends: its ghosts fade on their own instead of vanishing at once.
	body._style_flare_left_s = 0.0
	visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	for i in 60:
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)


func test_a_plain_move_draws_no_flare() -> void:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	var visual := body.get_node("Visual") as PlayerVisual
	body._on_carrier_move_resolved(CarrierMoveRecord.new(CarrierMoves.State.SPIN,
			CarrierMoveRecord.NO_VARIANT, CarrierMoveRecord.Result.BEAT_TACKLE, false, 1))
	assert_bool(body.is_style_flaring()).is_false()
	for i in 10:
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)
