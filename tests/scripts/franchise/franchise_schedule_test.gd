# Tests for the round-robin schedule, the playoff bracket and the standings
# (issue #181, docs/gdd/09).
extends GdUnitTestSuite


func _teams(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("t%d" % i)
	return out


func test_every_pair_meets_once_and_each_team_plays_once_a_week() -> void:
	for n in [4, 8, 10]:
		var teams := _teams(n)
		var games := FranchiseSchedule.round_robin(teams, 7)
		assert_int(games.size()).is_equal(n * (n - 1) / 2)
		var pairs := {}
		var per_week := {}
		for g in games:
			assert_str(g["home"]).is_not_equal(g["away"])
			var key := [g["home"], g["away"]]
			key.sort()
			assert_bool(pairs.has(str(key))).override_failure_message("%s met twice" % str(key)).is_false()
			pairs[str(key)] = true
			var w: Dictionary = per_week.get_or_add(g["week"], {})
			for t in [g["home"], g["away"]]:
				assert_bool(w.has(t)).override_failure_message("%s twice in week %d" % [t, g["week"]]).is_false()
				w[t] = true
		assert_int(per_week.size()).is_equal(n - 1)
		for w in per_week.values():
			assert_int(w.size()).is_equal(n)


func test_the_same_seed_gives_the_same_schedule() -> void:
	var a := FranchiseSchedule.round_robin(_teams(8), 3)
	var b := FranchiseSchedule.round_robin(_teams(8), 3)
	var c := FranchiseSchedule.round_robin(_teams(8), 4)
	assert_str(str(a)).is_equal(str(b))
	assert_str(str(a)).is_not_equal(str(c))


func test_an_odd_league_is_refused() -> void:
	assert_array(FranchiseSchedule.round_robin(_teams(7), 1)).is_empty()


func test_the_bracket_is_one_v_four_and_two_v_three() -> void:
	var seeds: Array[String] = ["a", "b", "c", "d"]
	var semis := FranchiseSchedule.semifinals(seeds, 30, 8)
	assert_str(semis[0]["home"] + semis[0]["away"]).is_equal("ad")
	assert_str(semis[1]["home"] + semis[1]["away"]).is_equal("bc")
	var final := FranchiseSchedule.championship("c", "a", seeds, 32, 9)
	assert_str(final["home"]).is_equal("a")
	assert_str(final["kind"]).is_equal(FranchiseSchedule.CHAMPIONSHIP)


func _played(home: String, away: String, hp: int, ap: int) -> Dictionary:
	var g := FranchiseSchedule.new_game(0, 1, FranchiseSchedule.REGULAR, home, away)
	g["played"] = true
	g["home_pts"] = hp
	g["away_pts"] = ap
	return g


func _order(teams: Array[String], games: Array[Dictionary]) -> String:
	return "".join(FranchiseStandings.table(teams, games).map(func(r: Dictionary) -> String: return r["team"]))


func test_standings_order_by_win_pct_then_differential_then_points_then_head_to_head() -> void:
	var teams: Array[String] = ["a", "b", "c", "d"]
	# Win percentage: c 2-0 beats everyone at 1-1 or worse.
	var games: Array[Dictionary] = [_played("c", "a", 10, 0), _played("c", "d", 10, 0),
		_played("a", "b", 30, 0), _played("b", "d", 7, 0)]
	assert_str(_order(teams, games).substr(0, 1)).is_equal("c")
	# a (1-1, +20) ahead of b (1-1, -23) on point differential.
	assert_str(_order(teams, games)).is_equal("cabd")
	# Same record and differential: more points scored first.
	var by_points: Array[Dictionary] = [_played("a", "c", 20, 10), _played("b", "d", 11, 1)]
	assert_str(_order(teams, by_points).substr(0, 2)).is_equal("ab")
	# a and b level on record (1-1), differential (0) and points (10): a beat b,
	# so a goes first even though the league lists b first.
	var league: Array[String] = ["b", "a", "c", "d"]
	var h2h: Array[Dictionary] = [_played("a", "b", 10, 7), _played("c", "a", 3, 0), _played("b", "d", 3, 0)]
	assert_str(_order(league, h2h)).is_equal("cabd")


func test_a_three_way_circle_falls_back_to_league_order() -> void:
	# a beat b, b beat c, c beat a, all 14-7: level on everything, and
	# head-to-head goes round in a circle, so league order decides.
	var league: Array[String] = ["c", "a", "b", "d"]
	var circle: Array[Dictionary] = [_played("a", "b", 14, 7), _played("b", "c", 14, 7), _played("c", "a", 14, 7)]
	assert_str(_order(league, circle)).is_equal("cabd")
	var other_order: Array[String] = ["b", "c", "a", "d"]
	assert_str(_order(other_order, circle)).is_equal("bcad")


func test_a_tie_counts_as_half_a_win() -> void:
	var teams: Array[String] = ["a", "b", "c", "d"]
	var games: Array[Dictionary] = [_played("a", "b", 7, 7), _played("c", "d", 0, 3), _played("c", "a", 3, 0)]
	var rows := FranchiseStandings.table(teams, games)
	var a: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r["team"] == "a")[0]
	assert_int(a["ties"]).is_equal(1)
	assert_float(FranchiseStandings.win_pct(a)).is_equal_approx(0.25, 0.0001)
