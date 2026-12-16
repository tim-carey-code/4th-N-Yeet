# gdUnit4 tests for the Crush the Carrier scoreboard and its tuning.
extends GdUnitTestSuite

const TUNING := preload("res://data/rules/crush_carrier_tuning.tres")


func _tuning() -> CrushCarrierTuning:
	var t := TUNING.duplicate() as CrushCarrierTuning
	t.carry_points_per_sec = 2.0
	t.carry_ramp_per_sec = 0.5
	t.carry_ramp_cap_sec = 8.0
	t.points_wrap = 10
	t.points_big_hit = 25
	t.points_wall_slam = 10
	t.points_forced_fumble = 20
	t.points_by_tier = [0, 5, 10, 20] as Array[int]
	t.points_beat_tackle = 8
	t.style_beat_multiplier = 2.0
	return t


func test_shipped_tuning_validates() -> void:
	assert_that(TUNING.validate()).is_empty()


func test_tuning_rejects_bad_values() -> void:
	var t := _tuning()
	t.player_count = 1
	t.round_sec = 0.0
	t.points_by_tier = [1, 2] as Array[int]
	t.silver_score = t.bronze_score - 1
	assert_int(t.validate().size()).is_greater_equal(4)


func test_medal_by_score() -> void:
	var t := _tuning()
	assert_that(t.medal_key_for(t.gold_score)).is_equal(&"HUD_MINIGAME_TIER_GOLD")
	assert_that(t.medal_key_for(t.silver_score)).is_equal(&"HUD_MINIGAME_TIER_SILVER")
	assert_that(t.medal_key_for(t.bronze_score)).is_equal(&"HUD_MINIGAME_TIER_BRONZE")
	assert_that(t.medal_key_for(0)).is_equal(&"HUD_MINIGAME_TIER_NONE")


func test_carry_rate_ramps_and_caps() -> void:
	var s := CrushCarrierScore.new(_tuning(), 3)
	assert_float(s.carry_rate(0.0)).is_equal_approx(2.0, 0.001)
	assert_float(s.carry_rate(4.0)).is_equal_approx(4.0, 0.001)
	assert_float(s.carry_rate(30.0)).is_equal_approx(6.0, 0.001)


func test_carrier_banks_whole_points_and_a_new_carrier_starts_fresh() -> void:
	var s := CrushCarrierScore.new(_tuning(), 3)
	assert_int(s.advance_carry(1.0)).is_equal(0)  # nobody holds it
	s.set_carrier(1)
	var total := 0
	for i in 60:  # one second at 60 Hz
		total += s.advance_carry(1.0 / 60.0)
	# 2 points/s ramping to 2.5 over the second: about 2.25 points, 2 whole.
	assert_int(total).is_equal(2)
	assert_int(s.scores[1]).is_equal(2)
	assert_float(s.held_sec).is_equal_approx(1.0, 0.001)
	s.set_carrier(2)
	assert_float(s.held_sec).is_equal(0.0)
	s.advance_carry(0.5)
	assert_int(s.scores[2]).is_equal(1)
	assert_int(s.scores[1]).is_equal(2)


func test_hits_score_by_outcome_tier_and_wall() -> void:
	var s := CrushCarrierScore.new(_tuning(), 3)
	var heard: Array = []
	s.scored.connect(func(p: int, pts: int, key: StringName) -> void: heard.append([p, pts, key]))
	assert_int(s.record_down(0, Tackle.Outcome.WRAP, HitTier.Tier.LIGHT)).is_equal(10)
	assert_int(s.record_down(0, Tackle.Outcome.BIG_HIT, HitTier.Tier.MONSTER)).is_equal(45)
	assert_int(s.record_down(2, Tackle.Outcome.WRAP, HitTier.Tier.SOLID, true)).is_equal(25)
	assert_int(s.record_forced_fumble(1)).is_equal(20)
	assert_int(s.record_down(-1, Tackle.Outcome.WRAP, 0)).is_equal(0)
	assert_array(s.scores).contains_exactly([55, 20, 25])
	assert_that(heard[1][2]).is_equal(&"HUD_CRUSH_EVT_BIG_HIT")
	assert_that(heard[2][2]).is_equal(&"HUD_CRUSH_EVT_WALL_SLAM")
	assert_that(heard[3][2]).is_equal(&"HUD_CRUSH_EVT_FUMBLE")


func test_beating_a_tackle_pays_double_with_style() -> void:
	var s := CrushCarrierScore.new(_tuning(), 2)
	assert_int(s.record_beat_tackle(0, false)).is_equal(8)
	assert_int(s.record_beat_tackle(1, true)).is_equal(16)


func test_standings_and_places_with_ties() -> void:
	var s := CrushCarrierScore.new(_tuning(), 4)
	s.scores = [10, 30, 10, 5] as Array[int]
	assert_array(s.standings()).contains_exactly([1, 0, 2, 3])
	assert_int(s.place_of(1)).is_equal(1)
	assert_int(s.place_of(0)).is_equal(2)
	assert_int(s.place_of(2)).is_equal(2)
	assert_int(s.place_of(3)).is_equal(4)
