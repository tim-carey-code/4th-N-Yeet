# Tests for MatchupPreview (issue #361).
extends GdUnitTestSuite


func _roster(name_str: String, base_rating: int) -> TeamRoster:
	var r := TeamRoster.new()
	r.team_name = name_str
	for i in 7:
		var p := PlayerData.new()
		p.first_name = name_str
		p.last_name = "P%d" % (i + 1)
		p.jersey = i + 1
		p.speed = base_rating + (2 if i == 0 else 0)
		p.throw_power = base_rating
		p.throw_accuracy = base_rating
		p.catching = base_rating
		p.tackling = base_rating
		p.awareness = base_rating
		r.players.append(p)
	return r


func test_compare_identifies_stronger_team_and_star_players() -> void:
	var strong := _roster("Wreckers", 85)
	var under := _roster("Bandits", 72)
	var cmp := MatchupPreview.compare(strong, under)
	assert_int(int(cmp["edge_team"])).is_equal(0)
	assert_int(int(cmp["overall_diff"])).is_greater(0)
	assert_float(float(cmp["speed_diff"])).is_greater(0.0)
	var home: Dictionary = cmp["home"]
	assert_str(str(home["team_name"])).is_equal("Wreckers")
	assert_int(int(home["star_jersey"])).is_equal(1)


func test_compare_handles_empty_rosters_cleanly() -> void:
	var empty := TeamRoster.new()
	var cmp := MatchupPreview.compare(empty, empty)
	assert_int(int(cmp["edge_team"])).is_equal(-1)
	assert_int(int(cmp["overall_diff"])).is_equal(0)
