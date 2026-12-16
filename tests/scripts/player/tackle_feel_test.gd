# Tests for the tackle feel of issue #277 in scripts/player/tackle.gd: the big
# hit's knockback, the out-of-Turbo fumble bonus and the wall jump's i-frames.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const TUNING_PATH := "res://data/rules/tackle_tuning.tres"

var _bus: Node
var _tackle: Tackle
var _machine: MatchStateMachine
var _carrier: PlayerController
var _defender: PlayerController
var _nodes: Array[Node] = []
var _log: Array = []


func before_test() -> void:
	_log.clear()
	_bus = EventsScript.new()
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	add_child(_machine)
	_nodes.append(_machine)
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.tuning = (load(TUNING_PATH) as TackleTuning).duplicate()
	add_child(_tackle)
	_nodes.append(_tackle)
	_tackle.tackle_resolved.connect(func(_c: Node3D, _t: Node3D, o: int) -> void: _log.append(["resolved", o]))
	_tackle.carrier_down.connect(func(_c: Node3D, o: int) -> void: _log.append(["down", o]))
	_tackle.wall_iframes_beat_tackle.connect(func(_c: Node3D, _t: Node3D) -> void: _log.append(["iframes"]))
	_carrier = _body(Vector3(0, 0, 3))
	_defender = _body(Vector3.ZERO)
	_machine.start_match()
	_machine.lock_play_calls()
	_machine.snap_ball()


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(pos: Vector3) -> PlayerController:
	var body := PLAYER_SCENE.instantiate() as PlayerController
	body.events = _bus
	body.human_controlled = false
	add_child(body)
	body.global_position = pos
	_nodes.append(body)
	return body


func _carrier_part() -> TackleParticipant:
	return TackleParticipant.create(95.0, 8.0, 70.0, 70.0, 50.0, 50.0)


func _tackler_part() -> TackleParticipant:
	return TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 70.0, 70.0)


## Every contest is a big hit, and none fumbles unless a test turns that on.
func _always_big_hit() -> void:
	var t := _tackle.tuning
	t.broken_tackle_base = 0.0
	t.stumble_base = 0.0
	t.wrap_base = 0.0
	t.big_hit_base = 1.0
	t.broken_tackle_shift = 0.0
	t.stumble_shift = 0.0
	t.wrap_shift = 0.0
	t.big_hit_shift = 0.0
	t.big_hit_attempt_big_hit_bonus = 0.0
	t.big_hit_attempt_whiff_bonus = 0.0
	t.big_hit_fumble_chance = 0.0
	t.big_hit_attempt_fumble_bonus = 0.0
	t.low_turbo_fumble_bonus = 0.0


func _hit(attempt := Tackle.Attempt.BIG_HIT) -> Tackle.Outcome:
	return _tackle.attempt_tackle(_carrier, _carrier_part(), _defender, _tackler_part(), attempt)


func test_a_big_hit_throws_the_carrier_away_from_the_tackler() -> void:
	_always_big_hit()
	assert_int(_hit()).is_equal(Tackle.Outcome.BIG_HIT)
	var t := _tackle.tuning
	# The tackler is at the origin and the carrier 3 m downfield (+Z).
	assert_float(_carrier.velocity.x).is_equal_approx(0.0, 0.001)
	assert_float(_carrier.velocity.z).is_equal_approx(t.big_hit_knockback_mps, 0.001)
	assert_float(_carrier.velocity.y).is_equal_approx(t.big_hit_knockback_pop_mps, 0.001)
	assert_int(_carrier.wall_moves.state).is_equal(WallMoves.State.AIRBORNE)
	assert_bool(_carrier.is_wall_jump_airborne()).is_false()


func test_a_wrap_does_not_throw_the_carrier() -> void:
	var t := _tackle.tuning
	t.broken_tackle_base = 0.0
	t.stumble_base = 0.0
	t.big_hit_base = 0.0
	t.wrap_base = 1.0
	t.broken_tackle_shift = 0.0
	t.stumble_shift = 0.0
	t.wrap_shift = 0.0
	t.big_hit_shift = 0.0
	t.wrap_fumble_chance = 0.0
	assert_int(_hit(Tackle.Attempt.WRAP)).is_equal(Tackle.Outcome.WRAP)
	assert_vector(_carrier.velocity).is_equal(Vector3.ZERO)
	assert_int(_carrier.wall_moves.state).is_equal(WallMoves.State.NONE)


func test_knockback_off_leaves_the_carrier_alone() -> void:
	_always_big_hit()
	_tackle.tuning.big_hit_knockback_mps = 0.0
	assert_int(_hit()).is_equal(Tackle.Outcome.BIG_HIT)
	assert_vector(_carrier.velocity).is_equal(Vector3.ZERO)


func test_the_carrier_goes_down_where_he_was_hit() -> void:
	_always_big_hit()
	var carrier_down_at := []
	_tackle.carrier_down.connect(func(c: Node3D, _o: int) -> void: carrier_down_at.append(c.global_position))
	_hit()
	assert_array(carrier_down_at).has_size(1)
	assert_vector(carrier_down_at[0]).is_equal(Vector3(0, 0, 3))


func test_out_of_turbo_raises_a_big_hits_fumble_chance() -> void:
	var t := _tackle.tuning
	var full := Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, Tackle.Attempt.BIG_HIT, t, 1.0)
	var empty := Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, Tackle.Attempt.BIG_HIT, t, 0.0)
	assert_float(empty - full).is_equal_approx(t.low_turbo_fumble_bonus, 0.0001)
	var at_threshold := Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, Tackle.Attempt.BIG_HIT, t, t.low_turbo_threshold)
	assert_float(at_threshold).is_equal_approx(empty, 0.0001)
	var just_above := Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, Tackle.Attempt.BIG_HIT, t, t.low_turbo_threshold + 0.01)
	assert_float(just_above).is_equal_approx(full, 0.0001)


func test_the_turbo_bonus_leaves_wraps_alone_and_stays_at_or_under_one() -> void:
	var t := _tackle.tuning
	assert_float(Tackle.fumble_chance(Tackle.Outcome.WRAP, Tackle.Attempt.WRAP, t, 0.0)) \
			.is_equal_approx(Tackle.fumble_chance(Tackle.Outcome.WRAP, Tackle.Attempt.WRAP, t, 1.0), 0.0001)
	t.big_hit_fumble_chance = 0.95
	t.low_turbo_fumble_bonus = 0.5
	assert_float(Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, Tackle.Attempt.BIG_HIT, t, 0.0)).is_equal(1.0)


func test_a_drained_carrier_fumbles_on_a_big_hit_and_a_full_one_does_not() -> void:
	_always_big_hit()
	_tackle.tuning.low_turbo_fumble_bonus = 1.0
	_carrier.movement.turbo = 1.0
	assert_int(_hit()).is_equal(Tackle.Outcome.BIG_HIT)
	_machine.snap_ball()
	after_test()
	before_test()
	_always_big_hit()
	_tackle.tuning.low_turbo_fumble_bonus = 1.0
	_carrier.movement.turbo = 0.0
	assert_int(_hit()).is_equal(Tackle.Outcome.FUMBLE)
	assert_vector(_carrier.velocity).is_equal(Vector3.ZERO)


func test_a_tackle_inside_wall_jump_iframes_whiffs() -> void:
	_always_big_hit()
	_carrier._since_wall_jump_s = 0.0
	assert_int(_hit()).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_array(_log).contains([["resolved", Tackle.Outcome.BROKEN_TACKLE], ["iframes"]])
	assert_array(_log.filter(func(e: Array) -> bool: return e[0] == "down")).is_empty()
	assert_vector(_carrier.velocity).is_equal(Vector3.ZERO)


func test_the_tackle_works_again_once_the_iframes_run_out() -> void:
	_always_big_hit()
	_carrier._since_wall_jump_s = _tackle.tuning.wall_jump_iframe_s - 0.01
	assert_int(_hit()).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	_carrier._since_wall_jump_s = _tackle.tuning.wall_jump_iframe_s
	assert_int(_hit()).is_equal(Tackle.Outcome.BIG_HIT)


func test_the_wall_jump_timer_starts_empty_and_counts_up() -> void:
	assert_float(_carrier.seconds_since_wall_jump()).is_equal(INF)
	_carrier._since_wall_jump_s = 0.0
	_carrier.physics_step(0.1)
	assert_float(_carrier.seconds_since_wall_jump()).is_equal_approx(0.1, 0.0001)


func test_iframes_off_when_the_tuning_says_zero() -> void:
	_always_big_hit()
	_tackle.tuning.wall_jump_iframe_s = 0.0
	_carrier._since_wall_jump_s = 0.0
	assert_int(_hit()).is_equal(Tackle.Outcome.BIG_HIT)


func test_a_carrier_that_cannot_wall_jump_is_never_immune() -> void:
	_always_big_hit()
	var plain := auto_free(Node3D.new()) as Node3D
	add_child(plain)
	assert_int(_tackle.attempt_tackle(plain, _carrier_part(), _defender, _tackler_part(),
			Tackle.Attempt.BIG_HIT)).is_equal(Tackle.Outcome.BIG_HIT)
	remove_child(plain)


func test_the_new_tuning_values_are_validated() -> void:
	var t := _tackle.tuning
	assert_array(t.validate()).is_empty()
	for key: String in ["big_hit_knockback_mps", "big_hit_knockback_pop_mps", "wall_jump_iframe_s",
			"low_turbo_threshold", "low_turbo_fumble_bonus"]:
		var bad := t.duplicate() as TackleTuning
		bad.set(key, -0.1)
		assert_array(bad.validate()).is_not_empty()
	for key: String in ["low_turbo_threshold", "low_turbo_fumble_bonus"]:
		var bad := t.duplicate() as TackleTuning
		bad.set(key, 1.1)
		assert_array(bad.validate()).is_not_empty()
	for key: String in ["style_move_fumble_multiplier", "taunt_fumble_multiplier", "taunt_strip_multiplier"]:
		var bad := t.duplicate() as TackleTuning
		bad.set(key, 0.9)
		assert_array(bad.validate()).is_not_empty()


func test_style_move_and_taunt_multiply_fumble_and_strip_odds() -> void:
	var t := _tackle.tuning
	var base_wrap := Tackle.fumble_chance(Tackle.Outcome.WRAP, Tackle.Attempt.WRAP, t, 1.0, false, false)
	var style_wrap := Tackle.fumble_chance(Tackle.Outcome.WRAP, Tackle.Attempt.WRAP, t, 1.0, true, false)
	var taunt_wrap := Tackle.fumble_chance(Tackle.Outcome.WRAP, Tackle.Attempt.WRAP, t, 1.0, true, true)
	assert_float(style_wrap).is_equal_approx(minf(base_wrap * t.style_move_fumble_multiplier, 1.0), 0.0001)
	assert_float(taunt_wrap).is_equal_approx(minf(base_wrap * t.taunt_fumble_multiplier, 1.0), 0.0001)
	assert_float(taunt_wrap).is_greater(style_wrap)
	# Clamps at 1.0 even when multiplied past 100%.
	var high := t.duplicate() as TackleTuning
	high.big_hit_fumble_chance = 0.6
	assert_float(Tackle.fumble_chance(Tackle.Outcome.BIG_HIT, Tackle.Attempt.WRAP, high, 1.0, true, false)).is_equal(1.0)
	var base_strip := Tackle.strip_chance(_carrier_part(), _tackler_part(), t, false)
	var taunt_strip := Tackle.strip_chance(_carrier_part(), _tackler_part(), t, true)
	assert_float(taunt_strip).is_equal_approx(minf(base_strip * t.taunt_strip_multiplier, 1.0), 0.0001)


func test_tackling_a_carrier_mid_style_move_forces_a_fumble() -> void:
	_always_big_hit()
	_tackle.tuning.big_hit_fumble_chance = 0.4
	# Standard carry: 0.4 fumble chance; mid-style-move: 0.4 * 2.5 = 1.0 (guaranteed fumble).
	_tackle.fumble_rng.seed = 1
	_carrier.carrier_moves.tuning = _carrier.carrier_moves.tuning.duplicate()
	_carrier.carrier_moves.tuning.spin_evade_chance_wrap = 0.0
	_carrier.carrier_moves.tuning.spin_iframe_s = 0.0
	# The style edge (decision 0022) would let the spin beat the tackle; this test is about the fumble.
	_carrier.carrier_moves.tuning.style_evade_bonus = 0.0
	_carrier.carrier_moves.start_spin(Vector3(0, 0, 8), true)
	assert_int(_hit(Tackle.Attempt.WRAP)).is_equal(Tackle.Outcome.FUMBLE)


func test_tackling_a_carrier_mid_taunt_forces_a_fumble() -> void:
	_always_big_hit()
	_tackle.tuning.big_hit_fumble_chance = 0.4
	# Mid-taunt: 0.4 * 3.0 -> 1.0 (guaranteed fumble).
	_carrier.carrier_moves.start_taunt()
	assert_int(_hit(Tackle.Attempt.WRAP)).is_equal(Tackle.Outcome.FUMBLE)


# --- Haymaker contact pass (#785) ---

func test_a_wall_slam_big_hit_pops_the_carrier_higher_than_an_open_field_one() -> void:
	_always_big_hit()
	var t := _tackle.tuning
	assert_float(t.wall_slam_knockback_pop_mps).is_greater(t.big_hit_knockback_pop_mps)
	_tackle.arena = load("res://data/arenas/capsule_7v7.tres")
	var hw := _tackle.arena.total_width_m() / 2.0
	_carrier.global_position = Vector3(hw - 0.5, 0, 0)
	_defender.global_position = Vector3(hw - 1.5, 0, 0)
	assert_int(_hit()).is_equal(Tackle.Outcome.BIG_HIT)
	assert_float(_carrier.velocity.y).is_equal_approx(t.wall_slam_knockback_pop_mps, 0.001)


func test_shipped_contact_odds_and_knockback_are_arcade_hard() -> void:
	var t := load(TUNING_PATH) as TackleTuning
	# Two sprinters, even ratings: a plain wrap is the minority outcome.
	var c := TackleParticipant.create(95.0, 8.0, 60.0, 60.0, 60.0, 60.0)
	var d := TackleParticipant.create(95.0, 8.0, 60.0, 60.0, 60.0, 60.0)
	var probs := Tackle.outcome_probabilities(c, d, t)
	assert_float(probs[Tackle.Outcome.WRAP]).is_less(0.5)
	assert_float(probs[Tackle.Outcome.BIG_HIT]).is_greater(probs[Tackle.Outcome.WRAP])
	# Big-hit throw and air time at least half again the old 6 m/s and 3 m/s pop.
	assert_float(t.big_hit_knockback_mps).is_greater_equal(9.0)
	assert_float(t.big_hit_knockback_pop_mps).is_greater_equal(4.5)
	assert_float(t.wall_slam_knockback_pop_mps).is_greater_equal(4.5)


func test_shipped_fumble_rate_per_contact_stays_in_the_designer_range() -> void:
	# More big hits must not flood the game with fumbles (#785). The baseline
	# before Haymaker was 0.033 fumbles per even wrap-attempt contact
	# (0.5 x 0.03 + 0.15 x 0.12); the range is 0.8x to 1.25x of that.
	var t := load(TUNING_PATH) as TackleTuning
	var c := TackleParticipant.create(95.0, 8.0, 60.0, 60.0, 60.0, 60.0)
	var d := TackleParticipant.create(95.0, 8.0, 60.0, 60.0, 60.0, 60.0)
	var probs := Tackle.outcome_probabilities(c, d, t)
	var rate: float = probs[Tackle.Outcome.WRAP] * t.wrap_fumble_chance \
			+ probs[Tackle.Outcome.BIG_HIT] * t.big_hit_fumble_chance
	assert_float(rate).is_between(0.033 * 0.8, 0.033 * 1.25)
