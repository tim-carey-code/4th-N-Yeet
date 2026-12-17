# Tests for scripts/match/yeet_meter.gd and yeet_meter_tuning.gd (issue #164).
extends GdUnitTestSuite

const Event := YeetMeter.Event

var _tuning: YeetMeterTuning
var _meter: YeetMeter
var _log: Array = []


func before_test() -> void:
	_log.clear()
	_tuning = (load("res://data/rules/yeet_meter_tuning.tres") as YeetMeterTuning).duplicate()
	_meter = YeetMeter.new(_tuning)
	_meter.activated.connect(func(t: int) -> void: _log.append(["activated", t]))
	_meter.super_activated.connect(func(t: int) -> void: _log.append(["super_activated", t]))
	_meter.ended.connect(func(t: int) -> void: _log.append(["ended", t]))


func _fill(team: int) -> void:
	_meter.add_points(team, _tuning.max_value)


func test_the_shipped_tuning_is_valid() -> void:
	assert_array(Array(_tuning.validate())).is_empty()


func test_bad_tuning_is_reported() -> void:
	_tuning.max_value = 0.0
	_tuning.fill_big_hit = -1.0
	_tuning.activation_share = 0.0
	_tuning.max_active_plays = 0
	_tuning.style_fill_multiplier = 0.5
	_tuning.rating_bonus = -0.1
	assert_int(_tuning.validate().size()).is_equal(6)


func test_every_event_fills_by_its_tuned_amount() -> void:
	var expected := {
		Event.TOUCHDOWN: _tuning.fill_touchdown, Event.WALL_CATCH: _tuning.fill_wall_catch,
		Event.MOVE_BEAT_TACKLE: _tuning.fill_move_beat_tackle,
		Event.HURDLE_OR_TRUCK: _tuning.fill_hurdle_or_truck, Event.BIG_HIT: _tuning.fill_big_hit,
		Event.FORCED_FUMBLE: _tuning.fill_forced_fumble,
		Event.INTERCEPTION: _tuning.fill_interception, Event.SACK: _tuning.fill_sack,
		Event.WALL_JUKE: _tuning.fill_wall_juke, Event.LATERAL: _tuning.fill_lateral,
		Event.TAUNT: _tuning.fill_taunt, Event.WALL_SLAM: _tuning.fill_wall_slam,
		Event.HOTSPOT: _tuning.fill_hotspot}
	for event: int in expected:
		var m := YeetMeter.new(_tuning)
		assert_float(m.add_event(0, event)).is_equal_approx(expected[event], 0.0001)
		assert_float(m.get_value(0)).is_equal_approx(expected[event], 0.0001)
		assert_float(m.get_value(1)).is_equal(0.0)


func test_meters_are_per_team() -> void:
	_meter.add_event(1, Event.TOUCHDOWN)
	assert_float(_meter.get_value(0)).is_equal(0.0)
	assert_float(_meter.get_fraction(1)).is_equal_approx(_tuning.fill_touchdown / _tuning.max_value, 0.0001)


func test_a_style_move_fills_faster() -> void:
	var plain := _meter.add_event(0, Event.HURDLE_OR_TRUCK)
	var styled := _meter.add_event(1, Event.HURDLE_OR_TRUCK, true)
	assert_float(styled).is_equal_approx(plain * _tuning.style_fill_multiplier, 0.0001)


func test_combo_multiplier_grows_by_the_step_and_caps() -> void:
	_tuning.combo_fill_step = 0.25
	_tuning.combo_fill_max_multiplier = 2.0
	assert_float(_meter.combo_multiplier(0)).is_equal(1.0)
	assert_float(_meter.combo_multiplier(1)).is_equal(1.0)
	assert_float(_meter.combo_multiplier(2)).is_equal_approx(1.25, 0.0001)
	assert_float(_meter.combo_multiplier(3)).is_equal_approx(1.5, 0.0001)
	assert_float(_meter.combo_multiplier(50)).is_equal_approx(2.0, 0.0001)


func test_a_chained_move_fills_faster_and_stacks_with_style() -> void:
	var plain := _meter.add_event(0, Event.MOVE_BEAT_TACKLE)
	var chained := _meter.add_event(1, Event.MOVE_BEAT_TACKLE, false, 3)
	var both := YeetMeter.new(_tuning).add_event(0, Event.MOVE_BEAT_TACKLE, true, 3)
	assert_float(chained).is_equal_approx(plain * _meter.combo_multiplier(3), 0.0001)
	assert_float(both).is_equal_approx(chained * _tuning.style_fill_multiplier, 0.0001)


func test_combo_step_zero_turns_the_bonus_off() -> void:
	_tuning.combo_fill_step = 0.0
	assert_float(_meter.combo_multiplier(5)).is_equal(1.0)


func test_bad_combo_tuning_is_reported() -> void:
	_tuning.combo_fill_step = -0.1
	_tuning.combo_fill_max_multiplier = 0.5
	assert_int(_tuning.validate().size()).is_equal(2)


func test_the_meter_caps_at_full_and_reports_what_it_added() -> void:
	_meter.add_points(0, 190.0)
	assert_float(_meter.add_points(0, 50.0)).is_equal_approx(10.0, 0.0001)
	assert_float(_meter.get_value(0)).is_equal(_meter.max_cap())
	assert_float(_meter.add_points(0, 50.0)).is_equal(0.0)
	_tuning.tier2_enabled = false
	assert_float(_meter.add_points(1, 150.0)).is_equal_approx(_tuning.max_value, 0.0001)
	assert_float(_meter.get_value(1)).is_equal(_tuning.max_value)


func test_unknown_teams_and_events_do_nothing() -> void:
	assert_float(_meter.add_event(5, Event.TOUCHDOWN)).is_equal(0.0)
	assert_float(_meter.add_event(-1, Event.TOUCHDOWN)).is_equal(0.0)
	assert_float(_meter.add_event(0, 99)).is_equal(0.0)
	assert_bool(_meter.activate(7)).is_false()
	assert_float(_meter.get_value(9)).is_equal(0.0)


func test_changed_fires_on_a_fill_but_not_on_a_capped_one() -> void:
	var changes := [0]
	_meter.changed.connect(func(_t: int) -> void: changes[0] += 1)
	_meter.add_points(0, _meter.max_cap())
	_meter.add_points(0, 5.0)
	assert_int(changes[0]).is_equal(1)


func test_only_a_full_meter_can_be_cashed_in() -> void:
	_meter.add_points(0, 99.0)
	assert_bool(_meter.is_ready(0)).is_false()
	assert_bool(_meter.activate(0)).is_false()
	_meter.add_points(0, 1.0)
	assert_bool(_meter.is_ready(0)).is_true()
	assert_bool(_meter.activate(0)).is_true()
	assert_array(_log).is_equal([["activated", 0]])


func test_cashing_in_empties_the_meter_and_cannot_be_repeated() -> void:
	_fill(0)
	_meter.activate(0)
	assert_float(_meter.get_value(0)).is_equal(0.0)
	assert_bool(_meter.is_active(0)).is_true()
	assert_bool(_meter.is_ready(0)).is_false()
	_fill(0)
	assert_bool(_meter.activate(0)).is_false()


func test_a_disabled_meter_never_fills_or_activates() -> void:
	_meter.enabled = false
	assert_float(_meter.add_event(0, Event.TOUCHDOWN)).is_equal(0.0)
	_meter.enabled = true
	_fill(0)
	_meter.enabled = false
	assert_bool(_meter.activate(0)).is_false()


func test_the_boost_matches_rating_bonus_while_active_only() -> void:
	assert_float(_meter.rating_scale(0)).is_equal(1.0)
	_fill(0)
	_meter.activate(0)
	assert_float(_meter.rating_scale(0)).is_equal_approx(1.08, 0.0001)
	assert_float(_meter.rating_scale(1)).is_equal(1.0)


func test_the_unstoppable_move_and_the_strip_work_once_per_cash_in() -> void:
	assert_bool(_meter.consume_unstoppable(0)).is_false()
	assert_bool(_meter.consume_guaranteed_strip(0)).is_false()
	_fill(0)
	_meter.activate(0)
	assert_bool(_meter.consume_unstoppable(0)).is_true()
	assert_bool(_meter.consume_unstoppable(0)).is_false()
	assert_bool(_meter.consume_guaranteed_strip(0)).is_true()
	assert_bool(_meter.consume_guaranteed_strip(0)).is_false()
	assert_bool(_meter.consume_unstoppable(1)).is_false()


func test_the_cash_in_ends_when_possession_changes() -> void:
	_meter.set_offense(0)
	_fill(0)
	_meter.activate(0)
	_meter.set_offense(0)
	assert_bool(_meter.is_active(0)).is_true()
	_meter.set_offense(1)
	assert_bool(_meter.is_active(0)).is_false()
	assert_float(_meter.rating_scale(0)).is_equal(1.0)
	assert_bool(_meter.consume_unstoppable(0)).is_false()
	assert_array(_log).is_equal([["activated", 0], ["ended", 0]])


func test_a_defense_cash_in_lasts_until_the_ball_changes_hands() -> void:
	_meter.set_offense(1)
	_fill(0)
	_meter.activate(0)
	_meter.set_offense(1)
	assert_bool(_meter.is_active(0)).is_true()
	_meter.set_offense(0)
	assert_bool(_meter.is_active(0)).is_false()


func test_the_cash_in_ends_after_the_play_cap() -> void:
	_tuning.max_active_plays = 3
	_meter.set_offense(0)
	_fill(0)
	_meter.activate(0)
	_meter.end_play()
	_meter.end_play()
	assert_bool(_meter.is_active(0)).is_true()
	_meter.end_play()
	assert_bool(_meter.is_active(0)).is_false()


func test_an_idle_meter_decays_each_play_but_a_gain_skips_one_decay() -> void:
	_meter.add_points(0, 50.0)
	_meter.end_play()
	# The gain this play counts as activity.
	assert_float(_meter.get_value(0)).is_equal(50.0)
	_meter.end_play()
	assert_float(_meter.get_value(0)).is_equal_approx(50.0 - _tuning.decay_per_idle_play, 0.0001)


func test_decay_stops_at_zero_and_skips_full_and_active_meters() -> void:
	_meter.add_points(0, 2.0)
	_meter.end_play()
	_meter.end_play()
	assert_float(_meter.get_value(0)).is_equal(0.0)
	_meter.end_play()
	assert_float(_meter.get_value(0)).is_equal(0.0)
	_fill(1)
	_meter.end_play()
	_meter.end_play()
	assert_float(_meter.get_value(1)).is_equal(_tuning.max_value)


func test_reset_empties_meters_and_ends_cash_ins() -> void:
	_fill(0)
	_meter.activate(0)
	_meter.add_points(1, 40.0)
	_meter.reset()
	assert_float(_meter.get_value(1)).is_equal(0.0)
	assert_bool(_meter.is_active(0)).is_false()
	assert_bool(_meter.consume_guaranteed_strip(0)).is_false()
	assert_array(_log).is_equal([["activated", 0], ["ended", 0]])


func test_the_meter_works_for_any_team_count() -> void:
	var m := YeetMeter.new(_tuning, 4)
	m.add_event(3, Event.TOUCHDOWN)
	assert_int(m.team_count()).is_equal(4)
	assert_float(m.get_value(3)).is_greater(0.0)


func test_negative_lateral_or_taunt_fills_fail_validation() -> void:
	for key: String in ["fill_lateral", "fill_taunt"]:
		var bad := _tuning.duplicate() as YeetMeterTuning
		bad.set(key, -1.0)
		assert_array(Array(bad.validate())).is_not_empty()
	var bad_cap := _tuning.duplicate() as YeetMeterTuning
	bad_cap.max_taunts_per_play = 0
	assert_array(Array(bad_cap.validate())).is_not_empty()


func test_taunts_are_capped_per_play_and_reset_next_play() -> void:
	assert_float(_meter.add_event(0, Event.TAUNT)).is_equal_approx(_tuning.fill_taunt, 0.0001)
	# A second taunt on the same play pays 0 (prevents farming).
	assert_float(_meter.add_event(0, Event.TAUNT)).is_equal(0.0)
	assert_float(_meter.get_value(0)).is_equal_approx(_tuning.fill_taunt, 0.0001)
	_meter.end_play()
	assert_float(_meter.add_event(0, Event.TAUNT)).is_equal_approx(_tuning.fill_taunt, 0.0001)


func test_human_speed_bonus_validation() -> void:
	var low := _tuning.duplicate() as YeetMeterTuning
	low.human_speed_bonus = -0.05
	assert_array(Array(low.validate())).is_not_empty()
	var high := _tuning.duplicate() as YeetMeterTuning
	high.human_speed_bonus = 1.05
	assert_array(Array(high.validate())).is_not_empty()
	var zero := _tuning.duplicate() as YeetMeterTuning
	zero.human_speed_bonus = 0.0
	assert_array(Array(zero.validate())).is_empty()
	assert_float(_tuning.human_speed_bonus).is_between(0.05, 0.15)


func test_human_speed_scale_applies_only_while_active() -> void:
	assert_float(_meter.human_speed_scale(0)).is_equal(1.0)
	_fill(0)
	_meter.activate(0)
	assert_float(_meter.human_speed_scale(0)).is_equal_approx(1.0 + _tuning.human_speed_bonus, 0.0001)
	assert_float(_meter.human_speed_scale(0)).is_equal_approx(1.115, 0.0001)
	assert_float(_meter.human_speed_scale(1)).is_equal(1.0)
	_meter.reset()
	assert_float(_meter.human_speed_scale(0)).is_equal(1.0)


func test_match_yeet_meter_boosts_human_controlled_player_and_tracks_control_switches() -> void:
	var events_script := preload("res://scripts/autoload/events.gd")
	var player_scene := preload("res://scenes/match/player_capsule.tscn")
	var bus: Node = events_script.new()
	var node := MatchYeetMeter.new()
	node.events = bus
	add_child(node)
	var p0 := player_scene.instantiate() as PlayerController
	var p1 := player_scene.instantiate() as PlayerController
	p0.events = bus
	p1.events = bus
	p0.human_controlled = true
	p1.human_controlled = false
	add_child(p0)
	add_child(p1)
	node.bind_rosters([[p0, p1], []])

	node.meter.set_offense(0)
	node.meter.add_points(0, node.tuning.max_value)
	node.meter.activate(0)
	assert_bool(p0.yeet_active).is_true()
	assert_bool(p1.yeet_active).is_true()
	assert_float(p0.movement.speed_scale).is_equal_approx(1.115, 0.0001)
	assert_float(p1.movement.speed_scale).is_equal_approx(1.08, 0.0001)

	# Switch user control mid-play: speed_scale follows the newly controlled player.
	p0.human_controlled = false
	p1.human_controlled = true
	node._physics_process(1.0 / 60.0)
	assert_float(p0.movement.speed_scale).is_equal_approx(1.08, 0.0001)
	assert_float(p1.movement.speed_scale).is_equal_approx(1.115, 0.0001)

	# Ending Yeet Mode clears yeet_active and restores 1.0 speed_scale for everyone.
	bus.match_downs_changed.emit(1, 1, 20.0, 30.0)
	assert_bool(p0.yeet_active).is_false()
	assert_bool(p1.yeet_active).is_false()
	assert_float(p0.movement.speed_scale).is_equal(1.0)
	assert_float(p1.movement.speed_scale).is_equal(1.0)

	remove_child(node)
	remove_child(p0)
	remove_child(p1)
	node.free()
	p0.free()
	p1.free()
	bus.free()


func test_tier2_safe_script_defaults_keep_tier2_disabled() -> void:
	var defaults := YeetMeterTuning.new()
	assert_bool(defaults.tier2_enabled).is_false()
	assert_array(Array(defaults.validate())).is_empty()
	var m := YeetMeter.new(defaults)
	assert_float(m.max_cap()).is_equal(defaults.max_value)
	m.add_points(0, 200.0)
	assert_float(m.get_value(0)).is_equal(defaults.max_value)


func test_tier2_validation_catches_invalid_values() -> void:
	var bad := _tuning.duplicate() as YeetMeterTuning
	bad.tier2_max_multiplier = 1.0
	bad.tier2_rating_bonus = -0.1
	bad.tier2_human_speed_bonus = 1.5
	bad.tier2_max_active_plays = 0
	bad.tier2_turnover_drain_share = 1.2
	bad.tier2_turnover_opponent_bonus = -5.0
	assert_int(bad.validate().size()).is_equal(6)


func test_holding_past_100_reaches_tier2_and_activates_super_yeet() -> void:
	# The shipped caps are one play each (Tim, 2026-12-16); this checks the
	# longer Super Yeet cap still works when the data asks for it.
	_tuning.max_active_plays = 8
	_tuning.tier2_max_active_plays = 12
	_meter.set_offense(0)
	_fill(0)
	assert_bool(_meter.is_ready(0)).is_true()
	assert_bool(_meter.is_tier2_ready(0)).is_false()
	assert_bool(_meter.is_overcharged(0)).is_false()

	_meter.add_points(0, 50.0)
	assert_bool(_meter.is_overcharged(0)).is_true()
	assert_bool(_meter.is_tier2_ready(0)).is_false()
	assert_float(_meter.get_fraction(0)).is_equal_approx(1.5, 0.0001)

	_meter.add_points(0, 50.0)
	assert_bool(_meter.is_tier2_ready(0)).is_true()
	assert_bool(_meter.activate(0)).is_true()
	assert_bool(_meter.is_super_active(0)).is_true()
	assert_float(_meter.rating_scale(0)).is_equal_approx(1.0 + _tuning.tier2_rating_bonus, 0.0001)
	assert_float(_meter.human_speed_scale(0)).is_equal_approx(1.0 + _tuning.tier2_human_speed_bonus, 0.0001)
	assert_array(_log).is_equal([["activated", 0], ["super_activated", 0]])

	# Super Yeet lasts tier2_max_active_plays (12 here), longer than Tier 1 (8).
	for i in _tuning.max_active_plays:
		_meter.end_play()
	assert_bool(_meter.is_super_active(0)).is_true()
	for i in _tuning.tier2_max_active_plays - _tuning.max_active_plays:
		_meter.end_play()
	assert_bool(_meter.is_active(0)).is_false()
	assert_bool(_meter.is_super_active(0)).is_false()


func test_activating_between_100_and_200_triggers_standard_tier1_yeet() -> void:
	_meter.add_points(0, 150.0)
	assert_bool(_meter.activate(0)).is_true()
	assert_bool(_meter.is_active(0)).is_true()
	assert_bool(_meter.is_super_active(0)).is_false()
	assert_float(_meter.rating_scale(0)).is_equal_approx(1.0 + _tuning.rating_bonus, 0.0001)
	assert_array(_log).is_equal([["activated", 0]])


func test_turnover_drains_tier2_overcharge_and_awards_opponent_bonus() -> void:
	_meter.add_points(0, 160.0)
	var drained := _meter.on_turnover(0)
	assert_float(drained).is_equal_approx(60.0, 0.0001)
	assert_float(_meter.get_value(0)).is_equal_approx(_tuning.max_value, 0.0001)
	assert_float(_meter.get_value(1)).is_equal_approx(_tuning.tier2_turnover_opponent_bonus, 0.0001)

	# No drain or opponent bonus when not overcharged (<= 100%).
	var before_opp := _meter.get_value(1)
	assert_float(_meter.on_turnover(0)).is_equal(0.0)
	assert_float(_meter.get_value(1)).is_equal_approx(before_opp, 0.0001)


# --- awarded signal (issue #515) ---

func _awards() -> Array:
	var out: Array = []
	_meter.awarded.connect(func(t: int, k: StringName, a: float, s: bool) -> void: out.append([t, k, a, s]))
	return out


func test_an_event_announces_its_kind_and_points() -> void:
	var awards := _awards()
	_meter.add_event(1, Event.WALL_SLAM)
	assert_array(awards).has_size(1)
	assert_int(awards[0][0]).is_equal(1)
	assert_str(awards[0][1]).is_equal("wall_slam")
	assert_float(awards[0][2]).is_equal_approx(_tuning.fill_wall_slam, 0.001)
	assert_bool(awards[0][3]).is_false()


func test_a_style_event_is_flagged_and_pays_the_multiplier() -> void:
	var awards := _awards()
	_meter.add_event(0, Event.WALL_JUKE, true)
	assert_bool(awards[0][3]).is_true()
	assert_float(awards[0][2]).is_equal_approx(_tuning.fill_wall_juke * _tuning.style_fill_multiplier, 0.001)


func test_add_points_carries_the_given_kind() -> void:
	var awards := _awards()
	_meter.add_points(0, 7.0, &"bank_pass", true)
	assert_str(awards[0][1]).is_equal("bank_pass")
	assert_bool(awards[0][3]).is_true()


func test_the_amount_is_what_was_really_added_after_the_cap() -> void:
	var awards := _awards()
	_meter.add_points(0, _meter.max_cap() - 5.0)
	awards.clear()
	_meter.add_points(0, 50.0, &"touchdown")
	assert_array(awards).has_size(1)
	assert_float(awards[0][2]).is_equal_approx(5.0, 0.001)


func test_nothing_is_announced_when_off_full_or_for_nothing() -> void:
	var awards := _awards()
	_meter.enabled = false
	_meter.add_event(0, Event.TOUCHDOWN)
	_meter.enabled = true
	_meter.add_points(0, 0.0)
	_meter.add_points(5, 10.0)
	_meter.add_points(0, _meter.max_cap())
	awards.clear()
	_meter.add_points(0, 10.0)
	assert_array(awards).is_empty()


func test_every_event_has_a_kind_key() -> void:
	for event in Event.values():
		assert_bool(YeetMeter.EVENT_KINDS.has(event)).is_true()


# --- Wall hotspots (issue #516) ---

func test_a_hotspot_announces_its_kind_and_big_fill() -> void:
	var awards := _awards()
	_meter.add_event(0, Event.HOTSPOT)
	assert_array(awards).has_size(1)
	assert_str(awards[0][1]).is_equal("hotspot")
	assert_float(awards[0][2]).is_equal_approx(_tuning.fill_hotspot, 0.001)
	assert_bool(awards[0][3]).is_false()
	# A hotspot wall run is a deliberate risk: it pays between a wall catch and a TD.
	assert_float(_tuning.fill_hotspot).is_greater(_tuning.fill_wall_catch)
	assert_float(_tuning.fill_hotspot).is_less(_tuning.fill_touchdown)


func test_hotspot_fill_and_combo_bonus_cannot_be_negative() -> void:
	for key: String in ["fill_hotspot", "hotspot_combo_bonus"]:
		var bad := _tuning.duplicate() as YeetMeterTuning
		bad.set(key, -1.0)
		assert_array(Array(bad.validate())).is_not_empty()


# --- Yeet mode payoff (#789) ---

func test_the_shipped_tuning_turns_on_the_payoff() -> void:
	assert_float(_tuning.active_fill_share).is_equal(0.0)
	assert_bool(_tuning.unlimited_turbo).is_true()
	assert_bool(_tuning.cancel_when_both_active).is_true()


func test_active_fill_share_scales_fills_while_active_only() -> void:
	_tuning.active_fill_share = 0.5
	_meter.add_points(0, 100.0)
	_meter.activate(0)
	assert_float(_meter.add_points(0, 20.0)).is_equal_approx(10.0, 0.001)
	assert_float(_meter.add_points(1, 20.0)).is_equal_approx(20.0, 0.001)
	_tuning.active_fill_share = 0.0
	assert_float(_meter.add_points(0, 20.0)).is_equal(0.0)


func test_both_teams_active_cancel_out() -> void:
	var clashed: Array[int] = []
	_meter.clashed.connect(func(t: int) -> void: clashed.append(t))
	_meter.add_points(0, 100.0)
	_meter.add_points(1, 100.0)
	_meter.activate(0)
	assert_bool(_meter.activate(1)).is_true()
	assert_bool(_meter.is_active(0)).is_false()
	assert_bool(_meter.is_active(1)).is_false()
	assert_array(clashed).is_equal([1] as Array[int])
	_tuning.cancel_when_both_active = false
	_meter.add_points(0, 100.0)
	_meter.add_points(1, 100.0)
	_meter.activate(0)
	_meter.activate(1)
	assert_bool(_meter.is_active(0) and _meter.is_active(1)).is_true()


# --- Style edge (decision 0022) ---

func test_only_style_plays_bank_while_your_own_yeet_mode_runs() -> void:
	assert_float(_tuning.style_active_fill_share).is_greater(0.0)
	_meter.add_points(0, 100.0)
	_meter.activate(0)
	assert_float(_meter.add_points(0, 20.0)).is_equal(0.0)
	assert_float(_meter.add_points(0, 20.0, &"move_beat_tackle", true)).is_equal_approx(
			20.0 * _tuning.style_active_fill_share, 0.001)


func test_style_share_never_lowers_the_plain_active_share() -> void:
	_tuning.active_fill_share = 0.8
	_tuning.style_active_fill_share = 0.2
	assert_float(_meter.active_share(true)).is_equal_approx(0.8, 0.0001)


func test_shipped_yeet_mode_lasts_one_play() -> void:
	var shipped := load("res://data/rules/yeet_meter_tuning.tres") as YeetMeterTuning
	assert_int(shipped.max_active_plays).is_equal(1)
	assert_int(shipped.tier2_max_active_plays).is_equal(1)
