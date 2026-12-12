# Tests for ContactGate (issue #555): live and state checks, speed gate, cone,
# per-pair cooldown, and (at the bottom) the DefenseCoordinator's use of the gate.
extends GdUnitTestSuite

var _t: ContactGateTuning
var _gate: ContactGate


func before_test() -> void:
	_t = load("res://data/match/contact_gate_tuning.tres") as ContactGateTuning
	_gate = ContactGate.new(_t)


func _fire(actor: StringName, target: StringName, now: float, speed: float,
		heading := Vector2.RIGHT, to_target := Vector2.RIGHT, live := true, allowed := true) -> bool:
	return _gate.try_fire(actor, target, now, live, allowed, speed, heading, to_target)


func test_shipped_tuning_is_valid() -> void:
	assert_array(Array(_t.validate())).is_empty()


func test_bad_tuning_is_reported() -> void:
	assert_int(ContactGateTuning.new().validate().size()).is_greater(0)


func test_below_speed_gate_does_nothing() -> void:
	assert_bool(_fire(&"a", &"b", 0.0, _t.min_approach_speed_mps - 0.01)).is_false()
	# A miss does not start a cooldown.
	assert_bool(_gate.pair_ready(&"a", &"b", 0.0)).is_true()


func test_standing_player_hit_by_nobody_never_fires() -> void:
	# Zero speed: neither body moves, nothing fires.
	assert_bool(_fire(&"a", &"b", 0.0, 0.0)).is_false()


func test_above_speed_gate_fires_once_then_repeat_is_suppressed() -> void:
	assert_bool(_fire(&"a", &"b", 1.0, 5.0)).is_true()
	assert_bool(_fire(&"a", &"b", 1.0 + _t.cooldown_s * 0.5, 5.0)).is_false()
	assert_bool(_fire(&"a", &"b", 1.0 + _t.cooldown_s, 5.0)).is_true()


func test_other_pair_is_not_suppressed() -> void:
	assert_bool(_fire(&"a", &"b", 0.0, 5.0)).is_true()
	assert_bool(_fire(&"a", &"c", 0.0, 5.0)).is_true()
	assert_bool(_fire(&"c", &"b", 0.0, 5.0)).is_true()


func test_play_not_live_or_target_not_allowed() -> void:
	assert_bool(_fire(&"a", &"b", 0.0, 5.0, Vector2.RIGHT, Vector2.RIGHT, false)).is_false()
	assert_bool(_fire(&"a", &"b", 0.0, 5.0, Vector2.RIGHT, Vector2.RIGHT, true, false)).is_false()


func test_cone_edges() -> void:
	var inside := Vector2.RIGHT.rotated(deg_to_rad(_t.cone_half_angle_deg - 1.0))
	var outside := Vector2.RIGHT.rotated(deg_to_rad(_t.cone_half_angle_deg + 1.0))
	assert_bool(_gate.angle_ok(inside, Vector2.RIGHT)).is_true()
	assert_bool(_gate.angle_ok(outside, Vector2.RIGHT)).is_false()
	assert_bool(_gate.angle_ok(Vector2.ZERO, Vector2.RIGHT)).is_false()


func test_reset_clears_cooldowns() -> void:
	_fire(&"a", &"b", 0.0, 5.0)
	_gate.reset()
	assert_bool(_gate.pair_ready(&"a", &"b", 0.0)).is_true()


func test_cooldown_left_counts_down() -> void:
	_fire(&"a", &"b", 0.0, 5.0)
	assert_float(_gate.cooldown_left(&"a", &"b", 0.0)).is_equal_approx(_t.cooldown_s, 0.0001)
	assert_float(_gate.cooldown_left(&"a", &"b", _t.cooldown_s + 1.0)).is_equal(0.0)


# --- DefenseCoordinator wiring (#555) ---

const ARENA_7V7 := "res://data/arenas/capsule_7v7.tres"
const STEP := 1.0 / 60.0

var _calls: Array[StringName] = []


## A coordinator with every defender far away except the first `near` ones, who
## stand point-blank on a standing carrier. The resolver logs the role and returns
## `outcome`. Cooldown is 1 s so only the gate (not recover or grace) can block.
func _wired(near: int, outcome: Tackle.Outcome) -> DefenseCoordinator:
	var gate_tuning := _t.duplicate() as ContactGateTuning
	gate_tuning.cooldown_s = 1.0
	var coord := DefenseCoordinator.new()
	var t := load("res://data/difficulty/defense_ai_default.tres") as DefenseAITuning
	assert_bool(coord.setup(load("res://data/plays/defense/cover_3.tres"),
			load(ARENA_7V7), t, 25.0)).is_true()
	coord.contact_gate = ContactGate.new(gate_tuning)
	_calls.clear()
	coord.tackle_resolver = func(role: StringName, _c: TackleParticipant,
			_tk: TackleParticipant, _a: Tackle.Attempt) -> Tackle.Outcome:
		_calls.append(role)
		return outcome
	coord.snap()
	return coord


func _place(coord: DefenseCoordinator, near: int) -> OffenseView:
	for i in coord.brains.size():
		var b := coord.brains[i]
		b.position_yd = Vector2(0, 30.5) if i < near else Vector2(-50, 90)
		b.velocity_yd = Vector2.ZERO
		b.speed_yd_s = 0.0
		b.contact_grace_s = 0.0
		b.recover_s = 0.0
	var view := OffenseView.new()
	view.eligible_roles = [&"HB"]
	view.carrier_role = &"HB"
	view.positions[&"HB"] = Vector2(0, 30.0)
	view.velocities[&"HB"] = Vector2.ZERO
	return view


func test_coordinator_blocks_the_same_pair_while_it_cools_down() -> void:
	var coord := _wired(1, Tackle.Outcome.BROKEN_TACKLE)
	coord.step_view(STEP, _place(coord, 1))
	assert_int(_calls.size()).is_equal(1)
	# His own recover and grace timers are cleared, so only the gate can stop him.
	coord.step_view(STEP, _place(coord, 1))
	assert_int(_calls.size()).is_equal(1)


func test_coordinator_lets_a_second_defender_try_while_the_first_cools_down() -> void:
	var coord := _wired(1, Tackle.Outcome.BROKEN_TACKLE)
	coord.step_view(STEP, _place(coord, 1))
	assert_int(_calls.size()).is_equal(1)
	var first: StringName = _calls[0]
	# A second defender now stands on the carrier too; the first is still gated.
	coord.step_view(STEP, _place(coord, 2))
	assert_int(_calls.size()).is_equal(2)
	assert_bool(_calls[1] != first).is_true()


func test_coordinator_fires_again_after_the_cooldown() -> void:
	var coord := _wired(1, Tackle.Outcome.BROKEN_TACKLE)
	coord.step_view(STEP, _place(coord, 1))
	assert_int(_calls.size()).is_equal(1)
	coord.elapsed_s += 1.0
	coord.step_view(STEP, _place(coord, 1))
	assert_int(_calls.size()).is_equal(2)


func test_a_none_outcome_starts_no_cooldown() -> void:
	# A human defender's resolver answers NONE: nothing happened, so no lockout.
	var coord := _wired(1, Tackle.Outcome.NONE)
	coord.step_view(STEP, _place(coord, 1))
	coord.step_view(STEP, _place(coord, 1))
	assert_int(_calls.size()).is_equal(2)
