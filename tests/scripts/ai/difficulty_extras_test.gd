# Tests for the difficulty extras (issue #179, docs/gdd/07): opponent rating
# bonus, AI carrier move usage and comeback assist, per level.
extends GdUnitTestSuite

const LEVELS := "res://data/difficulty/difficulty_levels.tres"
const CAPSULE := "res://scenes/match/player_capsule.tscn"
const IDS: Array[StringName] = [&"rookie", &"pro", &"all_pro", &"legend"]
const BONUS := {&"rookie": -5, &"pro": 0, &"all_pro": 3, &"legend": 6}
const USAGE := {&"rookie": DifficultyProfile.MoveUsage.RARE, &"pro": DifficultyProfile.MoveUsage.NORMAL,
		&"all_pro": DifficultyProfile.MoveUsage.OFTEN, &"legend": DifficultyProfile.MoveUsage.SMART}
const COMEBACK := {&"rookie": DifficultyProfile.ComebackAssist.STRONG, &"pro": DifficultyProfile.ComebackAssist.LIGHT,
		&"all_pro": DifficultyProfile.ComebackAssist.OFF, &"legend": DifficultyProfile.ComebackAssist.OFF}


func _levels() -> DifficultyLevels:
	return load(LEVELS) as DifficultyLevels


func _tunings(id: StringName) -> DifficultyRamp.Tunings:
	return DifficultyRamp.for_id(_levels(), id)


func _player(rating: int) -> PlayerData:
	var p := PlayerData.new()
	p.first_name = "A"
	p.last_name = "B"
	for r in PlayerData.RATING_NAMES:
		p.set(r, rating)
	return p


func _body(pos: Vector3) -> PlayerController:
	var body := (load(CAPSULE) as PackedScene).instantiate() as PlayerController
	body.human_controlled = false
	add_child(body)
	auto_free(body)
	body.global_position = pos
	return body


# --- Rating bonus ---

func test_each_level_has_the_gdd_rating_bonus() -> void:
	for id in IDS:
		assert_int(_tunings(id).opponent_rating_bonus).is_equal(int(BONUS[id]))


func test_shifted_adds_to_every_rating_and_leaves_the_original() -> void:
	var original := _player(70)
	var up := RatingAdjust.shifted(original, 6)
	for r in PlayerData.RATING_NAMES:
		assert_int(up.get_rating(r)).is_equal(76)
		assert_int(original.get_rating(r)).is_equal(70)


func test_shifted_stays_inside_the_rating_range() -> void:
	assert_int(RatingAdjust.shifted(_player(97), 6).speed).is_equal(PlayerData.RATING_MAX)
	assert_int(RatingAdjust.shifted(_player(42), -5).speed).is_equal(PlayerData.RATING_MIN)
	assert_object(RatingAdjust.shifted(null, 3)).is_null()


func test_a_body_takes_new_ratings_mid_match() -> void:
	var body := _body(Vector3.ZERO)
	var slow := _player(40)
	var fast := _player(99)
	body.set_player_data(slow)
	var slow_speed := body.movement.tuning.top_speed_mps
	body.set_player_data(fast)
	assert_float(body.movement.tuning.top_speed_mps).is_greater(slow_speed)
	body.set_player_data(null)
	assert_float(body.movement.tuning.top_speed_mps).is_equal(PlayerController.DEFAULT_TUNING.top_speed_mps)


# --- Carrier move usage ---

func test_move_chance_follows_the_levels_usage() -> void:
	var prev := -1.0
	for id in IDS:
		var t := _tunings(id)
		assert_float(t.offense.carrier_move_chance).is_equal_approx(_levels().move_chance(USAGE[id]), 0.0001)
		assert_float(t.offense.carrier_move_chance).is_greater_equal(prev)
		prev = t.offense.carrier_move_chance
		assert_bool(t.offense.carrier_move_smart).is_equal(id == &"legend")


func test_the_base_tuning_is_not_changed_by_a_blend() -> void:
	var levels := _levels()
	var before := levels.base_offense.carrier_move_chance
	DifficultyRamp.for_id(levels, &"legend")
	assert_float(levels.base_offense.carrier_move_chance).is_equal(before)


func test_weighted_move_picks_by_weight() -> void:
	var t := OffenseAITuning.new()
	t.carrier_move_juke_weight = 0.5
	t.carrier_move_spin_weight = 0.3
	t.carrier_move_truck_weight = 0.2
	assert_int(CarrierMoveAI.weighted_move(t, 0.0)).is_equal(CarrierMoveAI.Move.JUKE)
	assert_int(CarrierMoveAI.weighted_move(t, 0.6)).is_equal(CarrierMoveAI.Move.SPIN)
	assert_int(CarrierMoveAI.weighted_move(t, 0.99)).is_equal(CarrierMoveAI.Move.TRUCK)
	t.carrier_move_stiff_arm_weight = 0.5
	t.carrier_move_hurdle_weight = 0.5
	# Total 2.0: juke 0-0.25, spin 0.25-0.4, truck 0.4-0.5, stiff arm 0.5-0.75, hurdle 0.75-1.
	assert_int(CarrierMoveAI.weighted_move(t, 0.6)).is_equal(CarrierMoveAI.Move.STIFF_ARM)
	assert_int(CarrierMoveAI.weighted_move(t, 0.99)).is_equal(CarrierMoveAI.Move.HURDLE)


func test_the_shipped_weights_use_every_move() -> void:
	var t := _tunings(&"pro").offense
	var seen := {}
	for i in 100:
		seen[CarrierMoveAI.weighted_move(t, (float(i) + 0.5) / 100.0)] = true
	for m in [CarrierMoveAI.Move.JUKE, CarrierMoveAI.Move.SPIN, CarrierMoveAI.Move.TRUCK,
			CarrierMoveAI.Move.STIFF_ARM, CarrierMoveAI.Move.HURDLE]:
		assert_bool(seen.has(m)).is_true()
	assert_float(t.carrier_move_style_chance).is_greater(0.0)


func test_smart_counter_with_every_move_hurdles_a_dive() -> void:
	var m := load("res://data/players/carrier_move_tuning.tres") as CarrierMoveTuning
	assert_int(CarrierMoveAI.counter_move(m, Tackle.Attempt.DIVE, true, true)).is_equal(CarrierMoveAI.Move.HURDLE)


func test_stiff_arm_hurdle_and_style_press_their_buttons_then_let_go() -> void:
	var carrier := _body(Vector3.ZERO)
	var ai := CarrierMoveAI.new()
	ai.press(carrier, CarrierMoveAI.Move.STIFF_ARM, carrier)
	assert_bool(carrier.stiff_arm_command).is_true()
	assert_bool(carrier.turbo_command).is_false()
	ai.press(carrier, CarrierMoveAI.Move.HURDLE, carrier)
	assert_bool(carrier.jump_command).is_true()
	carrier.style_command = true
	ai.release(carrier)
	assert_bool(carrier.stiff_arm_command or carrier.jump_command or carrier.style_command).is_false()


func test_style_moves_come_at_the_style_chance() -> void:
	var t := _tunings(&"pro")
	t.offense = t.offense.duplicate() as OffenseAITuning
	t.offense.carrier_move_chance = 1.0
	t.offense.carrier_move_style_chance = 1.0
	t.offense.carrier_style_run_chance = 0.0
	var carrier := _body(Vector3.ZERO)
	var defender := _body(Vector3(ArenaData.YARDS_TO_METERS, 0.0, 0.0))
	carrier.velocity = Vector3(0, 0, 8)
	var ai := CarrierMoveAI.new()
	var defenders: Array[PlayerController] = [defender]
	assert_int(ai.step(t.offense.carrier_move_interval_s, carrier, defenders, t.offense, t.defense)) \
			.is_not_equal(CarrierMoveAI.Move.NONE)
	assert_bool(carrier.style_command).is_true()


func test_a_style_run_holds_turbo_and_style_only_in_open_field() -> void:
	var t := _tunings(&"pro")
	t.offense = t.offense.duplicate() as OffenseAITuning
	t.offense.carrier_move_chance = 0.0
	t.offense.carrier_style_run_chance = 1.0
	var carrier := _body(Vector3.ZERO)
	carrier.movement.turbo = 1.0
	var far := _body(Vector3(0.0, 0.0, 40.0))
	var ai := CarrierMoveAI.new()
	var defenders: Array[PlayerController] = [far]
	ai.step(0.1, carrier, defenders, t.offense, t.defense)
	assert_bool(carrier.style_command and carrier.turbo_command).is_true()
	# A defender closes in: he lets go.
	far.global_position = Vector3(ArenaData.YARDS_TO_METERS, 0.0, 0.0)
	ai.step(0.1, carrier, defenders, t.offense, t.defense)
	assert_bool(carrier.style_command or carrier.turbo_command).is_false()
	# A new play lets go of everything.
	far.global_position = Vector3(0.0, 0.0, 40.0)
	ai.step(0.1, carrier, defenders, t.offense, t.defense)
	ai.reset()
	assert_bool(carrier.style_command or carrier.turbo_command).is_false()


func test_smart_counter_picks_the_best_move_for_the_tackle() -> void:
	var m := load("res://data/players/carrier_move_tuning.tres") as CarrierMoveTuning
	for attempt in [Tackle.Attempt.WRAP, Tackle.Attempt.BIG_HIT, Tackle.Attempt.DIVE]:
		var pick := CarrierMoveAI.counter_move(m, attempt, true)
		var spin := m.spin_evade_chance_wrap
		if attempt == Tackle.Attempt.BIG_HIT:
			spin = m.spin_evade_chance_big_hit
		elif attempt == Tackle.Attempt.DIVE:
			spin = m.spin_evade_chance_dive
		var truck := m.truck_evade_chance * (m.truck_big_hit_scale if attempt == Tackle.Attempt.BIG_HIT else 1.0)
		var best := maxf(m.juke_evade_chance, maxf(spin, truck))
		var got := m.juke_evade_chance
		if pick == CarrierMoveAI.Move.SPIN:
			got = spin
		elif pick == CarrierMoveAI.Move.TRUCK:
			got = truck
		assert_float(got).is_equal_approx(best, 0.0001)
	# With no turbo the truck is never picked.
	assert_int(CarrierMoveAI.counter_move(m, Tackle.Attempt.WRAP, false)).is_not_equal(CarrierMoveAI.Move.TRUCK)


func test_expected_attempt_reads_range_and_turbo() -> void:
	var d := _levels().base_defense
	assert_int(CarrierMoveAI.expected_attempt(d.wrap_range_yd * 0.5, false, d)).is_equal(Tackle.Attempt.WRAP)
	assert_int(CarrierMoveAI.expected_attempt(d.wrap_range_yd * 0.5, true, d)).is_equal(Tackle.Attempt.BIG_HIT)
	assert_int(CarrierMoveAI.expected_attempt(d.wrap_range_yd + 0.1, false, d)).is_equal(Tackle.Attempt.DIVE)
	assert_int(CarrierMoveAI.expected_attempt(1.0, true, null)).is_equal(Tackle.Attempt.WRAP)


## How many of 200 decisions pressed a move, with a defender 1 yard away.
func _moves_used(id: StringName) -> int:
	var t := _tunings(id)
	var carrier := _body(Vector3.ZERO)
	var defender := _body(Vector3(ArenaData.YARDS_TO_METERS, 0.0, 0.0))
	carrier.velocity = Vector3(0, 0, 8)
	carrier.movement.turbo = 1.0
	var ai := CarrierMoveAI.new()
	ai.rng.seed = 7
	var used := 0
	var defenders: Array[PlayerController] = [defender]
	for i in 200:
		if ai.step(t.offense.carrier_move_interval_s, carrier, defenders, t.offense, t.defense) != CarrierMoveAI.Move.NONE:
			used += 1
	return used


func test_harder_levels_use_moves_more_often() -> void:
	var rookie := _moves_used(&"rookie")
	var pro := _moves_used(&"pro")
	var all_pro := _moves_used(&"all_pro")
	assert_int(rookie).is_less(pro)
	assert_int(pro).is_less(all_pro)
	assert_int(rookie).is_greater(0)


func test_no_move_without_a_close_defender() -> void:
	var t := _tunings(&"legend")
	var carrier := _body(Vector3.ZERO)
	var far := _body(Vector3(0.0, 0.0, 40.0))
	var ai := CarrierMoveAI.new()
	var defenders: Array[PlayerController] = [far]
	for i in 50:
		assert_int(ai.step(1.0, carrier, defenders, t.offense, t.defense)).is_equal(CarrierMoveAI.Move.NONE)


func test_the_humans_carrier_is_left_alone() -> void:
	var t := _tunings(&"legend")
	var carrier := _body(Vector3.ZERO)
	carrier.human_controlled = true
	var defender := _body(Vector3(ArenaData.YARDS_TO_METERS, 0.0, 0.0))
	var ai := CarrierMoveAI.new()
	var defenders: Array[PlayerController] = [defender]
	for i in 50:
		assert_int(ai.step(1.0, carrier, defenders, t.offense, t.defense)).is_equal(CarrierMoveAI.Move.NONE)


func test_a_juke_goes_away_from_the_defender() -> void:
	var carrier := _body(Vector3.ZERO)
	carrier.velocity = Vector3(0, 0, 8)
	var right := CarrierMoves.right_of(carrier.velocity)
	var on_right := _body(right * 2.0)
	var on_left := _body(-right * 2.0)
	var ai := CarrierMoveAI.new()
	ai.press(carrier, CarrierMoveAI.Move.JUKE, on_right)
	assert_int(carrier.juke_command).is_equal(-1)
	ai.press(carrier, CarrierMoveAI.Move.JUKE, on_left)
	assert_int(carrier.juke_command).is_equal(1)
	ai.release(carrier)
	assert_int(carrier.juke_command).is_equal(0)


func test_truck_presses_turbo_and_the_arm_then_lets_go() -> void:
	var carrier := _body(Vector3.ZERO)
	var ai := CarrierMoveAI.new()
	ai.press(carrier, CarrierMoveAI.Move.TRUCK, carrier)
	assert_bool(carrier.turbo_command and carrier.stiff_arm_command).is_true()
	ai.release(carrier)
	assert_bool(carrier.turbo_command or carrier.stiff_arm_command).is_false()


# --- Comeback assist ---

func test_each_level_starts_with_the_gdd_comeback_setting() -> void:
	for id in IDS:
		assert_int(_tunings(id).comeback_assist).is_equal(int(COMEBACK[id]))


func test_nudge_applies_only_to_a_trailing_team_by_the_trigger() -> void:
	var t := _tunings(&"rookie")
	var trigger := t.comeback_trigger_points
	assert_int(ComebackNudge.nudge(DifficultyProfile.ComebackAssist.STRONG, -trigger, t)).is_equal(t.comeback_strong_nudge)
	assert_int(ComebackNudge.nudge(DifficultyProfile.ComebackAssist.LIGHT, -trigger, t)).is_equal(t.comeback_light_nudge)
	assert_int(ComebackNudge.nudge(DifficultyProfile.ComebackAssist.OFF, -trigger, t)).is_equal(0)
	assert_int(ComebackNudge.nudge(DifficultyProfile.ComebackAssist.STRONG, -trigger + 1, t)).is_equal(0)
	assert_int(ComebackNudge.nudge(DifficultyProfile.ComebackAssist.STRONG, 14, t)).is_equal(0)
	assert_int(t.comeback_strong_nudge).is_greater(t.comeback_light_nudge)


func test_the_option_beats_the_level_and_default_follows_it() -> void:
	var from_level := DifficultyProfile.ComebackAssist.LIGHT
	assert_int(ComebackNudge.resolve(&"default", from_level)).is_equal(from_level)
	assert_int(ComebackNudge.resolve(&"strong", from_level)).is_equal(DifficultyProfile.ComebackAssist.STRONG)
	assert_int(ComebackNudge.resolve(&"light", DifficultyProfile.ComebackAssist.OFF)).is_equal(DifficultyProfile.ComebackAssist.LIGHT)
	assert_int(ComebackNudge.resolve(&"off", from_level)).is_equal(DifficultyProfile.ComebackAssist.OFF)


func test_the_comeback_option_is_a_setting() -> void:
	var defaults := load("res://data/settings/default_settings.tres") as SettingsDefaults
	assert_str(String(defaults.values[&"gameplay"][&"comeback_assist"])).is_equal("default")
	assert_array(defaults.limits[&"gameplay"][&"comeback_assist"]["options"]).contains([&"default", &"strong", &"light", &"off"])


# --- Blend ---

func test_blending_between_levels_blends_the_extras() -> void:
	var levels := _levels()
	var pro := levels.profile(&"pro")
	var all_pro := levels.profile(&"all_pro")
	var mid := DifficultyRamp.blend(levels, (pro.ramp_d + all_pro.ramp_d) * 0.5)
	assert_int(mid.opponent_rating_bonus).is_between(0, 3)
	var lo := levels.move_chance(pro.move_usage)
	var hi := levels.move_chance(all_pro.move_usage)
	assert_float(mid.offense.carrier_move_chance).is_equal_approx((lo + hi) * 0.5, 0.0001)
