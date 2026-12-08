# Tests for the headless AI-vs-AI sim (issue #26): full games through the real
# match flow, repeatable seeds, 7v7 and 11v11, ball spotting, tries and the
# report files. Short quarters keep it fast; the 500-game run is done by hand
# (ai-sim-report skill), never in CI.
extends GdUnitTestSuite

const CONFIG_7V7 := "res://data/sim/sim_7v7.tres"
const ARENA_11V11 := "res://data/arenas/standard_11v11.tres"
const MainScript := preload("res://scripts/ai/sim/ai_sim_main.gd")


func _config(games: int = 2, seed_value: int = 1, quarter_s: float = 30.0) -> SimConfig:
	var c := (load(CONFIG_7V7) as SimConfig).duplicate() as SimConfig
	c.games = games
	c.seed_value = seed_value
	c.rules = c.rules.duplicate() as RulesConfig
	c.rules.quarter_length_sec = quarter_s
	return c


func _run(c: SimConfig) -> SimResult:
	var runner: SimRunner = auto_free(SimRunner.new())
	add_child(runner)
	return runner.run(c)


func test_the_shipped_config_is_valid() -> void:
	var c := load(CONFIG_7V7) as SimConfig
	assert_array(Array(c.validate())).is_empty()
	assert_int(c.games).is_equal(500)


func test_a_bad_config_is_refused() -> void:
	var c := _config()
	c.games = 0
	c.step_s = 0.0
	c.offense_playbook_dir = "res://nowhere"
	assert_int(c.validate().size()).is_greater_equal(3)
	assert_object(_run(c)).is_null()


func test_7v7_games_play_to_the_end_and_the_score_follows_the_rules() -> void:
	var c := _config(3)
	var r := _run(c)
	assert_int(r.games.size()).is_equal(3)
	assert_int(r.error_count()).is_equal(0)
	assert_array(r.issues).is_empty()
	for g in r.games:
		assert_bool(g["stuck"]).is_false()
		var expected := 0
		for p in r.plays:
			if p["game"] != g["game"] or p["is_try"]:
				continue
			if p["outcome"] == "TOUCHDOWN":
				expected += c.rules.touchdown_points
			elif p["result"] in ["TACKLED", "SAFETY"] and float(p["spot"]) + float(p["yards"]) <= 0.0:
				expected += c.rules.safety_points
		assert_int(int(g["score_0"]) + int(g["score_1"])).is_equal(expected)


func test_every_touchdown_is_followed_by_a_try() -> void:
	var r := _run(_config(3))
	var touchdowns := 0
	for i in r.plays.size() - 1:
		var p := r.plays[i]
		if not p["is_try"] and p["outcome"] == "TOUCHDOWN":
			touchdowns += 1
			assert_bool(r.plays[i + 1]["is_try"]).is_true()
	assert_int(touchdowns).is_greater(0)


func test_the_same_seed_repeats_and_another_seed_differs() -> void:
	var a := _run(_config(2, 7)).to_json()
	var b := _run(_config(2, 7)).to_json()
	var c := _run(_config(2, 8)).to_json()
	assert_str(a).is_equal(b)
	assert_str(a).is_not_equal(c)


func test_11v11_games_run_with_no_hard_coded_team_size() -> void:
	var c := _config(1)
	c.arena = load(ARENA_11V11)
	var d: Array[Play] = [_eleven_man_zone()]
	c.defense_plays = d
	assert_array(Array(c.validate())).is_empty()
	var r := _run(c)
	assert_int(r.games.size()).is_equal(1)
	assert_int(r.error_count()).is_equal(0)
	assert_int(r.plays.size()).is_greater(5)
	assert_str(r.plays[0]["defense_play"]).is_equal("Test 4-3 Cover 2")


func test_the_ball_is_spotted_where_the_play_ended() -> void:
	const L := 80.0
	for dir in [1, -1]:
		var h := AIPlayHarness.new()
		h.result = AIPlayHarness.Result.TACKLED
		h.yards_gained = 6.5
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([36.5, false])
		h.result = AIPlayHarness.Result.SAFETY
		h.yards_gained = -32.0
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([-2.0, false])
		h.result = AIPlayHarness.Result.TOUCHDOWN
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([L, false])
		for res in [AIPlayHarness.Result.INCOMPLETE, AIPlayHarness.Result.THROW_AWAY]:
			h.result = res
			assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([30.0, false])
		# Caught 50 yards from the offense's own goal line, whichever way it attacks.
		h.result = AIPlayHarness.Result.INTERCEPTED
		h.offense.ball_landing_yd = Vector2(3.0, 50.0 if dir == 1 else L - 50.0)
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([50.0, true])


func test_the_report_has_every_section_and_is_written() -> void:
	var c := _config(2)
	var r := _run(c)
	var md := r.to_markdown()
	for heading in ["Completion rate", "Yards per run play", "Yards per pass play", "Points per team",
			"SD", "Interception", "Sack", "Safety", "Turnover", "Timeout", "## Offense plays",
			"## Defense plays", "## Issues"]:
		assert_str(md).contains(heading)
	var data: Dictionary = JSON.parse_string(r.to_json())
	for key in ["completion_rate", "yards_per_play", "points_per_team_game", "score_spread_sd",
			"rate_touchdown", "rate_intercepted", "rate_sack", "rate_safety", "rate_turnover",
			"offense_plays", "defense_plays", "issues", "game_scores"]:
		assert_bool(data.has(key)).override_failure_message("missing " + key).is_true()
	var dir := OS.get_user_data_dir().path_join("sim_runner_test")
	var paths := MainScript.write_report(r, c, dir)
	assert_int(paths.size()).is_equal(2)
	for p in paths:
		assert_bool(FileAccess.file_exists(p)).is_true()
		DirAccess.remove_absolute(p)
	DirAccess.remove_absolute(dir)


func test_command_line_options_are_parsed_and_checked() -> void:
	var o := MainScript.parse_args(PackedStringArray(["--games", "12", "--seed", "4", "--out", "x"]))
	assert_int(o["games"]).is_equal(12)
	assert_int(o["seed"]).is_equal(4)
	assert_str(o["out"]).is_equal("x")
	assert_str(o["config"]).is_equal(MainScript.DEFAULT_CONFIG)
	for bad in [["--games", "0"], ["--games", "many"], ["--speed", "1"], ["--seed"]]:
		assert_bool(MainScript.parse_args(PackedStringArray(bad)).has("error")).is_true()


func _eleven_man_zone() -> Play:
	var f := FormationFixtures.formation("Test 4-3", Formation.Side.DEFENSE, [
		FormationFixtures.slot(&"DE1", -4, 1), FormationFixtures.slot(&"DT1", -1, 1),
		FormationFixtures.slot(&"DT2", 1, 1), FormationFixtures.slot(&"DE2", 4, 1),
		FormationFixtures.slot(&"LB1", -5, 5), FormationFixtures.slot(&"LB2", 0, 5),
		FormationFixtures.slot(&"LB3", 5, 5), FormationFixtures.slot(&"CB1", -18, 6),
		FormationFixtures.slot(&"CB2", 18, 6), FormationFixtures.slot(&"S1", -8, 13),
		FormationFixtures.slot(&"S2", 8, 13),
	])
	var play := Play.new()
	play.display_name = "Test 4-3 Cover 2"
	play.category = Play.Category.ZONE
	play.formation = f
	var list: Array[PlayAssignment] = []
	for role in [&"DE1", &"DT1", &"DT2", &"DE2"]:
		list.append(FormationFixtures.assignment(role, PlayAssignment.Kind.BLITZ, PackedVector2Array([Vector2(0.5, 3)])))
	var marks := {&"LB1": Vector2(-8, 7), &"LB2": Vector2(0, 8), &"LB3": Vector2(8, 7),
		&"CB1": Vector2(-18, 8), &"CB2": Vector2(18, 8), &"S1": Vector2(-10, 18), &"S2": Vector2(10, 18)}
	for role: StringName in marks:
		var a := FormationFixtures.assignment(role, PlayAssignment.Kind.ZONE)
		a.zone_landmark_yd = marks[role]
		list.append(a)
	play.assignments = list
	return play
