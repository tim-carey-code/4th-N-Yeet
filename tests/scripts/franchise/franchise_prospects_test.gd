# Tests for prospect generation and scouting (issue #194, docs/gdd/09): seeded
# pools, the shown rating ranges narrowing with scout points, and the hidden
# potential grade A to D.
extends GdUnitTestSuite

const TUNING := "res://data/franchise/franchise_tuning.tres"


func _tuning() -> FranchiseTuning:
	return load(TUNING) as FranchiseTuning


func _pool(seed_value: int, count: int = 0) -> Array[FranchiseProspects.Prospect]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return FranchiseProspects.generate_pool(count if count > 0
		else _tuning().street_pool_size, rng, _tuning())


func test_the_same_seed_generates_the_same_pool() -> void:
	var a := _pool(4)
	var b := _pool(4)
	assert_int(a.size()).is_equal(b.size())
	for i in a.size():
		assert_str(JSON.stringify(a[i].to_dict(), "", true)).is_equal(JSON.stringify(b[i].to_dict(), "", true))
	var c := _pool(5)
	assert_str(JSON.stringify(c[0].to_dict(), "", true)) \
		.is_not_equal(JSON.stringify(a[0].to_dict(), "", true))


func test_a_pool_is_well_formed() -> void:
	var t := _tuning()
	var pool := _pool(7)
	assert_int(pool.size()).is_equal(t.street_pool_size)
	var ids := {}
	var names := {}
	for p in pool:
		ids[p.id] = true
		names[p.display_name()] = true
		assert_str(p.first_name).is_not_empty()
		assert_str(p.last_name).is_not_empty()
		assert_int(p.age).is_between(t.prospect_age_min, t.prospect_age_max)
		assert_int(p.jersey).is_between(PlayerData.JERSEY_MIN, PlayerData.JERSEY_MAX)
		assert_int(p.archetype).is_between(0, PlayerData.Archetype.size() - 1)
		assert_int(p.height_in).is_between(PlayerData.HEIGHT_MIN_IN, PlayerData.HEIGHT_MAX_IN)
		assert_int(p.weight_lb).is_between(PlayerData.WEIGHT_MIN_LB, PlayerData.WEIGHT_MAX_LB)
		assert_int(p.dominant_hand).is_between(0, PlayerData.Hand.size() - 1)
		assert_int(p.retirement_age).is_between(t.retirement_age_min,
			t.retirement_age_min + t.retirement_age_weights.size() - 1)
		assert_int(p.scouted_points).is_equal(0)
		# Every rating present and inside the prospect range (plus the boost).
		var boosted: Array = FranchiseProspects.ARCHETYPE_RATINGS[p.archetype]
		var best := 0
		for r in PlayerData.RATING_NAMES:
			var v := p.ratings.get(String(r), -1) as int
			assert_int(v).is_greater_equal(t.prospect_rating_min)
			assert_int(v).is_less_equal(mini(t.prospect_rating_max + t.prospect_archetype_boost,
				t.rating_cap))
			best = maxi(best, v)
		# The archetype's key ratings were rolled up by the boost.
		for r in boosted:
			assert_int(p.ratings[String(r)]).is_greater_equal(t.prospect_rating_min + t.prospect_archetype_boost)
		# Potential is the growth cap: never below what he already has.
		assert_int(p.potential).is_between(best, t.prospect_potential_max)
	# Ids and full names are unique.
	assert_int(ids.size()).is_equal(pool.size())
	assert_int(names.size()).is_equal(pool.size())


func test_rating_ranges_show_a_window_around_the_truth() -> void:
	var t := _tuning()
	var p := _pool(3)[0]
	var ranges := p.ranges(t)
	assert_int(ranges.size()).is_equal(PlayerData.RATING_NAMES.size())
	for r in ranges:
		var window: Array = ranges[r]
		assert_int(int(window[1]) - int(window[0]) + 1).is_equal(t.scout_range_width_start)
		assert_int(int(window[0])).is_less_equal(int(p.ratings[r]))
		assert_int(int(window[1])).is_greater_equal(int(p.ratings[r]))
	# A window clamps at the rating cap without dropping the truth (and the
	# floor works the same way, mirrored).
	var near_cap := FranchiseProspects.Prospect.new()
	near_cap.ratings = {"speed": t.rating_cap}
	var clamped: Array = near_cap.ranges(t)["speed"]
	assert_int(int(clamped[1])).is_equal(t.rating_cap)
	assert_int(int(clamped[0])).is_less_equal(t.rating_cap)
	var at_floor := FranchiseProspects.Prospect.new()
	at_floor.ratings = {"speed": t.rating_floor}
	var floored: Array = at_floor.ranges(t)["speed"]
	assert_int(int(floored[0])).is_equal(t.rating_floor)
	assert_int(int(floored[1])).is_greater_equal(t.rating_floor)


func test_scout_points_narrow_the_ranges_until_the_floor() -> void:
	var t := _tuning()
	var p := _pool(3)[0]
	var last := p.ranges(t)
	var steps := (t.scout_range_width_start - t.scout_range_width_min) \
		/ t.scout_range_narrow_per_point
	for i in steps + 2:
		p.scouted_points += 1
		var now := p.ranges(t)
		for r in now:
			var window: Array = now[r]
			# Still the truth, never wider than before, never under the minimum.
			assert_int(int(window[0])).is_less_equal(int(p.ratings[r]))
			assert_int(int(window[1])).is_greater_equal(int(p.ratings[r]))
			assert_int(int(window[1]) - int(window[0]) + 1).is_less_equal(int(last[r][1]) - int(last[r][0]) + 1)
			assert_int(int(window[1]) - int(window[0]) + 1).is_greater_equal(t.scout_range_width_min)
		last = now
	# Saturated: more points change nothing.
	p.scouted_points += 5
	assert_str(JSON.stringify(p.ranges(t), "", true)).is_equal(JSON.stringify(last, "", true))


func test_the_potential_grade_stays_hidden_until_revealed() -> void:
	var t := _tuning()
	var p := _pool(3)[0]
	assert_bool(p.is_revealed(t)).is_false()
	assert_str(p.revealed_grade(t)).is_empty()
	p.scouted_points = t.scout_points_to_reveal - 1
	assert_str(p.revealed_grade(t)).is_empty()
	p.scouted_points = t.scout_points_to_reveal
	assert_bool(p.is_revealed(t)).is_true()
	assert_str(p.revealed_grade(t)).is_equal(FranchiseProspects.grade(p.potential, t))


func test_potential_grades_run_a_to_d() -> void:
	var t := _tuning()
	assert_str(FranchiseProspects.grade(t.grade_a_min, t)).is_equal("A")
	assert_str(FranchiseProspects.grade(t.grade_b_min, t)).is_equal("B")
	assert_str(FranchiseProspects.grade(t.grade_c_min, t)).is_equal("C")
	assert_str(FranchiseProspects.grade(t.grade_c_min - 1, t)).is_equal("D")
	assert_str(FranchiseProspects.grade(t.grade_a_min - 1, t)).is_equal("B")


func test_a_prospect_round_trips_through_its_dictionary() -> void:
	var p := _pool(3)[0]
	p.scouted_points = 2
	var back := FranchiseProspects.Prospect.from_dict(p.to_dict())
	assert_str(JSON.stringify(back.to_dict(), "", true)).is_equal(JSON.stringify(p.to_dict(), "", true))


func test_a_recruit_is_in_its_own_age_range() -> void:
	var t := _tuning()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var seen_min := 99
	var seen_max := 0
	for i in 20:
		var p := FranchiseProspects.generate_one(i, rng, t, t.recruit_age_min, t.recruit_age_max)
		assert_int(p.age).is_between(t.recruit_age_min, t.recruit_age_max)
		seen_min = mini(seen_min, p.age)
		seen_max = maxi(seen_max, p.age)
	assert_int(seen_max).is_greater(t.recruit_age_min)
	assert_int(seen_min).is_less(t.recruit_age_max)


func test_the_draft_score_is_deterministic_and_potential_weighted() -> void:
	var t := _tuning()
	var a := _pool(3)[0]
	assert_int(a.draft_score()).is_equal(a.potential * 2 + a.avg_rating())
	assert_int(a.draft_score()).is_equal(a.draft_score())
