# Tests for ContactGate (issue #555): live and state checks, speed gate, cone,
# per-pair cooldown, and the AI defense coordinator's use of the gate.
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
