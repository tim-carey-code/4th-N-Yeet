# Tests for HumanTackle (issue #28): a human defender's tackle button.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")

var _bus: Node
var _tackle: Tackle
var _tuning: DefenseAITuning
var _nodes: Array = []
var _downs := 0


func before_test() -> void:
	_downs = 0
	_bus = EventsScript.new()
	_bus.match_play_ended.connect(func() -> void: _downs += 1)
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.tuning = (_tackle.tuning as TackleTuning).duplicate()
	# These suites test the miss/retry path: keep a bounced tackler on his feet.
	_tackle.tuning.broken_tackle_knocks_down = false
	add_child(_tackle)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_tuning = load("res://data/difficulty/defense_ai_default.tres")


func after_test() -> void:
	for n in _nodes + [_tackle]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(at_x: float) -> PlayerController:
	var b := PlayerController.new()
	b.events = _bus
	b.human_controlled = false
	add_child(b)
	b.global_position = Vector3(at_x, 0, 0)
	_nodes.append(b)
	return b


func test_out_of_reach_tries_nothing() -> void:
	var ht := HumanTackle.new()
	var far := _body(_tuning.dive_range_yd * ArenaData.YARDS_TO_METERS + 2.0)
	assert_int(ht.attempt(_body(0.0), far, _tackle, _tuning, true, false)).is_equal(Tackle.Outcome.NONE)
	assert_int(ht.attempt(_body(0.0), far, _tackle, _tuning, false, false)).is_equal(Tackle.Outcome.NONE)


func test_a_dive_reaches_further_than_a_wrap() -> void:
	var ht := HumanTackle.new()
	var between := (_tuning.wrap_range_yd + _tuning.dive_range_yd) / 2.0 * ArenaData.YARDS_TO_METERS
	assert_int(ht.attempt(_body(0.0), _body(between), _tackle, _tuning, false, false)).is_equal(Tackle.Outcome.NONE)
	assert_int(ht.attempt(_body(0.0), _body(between), _tackle, _tuning, true, false)).is_not_equal(Tackle.Outcome.NONE)


func test_a_miss_makes_the_human_wait_to_try_again() -> void:
	var ht := HumanTackle.new()
	var tackler := _body(0.0)
	var carrier := _body(0.5)
	var tries := 0
	# Retry until one try doesn't bring the carrier down (resolve odds are random).
	while tries < 50:
		tries += 1
		_tackle._down_this_play = false
		var o := ht.attempt(tackler, carrier, _tackle, _tuning, false, false)
		if o != Tackle.Outcome.NONE and o != Tackle.Outcome.FUMBLE and not Tackle.is_down_outcome(o):
			break
	assert_float(ht.recover_s).is_equal_approx(_tuning.missed_tackle_recover_s, 0.0001)
	assert_int(ht.attempt(tackler, carrier, _tackle, _tuning, false, false)).is_equal(Tackle.Outcome.NONE)
	ht.advance(_tuning.missed_tackle_recover_s + 0.01)
	_tackle._down_this_play = false
	assert_int(ht.attempt(tackler, carrier, _tackle, _tuning, false, false)).is_not_equal(Tackle.Outcome.NONE)


# --- Strip (issue #120) ---

func _strip_ready(chance: float) -> void:
	_tackle.tuning = _tackle.tuning.duplicate()
	_tackle.tuning.strip_base_chance = chance
	_tackle.tuning.strip_advantage_shift = 0.0


func test_a_strip_out_of_reach_tries_nothing() -> void:
	var ht := HumanTackle.new()
	var far := _body(_tackle.tuning.strip_range_yd * ArenaData.YARDS_TO_METERS + 1.0)
	assert_int(ht.strip(_body(0.0), far, _tackle, _tuning)).is_equal(Tackle.Outcome.NONE)
	assert_float(ht.recover_s).is_equal(0.0)


func test_a_strip_that_hits_fumbles_without_a_whistle() -> void:
	_strip_ready(1.0)
	var fumbles := [0]
	_tackle.forced_fumble.connect(func(_c: Node3D, _t: Node3D, _v: Vector3) -> void: fumbles[0] += 1)
	var ht := HumanTackle.new()
	assert_int(ht.strip(_body(0.0), _body(0.5), _tackle, _tuning)).is_equal(Tackle.Outcome.FUMBLE)
	assert_int(fumbles[0]).is_equal(1)
	# The swipe has a cooldown, a hit has no miss penalty on top.
	assert_float(ht.recover_s).is_equal_approx(_tackle.tuning.strip_cooldown_s, 0.0001)


func test_attempt_forwards_nearby_defenders_to_bypass_yeet_armor() -> void:
	var meter := YeetMeter.new()
	meter.tuning = YeetMeterTuning.new()
	meter.tuning.max_value = 100.0
	meter.tuning.max_active_plays = 3
	meter.add_points(0, 100.0)
	meter.activate(0)
	_tackle.yeet = meter
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.wrap_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	var carrier := _body(0.5)
	carrier.human_controlled = true
	var tackler := _body(0.0)
	_tackle.team_of = func(n: Node3D) -> int: return 0 if n == carrier else 1
	var ht := HumanTackle.new()
	# Solo attempt (nearby_defenders = 0) triggers Yeet armor -> BROKEN_TACKLE.
	assert_int(ht.attempt(tackler, carrier, _tackle, _tuning, false, false, 0)) \
			.is_equal(Tackle.Outcome.BROKEN_TACKLE)
	# Reset cooldown + play, then gang attempt (nearby_defenders = 1) bypasses Yeet armor -> WRAP.
	ht.advance(_tuning.missed_tackle_recover_s + 0.01)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	assert_int(ht.attempt(tackler, carrier, _tackle, _tuning, false, false, 1)) \
			.is_equal(Tackle.Outcome.WRAP)


func test_a_strip_that_misses_costs_the_miss_recovery_too() -> void:
	_strip_ready(0.0)
	var fumbles := [0]
	_tackle.forced_fumble.connect(func(_c: Node3D, _t: Node3D, _v: Vector3) -> void: fumbles[0] += 1)
	var ht := HumanTackle.new()
	assert_int(ht.strip(_body(0.0), _body(0.5), _tackle, _tuning)).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(fumbles[0]).is_equal(0)
	assert_float(ht.recover_s).is_equal_approx(
			_tackle.tuning.strip_cooldown_s + _tackle.tuning.strip_miss_recover_s, 0.0001)
	# Not ready again until the recovery has run out.
	assert_int(ht.strip(_body(0.0), _body(0.5), _tackle, _tuning)).is_equal(Tackle.Outcome.NONE)


func test_missed_dive_tackle_applies_speed_debuff_and_dive_cooldown() -> void:
	_tackle.tuning = _tackle.tuning.duplicate()
	_tackle.tuning.broken_tackle_base = 1.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.wrap_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.wrap_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.wrap_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.dive_tackle_cooldown_s = 1.5
	_tackle.tuning.dive_recover_s = 0.85
	_tackle.tuning.dive_recover_speed_scale = 0.45

	var tackler := _body(0.0)
	var carrier := _body(0.5)
	var ht := HumanTackle.new()
	var outcome := ht.attempt(tackler, carrier, _tackle, _tuning, true, false)
	assert_int(outcome).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_float(ht.recover_s).is_equal_approx(1.5, 0.0001)
	assert_float(tackler.movement.hold_scale).is_equal_approx(0.45, 0.0001)
	assert_bool(_tackle.is_dive_recovering(tackler)).is_true()

	# After dive_recover_s elapses, movement speed returns to normal while cooldown may still wait.
	_tackle._physics_process(0.9)
	assert_bool(_tackle.is_dive_recovering(tackler)).is_false()
	assert_float(tackler.movement.hold_scale).is_equal_approx(1.0, 0.0001)
	assert_int(ht.attempt(tackler, carrier, _tackle, _tuning, true, false)).is_equal(Tackle.Outcome.NONE)

	ht.advance(1.51)
	assert_int(ht.attempt(tackler, carrier, _tackle, _tuning, true, false)).is_not_equal(Tackle.Outcome.NONE)


# --- 3-phase active tackle lunge (#571) ---

func test_lunge_three_phases_windup_locked_active_and_whiff_recovery() -> void:
	_tackle.tuning.lunge_windup_s = 0.1
	_tackle.tuning.lunge_active_s = 0.25
	_tackle.tuning.lunge_speed_mps = 11.0
	_tackle.tuning.lunge_whiff_recover_s = 0.5
	_tackle.tuning.lunge_whiff_speed_scale = 0.35
	_tackle.tuning.lunge_reach_m = 1.6

	var tackler := _body(0.0)
	var far_carrier := _body(20.0)
	var dt := 1.0 / 60.0

	assert_bool(tackler.start_tackle_lunge(Vector3(0, 0, 1), far_carrier, _tackle, _tuning, Tackle.Attempt.DIVE)).is_true()
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.WINDUP)
	assert_bool(tackler.is_lunging()).is_true()

	# Wind-up slows movement down.
	tackler.move_command = Vector3(1, 0, 0)
	for _i in 3:
		tackler.physics_step(dt)
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.WINDUP)
	assert_float(Vector2(tackler.velocity.x, tackler.velocity.z).length()).is_less_equal(
			tackler.tuning.top_speed_mps * _tackle.tuning.lunge_whiff_speed_scale + 0.01)

	# Finish wind-up -> enters ACTIVE with locked forward velocity (ignores sideways move_command).
	for _i in 4:
		tackler.physics_step(dt)
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.ACTIVE)
	assert_float(tackler.velocity.x).is_equal_approx(0.0, 0.01)
	assert_float(tackler.velocity.z).is_equal_approx(11.0, 0.01)

	# Finish active phase without connecting -> enters RECOVER with speed debuff.
	for _i in 16:
		tackler.physics_step(dt)
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.RECOVER)
	assert_bool(tackler.is_lunge_recovering()).is_true()
	assert_bool(tackler.is_lunging()).is_false()
	assert_float(Vector2(tackler.velocity.x, tackler.velocity.z).length()).is_less_equal(
			tackler.tuning.top_speed_mps * _tackle.tuning.lunge_whiff_speed_scale + 0.01)

	# Finish recovery -> returns to NONE.
	for _i in 32:
		tackler.physics_step(dt)
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.NONE)
	assert_bool(tackler.is_in_tackle_lunge()).is_false()


func test_lunge_connects_within_reach_and_resolves_once() -> void:
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.wrap_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.dive_attempt_whiff_bonus = 0.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.lunge_windup_s = 0.05
	_tackle.tuning.lunge_active_s = 0.25
	_tackle.tuning.lunge_speed_mps = 11.0
	_tackle.tuning.lunge_whiff_recover_s = 0.5
	_tackle.tuning.lunge_whiff_speed_scale = 0.35
	_tackle.tuning.lunge_reach_m = 1.6

	var resolved := [0]
	_tackle.tackle_resolved.connect(func(_c: Node3D, _t: Node3D, _o: int) -> void: resolved[0] += 1)

	var tackler := _body(0.0)
	var carrier := _body(0.0)
	carrier.global_position = Vector3(0.0, 0.0, 1.2)
	var dt := 1.0 / 60.0

	assert_bool(tackler.start_tackle_lunge(Vector3(0, 0, 1), carrier, _tackle, _tuning, Tackle.Attempt.DIVE)).is_true()
	for _i in 10:
		tackler.physics_step(dt)
	assert_int(resolved[0]).is_equal(1)
	assert_int(_downs).is_equal(1)
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.NONE)


func test_lunge_into_carrier_iframes_whiffs_and_enters_recovery() -> void:
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.lunge_windup_s = 0.0
	_tackle.tuning.lunge_active_s = 0.1
	_tackle.tuning.lunge_speed_mps = 11.0
	_tackle.tuning.lunge_whiff_recover_s = 0.5
	_tackle.tuning.lunge_whiff_speed_scale = 0.35
	_tackle.tuning.lunge_reach_m = 1.6

	var tackler := _body(0.0)
	var carrier := _body(0.0)
	carrier.global_position = Vector3(0.0, 0.0, 1.0)
	carrier.carrier_tuning = (carrier.carrier_tuning as CarrierMoveTuning).duplicate()
	carrier.carrier_tuning.juke_evade_chance = 0.0
	carrier.carrier_tuning.juke_iframe_s = 0.22
	carrier.carrier_moves = CarrierMoves.new(carrier.carrier_tuning)
	carrier.carrier_moves.start_juke(1, Vector3(0, 0, 8.0))

	var dt := 1.0 / 60.0
	assert_bool(tackler.start_tackle_lunge(Vector3(0, 0, 1), carrier, _tackle, _tuning, Tackle.Attempt.DIVE)).is_true()
	for _i in 7:
		tackler.physics_step(dt)
	assert_int(_downs).is_equal(0)
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.RECOVER)


func test_lunge_whiff_and_non_down_contact_apply_human_tackle_cooldowns() -> void:
	_tackle.tuning.lunge_windup_s = 0.0
	_tackle.tuning.lunge_active_s = 0.1
	_tackle.tuning.lunge_speed_mps = 11.0
	_tackle.tuning.lunge_whiff_recover_s = 0.4
	_tackle.tuning.lunge_reach_m = 1.6
	_tackle.tuning.dive_tackle_cooldown_s = 1.5
	_tuning.missed_tackle_recover_s = 0.6

	var ht := HumanTackle.new()
	var tackler := _body(0.0)
	var far_carrier := _body(20.0)
	tackler.tackle_lunge_missed.connect(ht.apply_lunge_miss_cooldown)

	var dt := 1.0 / 60.0
	assert_bool(tackler.start_tackle_lunge(Vector3(0, 0, 1), far_carrier, _tackle, _tuning, Tackle.Attempt.DIVE)).is_true()
	for _i in 8:
		tackler.physics_step(dt)
	assert_float(ht.recover_s).is_equal_approx(1.5, 0.001)

	# Wrap lunge non-down contact uses missed_tackle_recover_s.
	ht.recover_s = 0.0
	_tackle.tuning.broken_tackle_base = 1.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.wrap_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.wrap_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	var tackler2 := _body(0.0)
	var near_carrier := _body(0.0)
	near_carrier.global_position = Vector3(0.0, 0.0, 1.0)
	tackler2.tackle_lunge_missed.connect(ht.apply_lunge_miss_cooldown)
	assert_bool(tackler2.start_tackle_lunge(Vector3(0, 0, 1), near_carrier, _tackle, _tuning, Tackle.Attempt.WRAP)).is_true()
	tackler2.physics_step(dt)
	assert_float(ht.recover_s).is_equal_approx(0.6, 0.001)


func test_lunge_broken_tackle_with_knockback_moves_tackler_away_from_carrier() -> void:
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.wrap_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.dive_attempt_whiff_bonus = 0.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.lunge_windup_s = 0.0
	_tackle.tuning.lunge_active_s = 0.25
	_tackle.tuning.lunge_speed_mps = 11.0
	_tackle.tuning.lunge_whiff_recover_s = 0.5
	_tackle.tuning.lunge_reach_m = 1.6
	_tackle.tuning.yeet_auto_break_first = true
	_tackle.tuning.yeet_armor_knockback_mps = 6.0
	# The older one-charge armor: the #789 break-every-tackle rule is off here.
	_tackle.tuning.yeet_break_every_one_on_one = false

	var meter := YeetMeter.new()
	meter.tuning = YeetMeterTuning.new()
	meter.tuning.max_value = 100.0
	meter.tuning.max_active_plays = 3
	meter.tuning.rating_bonus = 0.0
	meter.add_points(0, 100.0)
	meter.activate(0)
	_tackle.yeet = meter
	_tackle.team_of = func(_n: Node3D) -> int: return 0
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)

	var tackler := _body(0.0)
	var carrier := _body(0.0)
	carrier.global_position = Vector3(0.0, 0.0, 1.0)
	carrier.human_controlled = true

	var dt := 1.0 / 60.0
	assert_bool(tackler.start_tackle_lunge(Vector3(0, 0, 1), carrier, _tackle, _tuning, Tackle.Attempt.DIVE)).is_true()
	tackler.physics_step(dt)
	# The knockback keeps the lunge's whiff recovery (RECOVER), not a clean reset.
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.RECOVER)
	assert_float(tackler.velocity.z).is_less(-1.0)


func test_lunge_non_yeet_broken_tackle_applies_and_preserves_knockback() -> void:
	_tackle.tuning.broken_tackle_base = 1.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.wrap_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.wrap_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.lunge_windup_s = 0.0
	_tackle.tuning.lunge_active_s = 0.25
	_tackle.tuning.lunge_speed_mps = 11.0
	_tackle.tuning.lunge_whiff_recover_s = 0.5
	_tackle.tuning.lunge_reach_m = 1.6
	_tackle.tuning.broken_tackle_knockback_mps = 4.0

	var tackler := _body(0.0)
	var carrier := _body(0.0)
	carrier.global_position = Vector3(0.0, 0.0, 1.0)

	var dt := 1.0 / 60.0
	assert_bool(tackler.start_tackle_lunge(Vector3(0, 0, 1), carrier, _tackle, _tuning, Tackle.Attempt.WRAP)).is_true()
	tackler.physics_step(dt)
	assert_int(tackler.lunge_phase).is_equal(PlayerController.LungePhase.RECOVER)
	assert_float(tackler.velocity.z).is_equal_approx(-4.0, 0.05)
