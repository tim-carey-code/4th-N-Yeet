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
			if p["game"] != g["game"]:
				continue
			if p["is_try"]:
				# A good try: 1 for a run try, 2 for a pass try; the defense
				# can score on a return.
				expected += int(p["points"]) + int(p["defense_points"])
			elif p["outcome"] == "TOUCHDOWN":
				expected += c.rules.touchdown_points
			elif p["safety"]:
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
	var o: Array[Play] = [_eleven_man_pass()]
	var d: Array[Play] = [_eleven_man_zone()]
	c.offense_plays = o
	c.defense_plays = d
	assert_array(Array(c.validate())).is_empty()
	var r := _run(c)
	assert_int(r.games.size()).is_equal(1)
	assert_int(r.error_count()).is_equal(0)
	assert_int(r.plays.size()).is_greater(5)
	assert_str(r.plays[0]["offense_play"]).is_equal("Test 11v11 Pass")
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
		# Float error can't move a safety back onto the field.
		h.yards_gained = -29.999999
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([0.0, false])
		h.result = AIPlayHarness.Result.TOUCHDOWN
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([L, false])
		for res in [AIPlayHarness.Result.INCOMPLETE, AIPlayHarness.Result.THROW_AWAY]:
			h.result = res
			assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([30.0, false])
		# Caught 50 yards from the offense's own goal line, whichever way it attacks.
		h.result = AIPlayHarness.Result.INTERCEPTED
		h.offense.ball_landing_yd = Vector2(3.0, 50.0 if dir == 1 else L - 50.0)
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([50.0, true])
		# A play cut off by max_play_s: where the carrier is, or the line with none.
		h.result = AIPlayHarness.Result.TIMEOUT
		h.offense.ball_carrier_role = &""
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([30.0, false])
		var b := PlayerBrain.new()
		b.position_yd = Vector2(0.0, 42.0 if dir == 1 else L - 42.0)
		h.offense.brains[&"HB"] = b
		h.offense.ball_carrier_role = &"HB"
		assert_array(SimRunner.spot_after(h, 30.0, dir, L)).is_equal([42.0, false])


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


func test_play_flags_are_consistent() -> void:
	var c := _config(16)
	# The headless harness has no throw windup, so the quick release gets nearly
	# every ball out before a sack there. Turn it off so the sack flag shows up;
	# the live CPU offense probe (scenes/tools/cpu_offense_probe.tscn) measures sacks.
	c.offense_tuning = c.offense_tuning.duplicate() as OffenseAITuning
	c.offense_tuning.qb_hot_pressure_radius_yd = 0.0
	c.offense_tuning.qb_wide_open_separation_yd = 0.0
	c.offense_tuning.qb_scramble_throw_separation_yd = 0.0
	var r := _run(c)
	var counts := {"sack": 0, "complete": 0, "success": 0, "turnover_on_downs": 0}
	for p in r.plays:
		for k in counts:
			counts[k] += 1 if p[k] else 0
		if p["sack"]:
			assert_bool(p["pass_play"]).is_true()
			assert_bool(p["pass_attempt"]).is_false()
		if p["complete"]:
			assert_bool(p["pass_attempt"]).is_true()
			assert_str(p["result"]).is_not_equal("INCOMPLETE")
			assert_str(p["result"]).is_not_equal("INTERCEPTED")
		if p["result"] == "THROW_AWAY":
			assert_bool(p["pass_attempt"]).is_true()
		if p["turnover_on_downs"]:
			assert_int(p["down"]).is_equal(c.rules.downs_per_series)
			assert_bool(p["success"]).is_false()
		if p["takeaway"] or p["safety"]:
			assert_bool(p["success"]).is_false()
	for k in counts:
		assert_int(counts[k]).override_failure_message("no %s in 16 games" % k).is_greater(0)


func test_tries_snap_from_the_rules_run_or_pass_spot() -> void:
	var c := _config(3)
	var r := _run(c)
	var L := c.arena.field_length_yd
	var tries := r.plays.filter(func(p: Dictionary) -> bool: return p["is_try"])
	assert_int(tries.size()).is_greater(0)
	for p in tries:
		assert_str(p["try_kind"]).is_not_empty()
		var spot_yd := c.rules.pass_try_spot_yd if p["try_kind"] == "PASS" else c.rules.run_try_spot_yd
		assert_float(float(p["spot"])).is_equal_approx(L - spot_yd, 0.01)


func test_tries_score_by_kind_and_a_pass_try_needs_a_catch() -> void:
	var c := _config(6)
	var r := _run(c)
	var kinds := {"RUN": 0, "PASS": 0}
	for p in r.plays:
		if not p["is_try"]:
			assert_str(p["try_kind"]).is_empty()
			continue
		kinds[p["try_kind"]] += 1
		var pts := int(p["points"])
		if p["try_kind"] == "RUN":
			assert_bool(pts == 0 or pts == c.rules.run_try_points).is_true()
		else:
			assert_bool(pts == 0 or pts == c.rules.pass_try_points).is_true()
			if pts > 0:
				assert_bool(p["complete"]).override_failure_message(
					"pass try scored without a completed pass (seed %d)" % p["seed"]).is_true()
	assert_int(kinds["RUN"] + kinds["PASS"]).is_greater(0)
	var s := r.summary()
	assert_int(s["run_tries"]).is_equal(kinds["RUN"])
	assert_int(s["pass_tries"]).is_equal(kinds["PASS"])


func test_a_tied_game_goes_to_overtime_and_ends() -> void:
	# One-second quarters: a play or two each, so most games end regulation 0-0.
	var c := _config(12, 1, 1.0)
	var r := _run(c)
	assert_array(r.issues).is_empty()
	var s := r.summary()
	assert_int(s["overtime_games"]).is_greater(0)
	for g in r.games:
		assert_bool(g["stuck"]).is_false()
		if g["overtime"]:
			assert_int(int(g["score_0"])).is_not_equal(int(g["score_1"]))


func test_timeouts_are_reported_and_the_command_exits_1() -> void:
	var c := _config(1)
	c.max_play_s = 0.2
	var path := OS.get_user_data_dir().path_join("sim_timeout_test.tres")
	assert_int(ResourceSaver.save(c, path)).is_equal(OK)
	var out := OS.get_user_data_dir().path_join("sim_timeout_out")
	var main: Node = auto_free(MainScript.new())
	add_child(main)
	var code: int = main.run_from_args(PackedStringArray(["--config", path, "--out", out]))
	assert_int(code).is_equal(1)
	var md := FileAccess.get_file_as_string(out.path_join("sim_timeout_test_seed1_n1.md"))
	assert_str(md).contains("TIMEOUT")
	assert_str(md).contains("seed")
	for f in DirAccess.get_files_at(out):
		DirAccess.remove_absolute(out.path_join(f))
	DirAccess.remove_absolute(out)
	DirAccess.remove_absolute(path)


func test_an_unwritable_report_folder_exits_1() -> void:
	var main: Node = auto_free(MainScript.new())
	add_child(main)
	var code: int = main.run_from_args(PackedStringArray(["--games", "1", "--out", "/proc/no_such_dir"]))
	assert_int(code).is_equal(1)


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


func _eleven_man_pass() -> Play:
	var play := Play.new()
	play.display_name = "Test 11v11 Pass"
	play.category = Play.Category.SHORT
	play.formation = FormationFixtures.pro_set_11()
	var list: Array[PlayAssignment] = []
	for role in [&"C", &"LG", &"RG", &"LT", &"RT", &"FB"]:
		list.append(FormationFixtures.assignment(role, PlayAssignment.Kind.BLOCK))
	list.append(FormationFixtures.assignment(&"QB", PlayAssignment.Kind.QB_DROP, PackedVector2Array([Vector2(0, -4)])))
	list.append(FormationFixtures.assignment(&"TE", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(2, 6)])))
	list.append(FormationFixtures.assignment(&"HB", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(5, 3)])))
	list.append(FormationFixtures.assignment(&"WR1", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(0, 5), Vector2(4, 10)])))
	list.append(FormationFixtures.assignment(&"WR2", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(0, 5), Vector2(4, 10)])))
	play.assignments = list
	var reads: Array[StringName] = [&"WR1", &"WR2", &"TE", &"HB"]
	play.read_order = reads
	return play


func test_the_sim_runs_the_yeet_meter_and_reports_it() -> void:
	var c := _config(6, 3, 120.0)
	assert_object(c.yeet_tuning).is_not_null()
	var result := _run(c)
	var s := result.summary()
	assert_bool(s["yeet"]).is_true()
	assert_float(s["yeet_cash_ins_per_game"]).is_greater(0.0)
	assert_str(result.to_markdown()).contains("## Yeet mode")
	# A play never has both teams in Yeet mode: a second cash-in cancels both.
	for p: Dictionary in result.plays:
		assert_bool(p["yeet_offense"] and p["yeet_defense"]).is_false()


func test_without_yeet_tuning_the_sim_has_no_meter() -> void:
	var c := _config(1, 3)
	c.yeet_tuning = null
	var s := _run(c).summary()
	assert_bool(s["yeet"]).is_false()
