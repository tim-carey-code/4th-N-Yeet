# Tests for the tackle-feel pass on the human defender (2026-12-16): a big hit's
# tackler drives on through, a broken tackle staggers the carrier, a human's
# lunge homes on the carrier's lead point and a CPU lunge never does.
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


func before_test() -> void:
	_bus = EventsScript.new()
	_machine = MatchStateMachine.new()
	_machine.events = _bus
	add_child(_machine)
	_nodes.append(_machine)
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.tuning = (load(TUNING_PATH) as TackleTuning).duplicate()
	_tackle.grab_enabled = false
	add_child(_tackle)
	_nodes.append(_tackle)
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


## Every contest ends in `outcome`, and none fumbles.
func _always(outcome: Tackle.Outcome) -> void:
	var t := _tackle.tuning
	t.broken_tackle_base = 1.0 if outcome == Tackle.Outcome.BROKEN_TACKLE else 0.0
	t.stumble_base = 0.0
	t.wrap_base = 1.0 if outcome == Tackle.Outcome.WRAP else 0.0
	t.big_hit_base = 1.0 if outcome == Tackle.Outcome.BIG_HIT else 0.0
	for key: String in ["broken_tackle_shift", "stumble_shift", "wrap_shift", "big_hit_shift",
			"big_hit_attempt_big_hit_bonus", "big_hit_attempt_whiff_bonus", "big_hit_fumble_chance",
			"big_hit_attempt_fumble_bonus", "low_turbo_fumble_bonus", "wrap_fumble_chance",
			"big_hit_min_tackler_mps"]:
		t.set(key, 0.0)


func _hit(attempt := Tackle.Attempt.BIG_HIT) -> Tackle.Outcome:
	return _tackle.attempt_tackle(_carrier, TackleParticipant.create(95.0, 8.0, 70.0, 70.0, 50.0, 50.0),
			_defender, TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 70.0, 70.0), attempt)


func test_drive_through_follows_the_hit_line_at_a_share_of_his_speed() -> void:
	var t := TackleTuning.new()
	t.big_hit_drive_through_share = 0.5
	t.big_hit_drive_through_min_mps = 2.0
	# Running at 10 m/s along +X, the carrier is straight ahead along +Z.
	var v := Tackle.drive_through_velocity(Vector3(0, 0, 3), Vector3.ZERO, Vector3(10, 0, 0), t)
	assert_vector(v).is_equal_approx(Vector3(0, 0, 5), Vector3.ONE * 0.001)
	# A slow tackler still drives at the minimum.
	v = Tackle.drive_through_velocity(Vector3(0, 0, 3), Vector3.ZERO, Vector3(1, 0, 0), t)
	assert_float(v.length()).is_equal_approx(2.0, 0.001)
	# Overlapping bodies: along his own run.
	v = Tackle.drive_through_velocity(Vector3.ZERO, Vector3.ZERO, Vector3(10, 0, 0), t)
	assert_vector(v.normalized()).is_equal_approx(Vector3(1, 0, 0), Vector3.ONE * 0.001)


func test_drive_through_distance_is_capped() -> void:
	var t := TackleTuning.new()
	t.big_hit_drive_through_share = 1.0
	t.big_hit_drive_through_min_mps = 4.0
	t.big_hit_drive_through_decel_mps2 = 14.0
	t.big_hit_drive_through_max_m = 0.5
	var v := Tackle.drive_through_velocity(Vector3(0, 0, 3), Vector3.ZERO, Vector3(0, 0, 12), t)
	# v^2 / (2 decel) is the slide's length: it stops inside the cap.
	assert_float(v.length() * v.length() / (2.0 * 14.0)).is_less_equal(0.5001)
	t.big_hit_drive_through_max_m = 0.0
	v = Tackle.drive_through_velocity(Vector3(0, 0, 3), Vector3.ZERO, Vector3(0, 0, 12), t)
	assert_float(v.length()).is_equal_approx(12.0, 0.001)


func test_whiff_recovery_speed_tapers_to_the_end_scale() -> void:
	var t := TackleTuning.new()
	t.lunge_whiff_recover_s = 0.5
	t.lunge_whiff_end_speed_scale = 0.1
	assert_float(PlayerController.recover_taper(0.5, t)).is_equal_approx(1.0, 0.001)
	assert_float(PlayerController.recover_taper(0.0, t)).is_equal_approx(0.1, 0.001)
	assert_float(PlayerController.recover_taper(0.25, t)).is_equal_approx(0.55, 0.001)
	t.lunge_whiff_end_speed_scale = 1.0
	assert_float(PlayerController.recover_taper(0.1, t)).is_equal_approx(1.0, 0.001)


func test_a_big_hit_drives_the_tackler_through_the_spot() -> void:
	_always(Tackle.Outcome.BIG_HIT)
	_defender.velocity = Vector3(0, 0, 8)
	assert_int(_hit()).is_equal(Tackle.Outcome.BIG_HIT)
	assert_bool(_defender.is_tackle_sliding()).is_true()
	assert_float(_defender.velocity.z).is_greater(3.0)
	assert_float(absf(_defender.velocity.x)).is_less(0.01)


func test_drive_through_off_leaves_the_tackler_alone() -> void:
	_always(Tackle.Outcome.BIG_HIT)
	_tackle.tuning.big_hit_drive_through_share = 0.0
	_hit()
	assert_bool(_defender.is_tackle_sliding()).is_false()


func test_a_wrap_never_drives_through() -> void:
	_always(Tackle.Outcome.WRAP)
	_hit(Tackle.Attempt.WRAP)
	# The wrap's own paired slide moves both bodies together; the tackler is
	# anchored to the carrier, not thrown past him.
	assert_bool(_carrier.is_tackle_sliding()).is_true()


func test_a_broken_tackle_staggers_the_carrier() -> void:
	_always(Tackle.Outcome.BROKEN_TACKLE)
	assert_int(_hit(Tackle.Attempt.WRAP)).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_bool(_tackle.is_stumbling(_carrier)).is_true()
	assert_float(_tackle.hold_scale_for(_carrier)).is_equal_approx(_tackle.tuning.stumble_speed_scale, 0.001)


func test_stagger_off_lets_the_carrier_run_through_clean() -> void:
	_always(Tackle.Outcome.BROKEN_TACKLE)
	_tackle.tuning.broken_tackle_stumbles_carrier = false
	_hit(Tackle.Attempt.WRAP)
	assert_bool(_tackle.is_stumbling(_carrier)).is_false()


func test_lunge_aim_leads_a_crossing_carrier() -> void:
	# Carrier 3 m ahead (+Z) running +X at 8 m/s; a 12 m/s lunge needs 0.25 s.
	var aim := PlayerController.lunge_aim_dir(Vector3.ZERO, Vector3(0, 0, 3), Vector3(8, 0, 0), 12.0, 0.35)
	assert_vector(aim).is_equal_approx(Vector3(2, 0, 3).normalized(), Vector3.ONE * 0.001)
	# The lead is capped.
	aim = PlayerController.lunge_aim_dir(Vector3.ZERO, Vector3(0, 0, 3), Vector3(8, 0, 0), 12.0, 0.1)
	assert_vector(aim).is_equal_approx(Vector3(0.8, 0, 3).normalized(), Vector3.ONE * 0.001)
	# No lead: straight at him. On top of him: nothing.
	aim = PlayerController.lunge_aim_dir(Vector3.ZERO, Vector3(0, 0, 3), Vector3(8, 0, 0), 12.0, 0.0)
	assert_vector(aim).is_equal_approx(Vector3(0, 0, 1), Vector3.ONE * 0.001)
	assert_vector(PlayerController.lunge_aim_dir(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 12.0, 0.3)) \
			.is_equal(Vector3.ZERO)


func test_a_human_lunge_homes_on_the_carrier() -> void:
	_tackle.tuning.human_lunge_homing_deg_s = 90.0
	_carrier.global_position = Vector3(3, 0, 3)
	_defender.human_controlled = true
	assert_bool(_defender.start_tackle_lunge(Vector3(0, 0, 1), _carrier, _tackle)).is_true()
	_defender._home_lunge(0.25)
	# 45 degrees off; a quarter second at 90 deg/s turns 22.5 degrees toward him.
	var turned := rad_to_deg(Vector3(0, 0, 1).angle_to(_defender._lunge_dir))
	assert_float(turned).is_equal_approx(22.5, 0.5)
	assert_float(_defender._lunge_dir.x).is_greater(0.0)


func test_a_cpu_lunge_never_homes() -> void:
	_tackle.tuning.human_lunge_homing_deg_s = 90.0
	_carrier.global_position = Vector3(3, 0, 3)
	_defender.human_controlled = false
	_defender.start_tackle_lunge(Vector3(0, 0, 1), _carrier, _tackle)
	_defender._home_lunge(0.25)
	assert_vector(_defender._lunge_dir).is_equal_approx(Vector3(0, 0, 1), Vector3.ONE * 0.0001)


func test_shipped_tackle_feel_values_are_valid() -> void:
	var t := load(TUNING_PATH) as TackleTuning
	assert_array(t.validate()).is_empty()
	assert_bool(t.broken_tackle_stumbles_carrier).is_true()
	assert_float(t.big_hit_drive_through_share).is_greater(0.0)
	assert_float(t.human_lunge_homing_deg_s).is_greater(0.0)
	var bad := t.duplicate() as TackleTuning
	bad.big_hit_drive_through_decel_mps2 = 0.0
	assert_array(bad.validate()).is_not_empty()
	bad = t.duplicate() as TackleTuning
	bad.human_lunge_homing_deg_s = -1.0
	assert_array(bad.validate()).is_not_empty()


func test_a_broken_tackle_mows_the_tackler_down() -> void:
	_always(Tackle.Outcome.BROKEN_TACKLE)
	var mowed := []
	var hurdled := []
	_tackle.tackler_mowed_down.connect(func(c: Node3D, t: Node3D) -> void: mowed.append([c, t]))
	_tackle.tackler_hurdled.connect(func(c: Node3D, t: Node3D) -> void: hurdled.append([c, t]))
	_hit(Tackle.Attempt.WRAP)
	assert_array(mowed).is_equal([[_carrier, _defender]])
	# It is not reported as a hurdle (the style scorer and mini-games count those).
	assert_array(hurdled).is_empty()
	assert_bool(_tackle.is_hurdled(_defender)).is_true()
	# He is on the turf: no second try from him until he is up.
	assert_int(_hit(Tackle.Attempt.WRAP)).is_equal(Tackle.Outcome.NONE)


func test_knock_down_off_only_bounces_the_tackler() -> void:
	_always(Tackle.Outcome.BROKEN_TACKLE)
	_tackle.tuning.broken_tackle_knocks_down = false
	_hit(Tackle.Attempt.WRAP)
	assert_bool(_tackle.is_hurdled(_defender)).is_false()


func test_each_break_this_play_makes_the_next_one_less_likely() -> void:
	var t := (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning
	t.broken_tackle_repeat_scale = 0.5
	var c := TackleParticipant.create(95.0, 8.0, 60.0, 60.0, 60.0, 60.0)
	var d := TackleParticipant.create(95.0, 8.0, 60.0, 60.0, 60.0, 60.0)
	var p0: float = Tackle.outcome_probabilities(c, d, t)[Tackle.Outcome.BROKEN_TACKLE]
	var p1: float = Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.WRAP, 0, 1)[Tackle.Outcome.BROKEN_TACKLE]
	var p2: float = Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.WRAP, 0, 2)[Tackle.Outcome.BROKEN_TACKLE]
	assert_float(p1).is_less(p0)
	assert_float(p2).is_less(p1)
	t.broken_tackle_repeat_scale = 1.0
	assert_float(Tackle.outcome_probabilities(c, d, t, Tackle.Attempt.WRAP, 0, 3)[Tackle.Outcome.BROKEN_TACKLE]) \
			.is_equal_approx(p0, 0.0001)


func test_the_break_count_follows_the_carrier_and_resets_each_play() -> void:
	_always(Tackle.Outcome.BROKEN_TACKLE)
	_tackle.tuning.broken_tackle_knocks_down = false
	_hit(Tackle.Attempt.WRAP)
	assert_int(_tackle._contest_breaks_this_play).is_equal(1)
	_bus.match_play_ended.emit()
	_bus.match_play_outcome_decided.emit(MatchStateMachine.Outcome.NORMAL)
	_machine.lock_play_calls()
	_machine.snap_ball()
	assert_int(_tackle._contest_breaks_this_play).is_equal(0)


func test_shipped_broken_tackles_mow_down_with_a_limit() -> void:
	var t := load(TUNING_PATH) as TackleTuning
	assert_bool(t.broken_tackle_knocks_down).is_true()
	assert_float(t.broken_tackle_repeat_scale).is_between(0.01, 0.99)
	var bad := t.duplicate() as TackleTuning
	bad.broken_tackle_repeat_scale = 1.5
	assert_array(bad.validate()).is_not_empty()
