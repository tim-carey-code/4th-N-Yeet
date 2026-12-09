# Tests for team XP, levels, attribute points and the offseason (issue #181,
# docs/gdd/09).
extends GdUnitTestSuite

const TUNING := "res://data/franchise/franchise_tuning.tres"


func _tuning() -> FranchiseTuning:
	return load(TUNING) as FranchiseTuning


func _player(age: int, rating: int, potential: int, retirement_age: int = 40) -> FranchisePlayer:
	var p := FranchisePlayer.new()
	p.first_name = "Test"
	p.last_name = "Player"
	p.age = age
	for r in PlayerData.RATING_NAMES:
		p.set_rating(r, rating)
	p.potential = potential
	p.retirement_age = retirement_age
	return p


func test_the_tuning_validates() -> void:
	assert_array(Array(_tuning().validate())).is_empty()


func test_attribute_point_rewards_use_nonnegative_tuning() -> void:
	var tuning := _tuning().duplicate() as FranchiseTuning
	tuning.points_per_loss = 0
	tuning.points_per_win = 5
	tuning.points_per_tie = 3
	assert_array(Array(tuning.validate())).is_empty()
	assert_int(FranchiseProgression.game_attribute_points(-1, tuning)).is_equal(0)
	assert_int(FranchiseProgression.game_attribute_points(1, tuning)).is_equal(5)
	assert_int(FranchiseProgression.game_attribute_points(0, tuning)).is_equal(3)
	for key: String in ["points_per_loss", "points_per_win", "points_per_tie"]:
		tuning.set(key, -1)
		assert_array(Array(tuning.validate())).contains(["%s must be 0 or more" % key])


func test_game_xp_follows_the_gdd_table() -> void:
	var t := _tuning()
	# Win, 3 TDs, 450 style points (4 XP), 2 challenges.
	var stats := {"touchdowns": 3, "style_points": 450, "challenges": 2}
	assert_int(FranchiseProgression.game_xp(1, FranchiseSchedule.REGULAR, stats, t)).is_equal(100 + 30 + 4 + 50)
	assert_int(FranchiseProgression.game_xp(-1, FranchiseSchedule.REGULAR, {}, t)).is_equal(40)
	# Only the challenges offered count.
	assert_int(FranchiseProgression.game_xp(-1, FranchiseSchedule.REGULAR, {"challenges": 5}, t)).is_equal(40 + 75)
	# Playoff win +150; the championship adds +300 on top.
	assert_int(FranchiseProgression.game_xp(1, FranchiseSchedule.SEMIFINAL, {}, t)).is_equal(250)
	assert_int(FranchiseProgression.game_xp(1, FranchiseSchedule.CHAMPIONSHIP, {}, t)).is_equal(550)
	assert_int(FranchiseProgression.game_xp(-1, FranchiseSchedule.CHAMPIONSHIP, {}, t)).is_equal(40)


func test_scout_points_come_from_wins_and_challenges() -> void:
	var t := _tuning()
	assert_int(FranchiseProgression.game_scout_points(1, FranchiseSchedule.REGULAR,
		{"challenges": 2}, t)).is_equal(t.scout_points_per_win + 2 * t.scout_points_per_challenge)
	assert_int(FranchiseProgression.game_scout_points(-1, FranchiseSchedule.REGULAR, {}, t)).is_equal(0)
	# A playoff win adds the playoff bonus on top; capped at the challenges offered.
	assert_int(FranchiseProgression.game_scout_points(1, FranchiseSchedule.CHAMPIONSHIP,
		{"challenges": 9}, t)).is_equal(t.scout_points_per_win + t.scout_points_per_playoff_win
		+ t.challenges_per_game * t.scout_points_per_challenge)
	assert_int(FranchiseProgression.game_scout_points(-1, FranchiseSchedule.SEMIFINAL,
		{"challenges": 1}, t)).is_equal(t.scout_points_per_challenge)


func test_respec_costs_a_level_and_refunds_the_bought_points() -> void:
	var t := _tuning()
	var p := FranchiseProgression.TeamProgress.new()
	p.level = 3
	p.unspent_points = 0
	var pl := _player(24, 80, 99)
	assert_bool(FranchiseProgression.respec(p, pl, t)).is_false()
	p.unspent_points = 5
	assert_bool(FranchiseProgression.try_raise(p, pl, &"speed", t)).is_true()
	assert_bool(FranchiseProgression.try_raise(p, pl, &"agility", t)).is_true()
	assert_bool(FranchiseProgression.try_raise(p, pl, &"agility", t)).is_true()
	assert_int(pl.spent_points).is_equal(3)
	assert_int(pl.boosts["speed"]).is_equal(1)
	assert_int(pl.boosts["agility"]).is_equal(2)
	assert_int(p.unspent_points).is_equal(2)
	# Respec: the team drops a level, the ratings go back, the points return.
	assert_bool(FranchiseProgression.respec(p, pl, t)).is_true()
	assert_int(p.level).is_equal(2)
	assert_int(pl.get_rating(&"speed")).is_equal(80)
	assert_int(pl.get_rating(&"agility")).is_equal(80)
	assert_int(p.unspent_points).is_equal(5)
	assert_dict(pl.boosts).is_empty()
	assert_int(pl.spent_points).is_equal(0)
	# Nothing left to respec.
	assert_bool(FranchiseProgression.respec(p, pl, t)).is_false()


func test_respec_never_drops_the_last_level_or_below_the_floor() -> void:
	var t := _tuning()
	var p := FranchiseProgression.TeamProgress.new()
	p.level = 1
	p.unspent_points = 1
	var pl := _player(24, t.rating_floor, 99)
	assert_bool(FranchiseProgression.try_raise(p, pl, &"strength", t)).is_true()
	assert_int(pl.get_rating(&"strength")).is_equal(t.rating_floor + 1)
	# Level 1 has nothing to give up.
	assert_bool(FranchiseProgression.respec(p, pl, t)).is_false()
	# The rating declined back to the floor; the respec keeps it there.
	p.level = 2
	pl.set_rating(&"strength", t.rating_floor)
	assert_bool(FranchiseProgression.respec(p, pl, t)).is_true()
	assert_int(pl.get_rating(&"strength")).is_equal(t.rating_floor)
	assert_int(p.unspent_points).is_equal(1)


func test_levels_cost_200_then_50_more_each() -> void:
	var t := _tuning()
	assert_int(t.xp_for_level(1)).is_equal(200)
	assert_int(t.xp_for_level(2)).is_equal(250)
	assert_int(t.xp_for_level(3)).is_equal(300)
	var p := FranchiseProgression.TeamProgress.new()
	assert_int(FranchiseProgression.add_xp(p, 199, t)).is_equal(0)
	assert_int(FranchiseProgression.add_xp(p, 1, t)).is_equal(1)
	assert_int(p.level).is_equal(2)
	assert_int(p.unspent_points).is_equal(1)
	# 250 + 300 in one go: two levels, the rest carried.
	assert_int(FranchiseProgression.add_xp(p, 560, t)).is_equal(2)
	assert_int(p.level).is_equal(4)
	assert_int(p.xp_into_level).is_equal(10)
	assert_int(p.unspent_points).is_equal(3)
	assert_int(p.xp_total).is_equal(760)


func test_points_buy_one_up_to_85_and_cost_two_above() -> void:
	var t := _tuning()
	var p := FranchiseProgression.TeamProgress.new()
	p.unspent_points = 4
	var pl := _player(24, 84, 99)
	assert_bool(FranchiseProgression.try_raise(p, pl, &"speed", t)).is_true()
	assert_int(pl.get_rating(&"speed")).is_equal(85)
	assert_int(p.unspent_points).is_equal(3)
	assert_bool(FranchiseProgression.try_raise(p, pl, &"speed", t)).is_true()
	assert_int(pl.get_rating(&"speed")).is_equal(86)
	assert_int(p.unspent_points).is_equal(1)
	# 1 point left, a +1 above 85 costs 2: refused, and the point carries over.
	assert_bool(FranchiseProgression.try_raise(p, pl, &"speed", t)).is_false()
	assert_int(p.unspent_points).is_equal(1)
	assert_bool(FranchiseProgression.try_raise(p, pl, &"not_a_rating", t)).is_false()


func test_potential_caps_a_rating() -> void:
	var t := _tuning()
	var p := FranchiseProgression.TeamProgress.new()
	p.unspent_points = 10
	var pl := _player(24, 70, 71)
	assert_bool(FranchiseProgression.try_raise(p, pl, &"agility", t)).is_true()
	assert_bool(FranchiseProgression.try_raise(p, pl, &"agility", t)).is_false()
	assert_int(pl.get_rating(&"agility")).is_equal(71)
	assert_int(p.unspent_points).is_equal(9)


func test_retirement_ages_stay_in_31_to_38_and_mostly_33_to_35() -> void:
	var t := _tuning()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var middle := 0
	for i in 1000:
		var a := FranchisePlayer.roll_retirement_age(rng, t)
		assert_int(a).is_between(31, 38)
		if a >= 33 and a <= 35:
			middle += 1
	assert_int(middle).is_greater(500)


func test_offseason_ages_grows_young_players_and_declines_old_ones() -> void:
	var t := _tuning()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var young := _player(22, 70, 90)
	var old := _player(31, 70, 90)
	var roster: Array[FranchisePlayer] = [young, old]
	FranchiseOffseason.run(roster, rng, t)
	assert_int(young.age).is_equal(23)
	assert_int(old.age).is_equal(32)
	var young_sum := 0
	var old_sum := 0
	for r in PlayerData.RATING_NAMES:
		young_sum += young.get_rating(r)
		old_sum += old.get_rating(r)
	var base := 70 * PlayerData.RATING_NAMES.size()
	assert_int(young_sum).is_equal(base + t.young_growth_ratings * t.young_growth_amount)
	assert_int(old_sum).is_equal(base - t.decline_ratings * t.decline_amount)


func test_growth_never_passes_potential() -> void:
	var t := _tuning()
	var rng := RandomNumberGenerator.new()
	var young := _player(20, 75, 75)
	var roster: Array[FranchisePlayer] = [young]
	FranchiseOffseason.run(roster, rng, t)
	for r in PlayerData.RATING_NAMES:
		assert_int(young.get_rating(r)).is_less_equal(75)


func test_final_season_is_tagged_a_year_before_retiring() -> void:
	var t := _tuning()
	var rng := RandomNumberGenerator.new()
	var p := _player(32, 70, 90, 34)
	p.update_final_season()
	assert_bool(p.final_season).is_false()
	var roster: Array[FranchisePlayer] = [p]
	# Age 33: next offseason he turns 34 and retires, so this season is his last.
	assert_array(FranchiseOffseason.run(roster, rng, t)).is_empty()
	assert_bool(p.final_season).is_true()
	var retired := FranchiseOffseason.run(roster, rng, t)
	assert_int(retired.size()).is_equal(1)
	assert_array(roster).is_empty()
