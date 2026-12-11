# Tests for CoachAI v0: tuning validation, offense/defense situation fit,
# tendency tracking, try selection, audibles, Coach Pick, and 7v7 + 11v11
# playbooks (issue #78, docs/gdd/07).
extends GdUnitTestSuite

const TUNING_PATH := "res://data/difficulty/coach_ai_default.tres"
const OFFENSE_DIR := "res://data/plays/offense"
const DEFENSE_DIR := "res://data/plays/defense"


func _tuning() -> CoachAITuning:
	return (load(TUNING_PATH) as CoachAITuning).duplicate() as CoachAITuning


func _load_plays(dir_path: String) -> Array[Play]:
	var plays: Array[Play] = []
	var files: Array[String] = []
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".tres"):
			files.append(f)
	files.sort()
	for f: String in files:
		var p := load(dir_path.path_join(f)) as Play
		if p != null:
			plays.append(p)
	return plays


func _play_of_category(plays: Array[Play], cat: Play.Category) -> Play:
	for p: Play in plays:
		if p.category == cat:
			return p
	return null


func _play_named(plays: Array[Play], name_str: String) -> Play:
	for p: Play in plays:
		if p.display_name == name_str:
			return p
	return null


func _sit(down: int = 1, to_go: float = 10.0, to_goal: float = 50.0,
		from_own: float = 30.0, score_diff: int = 0, clock_s: float = 180.0,
		quarter: int = 1) -> CoachSituation:
	var s := CoachSituation.new()
	s.down = down
	s.yards_to_go = to_go
	s.yards_to_goal = to_goal
	s.yards_from_own_goal = from_own
	s.score_diff = score_diff
	s.time_remaining_s = clock_s
	s.quarter = quarter
	return s


func test_default_tuning_loads_valid_pro_profile() -> void:
	var t := load(TUNING_PATH) as CoachAITuning
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()
	assert_int(t.tendency_window).is_equal(5)
	assert_bool(t.audible_enabled).is_false()


func test_validate_catches_invalid_values() -> void:
	var empty := CoachAITuning.new()
	assert_bool(empty.validate().is_empty()).is_false()

	var bad := _tuning()
	bad.tendency_window = -1
	bad.long_yardage_yd = bad.short_yardage_yd
	bad.try_pass_base_chance = 1.5
	bad.secondary_counter_scale = -0.2
	var errs := bad.validate()
	assert_int(errs.size()).is_greater_equal(4)


func test_offense_situation_fit_short_vs_long_yardage() -> void:
	var plays := _load_plays(OFFENSE_DIR)
	var run_play := _play_of_category(plays, Play.Category.RUN)
	var deep_play := _play_of_category(plays, Play.Category.DEEP)
	var coach := CoachAI.new(_tuning())

	var short_sit := _sit(3, 2.0, 45.0, 35.0)
	assert_float(coach.score_play(run_play, short_sit)).is_greater(coach.score_play(deep_play, short_sit))

	var long_sit := _sit(3, 14.0, 50.0, 30.0)
	assert_float(coach.score_play(deep_play, long_sit)).is_greater(coach.score_play(run_play, long_sit))

	# 7v7 fixed-line 1st & 20 is an early down, not a desperation passing down.
	var first_and_twenty := _sit(1, 20.0, 60.0, 20.0)
	assert_float(coach.score_play(run_play, first_and_twenty)).is_greater_equal(coach.score_play(deep_play, first_and_twenty))


func test_offense_situation_fit_red_zone_and_late_clock_score() -> void:
	var plays := _load_plays(OFFENSE_DIR)
	var run_play := _play_of_category(plays, Play.Category.RUN)
	var short_play := _play_of_category(plays, Play.Category.SHORT)
	var deep_play := _play_of_category(plays, Play.Category.DEEP)
	var trick_play := _play_of_category(plays, Play.Category.TRICK)
	var coach := CoachAI.new(_tuning())

	# Red zone favors short pass/run over deep bombs.
	var rz := _sit(2, 6.0, 10.0, 70.0)
	assert_float(coach.score_play(short_play, rz)).is_greater(coach.score_play(deep_play, rz))

	# Protecting a late Q4 lead favors running out the clock over deep/trick.
	var protect := _sit(1, 10.0, 45.0, 35.0, 10, 35.0, 4)
	assert_float(coach.score_play(run_play, protect)).is_greater(coach.score_play(deep_play, protect))
	assert_float(coach.score_play(run_play, protect)).is_greater(coach.score_play(trick_play, protect))

	# Trailing late in Q4 favors deep passing over runs.
	var chase := _sit(2, 10.0, 55.0, 25.0, -10, 35.0, 4)
	assert_float(coach.score_play(deep_play, chase)).is_greater(coach.score_play(run_play, chase))


func test_defense_situation_fit_short_long_protect_and_backed_up() -> void:
	var plays := _load_plays(DEFENSE_DIR)
	var man_play := _play_of_category(plays, Play.Category.MAN)
	var zone_play := _play_of_category(plays, Play.Category.ZONE)
	var blitz_play := _play_of_category(plays, Play.Category.BLITZ)
	var special_play := _play_of_category(plays, Play.Category.SPECIAL)
	var coach := CoachAI.new(_tuning())

	var short_sit := _sit(3, 2.0, 40.0, 40.0)
	assert_float(coach.score_play(man_play, short_sit)).is_greater(coach.score_play(special_play, short_sit))

	var long_sit := _sit(3, 15.0, 55.0, 25.0)
	assert_float(coach.score_play(zone_play, long_sit)).is_greater(coach.score_play(blitz_play, long_sit))

	# Protecting a big Q4 lead favors prevent (SPECIAL) over blitzing.
	var protect := _sit(1, 10.0, 60.0, 20.0, 12, 30.0, 4)
	assert_float(coach.score_play(special_play, protect)).is_greater(coach.score_play(blitz_play, protect))

	# Opponent backed up on their own 5 boosts blitzing for safety pressure.
	var backed_up := _sit(1, 10.0, 75.0, 5.0)
	var midfield := _sit(1, 10.0, 40.0, 40.0)
	assert_float(coach.score_play(blitz_play, backed_up)).is_greater(coach.score_play(blitz_play, midfield))


func test_tendency_window_tracks_pro_ignores_rookie_and_counters_spam() -> void:
	# Rookie (tendency_window = 0) does not track calls.
	var rookie_t := _tuning()
	rookie_t.tendency_window = 0
	var rookie := CoachAI.new(rookie_t)
	for i in 6:
		rookie.record_opponent_category(Play.Category.DEEP)
	assert_array(rookie.get_opponent_history()).is_empty()
	assert_float(rookie.tendency_share(Play.Category.DEEP)).is_equal(0.0)

	# Pro (tendency_window = 5) keeps only the last 5 calls.
	var pro := CoachAI.new(_tuning())
	for i in 3:
		pro.record_opponent_category(Play.Category.RUN)
	for i in 5:
		pro.record_opponent_category(Play.Category.DEEP)
	assert_int(pro.get_opponent_history().size()).is_equal(5)
	assert_float(pro.tendency_share(Play.Category.DEEP)).is_equal_approx(1.0, 0.001)
	assert_float(pro.tendency_share(Play.Category.RUN)).is_equal(0.0)

	# Defense counters deep-pass spam by boosting ZONE over MAN.
	var def_plays := _load_plays(DEFENSE_DIR)
	var zone_play := _play_of_category(def_plays, Play.Category.ZONE)
	var man_play := _play_of_category(def_plays, Play.Category.MAN)
	var neutral := _sit(1, 5.0, 45.0, 35.0)
	assert_float(pro.score_play(zone_play, neutral)).is_greater(pro.score_play(man_play, neutral))

	# Offense counters blitz spam by boosting SHORT (screens/slants) over RUN.
	var off_coach := CoachAI.new(_tuning())
	for i in 5:
		off_coach.record_opponent_category(Play.Category.BLITZ)
	var off_plays := _load_plays(OFFENSE_DIR)
	var short_play := _play_of_category(off_plays, Play.Category.SHORT)
	var run_play := _play_of_category(off_plays, Play.Category.RUN)
	assert_float(off_coach.score_play(short_play, neutral)).is_greater(off_coach.score_play(run_play, neutral))


func test_pick_play_is_deterministic_with_seed_and_handles_empty() -> void:
	var plays := _load_plays(OFFENSE_DIR)
	var sit := _sit(2, 6.0, 45.0, 35.0)
	var coach := CoachAI.new(_tuning())

	var empty: Array[Play] = []
	assert_object(coach.pick_play(empty, sit)).is_null()

	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 42
	rng_b.seed = 42
	for i in 20:
		assert_object(coach.pick_play(plays, sit, rng_a)).is_equal(coach.pick_play(plays, sit, rng_b))


func test_coach_pick_recommends_valid_play_for_both_sides() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var def_plays := _load_plays(DEFENSE_DIR)
	var sit := _sit(3, 2.0, 30.0, 50.0)

	var off_pick := CoachAI.coach_pick(off_plays, sit)
	var def_pick := CoachAI.coach_pick(def_plays, sit)
	assert_object(off_pick).is_not_null()
	assert_object(def_pick).is_not_null()
	assert_int(off_pick.category).is_equal(Play.Category.RUN)
	assert_int(def_pick.category).is_equal(Play.Category.MAN)


func test_try_selection_favors_pass_when_trailing_and_run_when_leading() -> void:
	var coach := CoachAI.new(_tuning())
	var trailing := _sit(1, 10.0, 10.0, 70.0, -2, 45.0, 4)
	trailing.is_try = true
	var leading := _sit(1, 5.0, 5.0, 75.0, 6, 45.0, 4)
	leading.is_try = true

	assert_int(coach.pick_try_type(trailing)).is_equal(CoachAI.TryChoice.PASS)
	assert_int(coach.pick_try_type(leading)).is_equal(CoachAI.TryChoice.RUN)

	# Seeded trial distribution matches tuning rates.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var pass_when_trailing := 0
	var pass_when_leading := 0
	for i in 200:
		if coach.pick_try_type(trailing, rng) == CoachAI.TryChoice.PASS:
			pass_when_trailing += 1
		if coach.pick_try_type(leading, rng) == CoachAI.TryChoice.PASS:
			pass_when_leading += 1
	assert_int(pass_when_trailing).is_greater(140)
	assert_int(pass_when_leading).is_less(60)


func test_late_game_try_reads_the_clock() -> void:
	var coach := CoachAI.new(_tuning())
	var tuning := coach.tuning
	# Late (4th quarter, inside late_clock_s), tied after the TD: go for 2.
	var late_tied := _sit(1, 5.0, 5.0, 75.0, 0, tuning.late_clock_s - 1.0, tuning.late_quarter)
	late_tied.is_try = true
	assert_int(coach.pick_try_type(late_tied)).is_equal(CoachAI.TryChoice.PASS)
	# Late with a big lead: run, even though the early-game lead chance is above zero.
	var late_lead := _sit(1, 5.0, 5.0, 75.0, tuning.protect_lead_margin, tuning.late_clock_s - 1.0, tuning.late_quarter)
	late_lead.is_try = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 100:
		assert_int(coach.pick_try_type(late_lead, rng)).is_equal(CoachAI.TryChoice.RUN)
	# Same lead early: the ordinary leading chance applies, so passes can happen.
	var early_lead := _sit(1, 5.0, 5.0, 75.0, tuning.protect_lead_margin, 600.0, 1)
	early_lead.is_try = true
	var passes := 0
	for i in 400:
		if coach.pick_try_type(early_lead, rng) == CoachAI.TryChoice.PASS:
			passes += 1
	assert_int(passes).is_greater(0)
	# A small lead late is not "big": the score-gap rule decides.
	var late_small := _sit(1, 5.0, 5.0, 75.0, 1, tuning.late_clock_s - 1.0, tuning.late_quarter)
	late_small.is_try = true
	assert_int(coach.pick_try_type(late_small)).is_equal(CoachAI.TryChoice.RUN)


func test_run_try_only_calls_run_plays() -> void:
	var plays := _load_plays(OFFENSE_DIR)
	var coach := CoachAI.new(_tuning())
	var sit := _sit(1, 5.0, 5.0, 75.0, 0, 600.0, 1)
	sit.is_try = true
	sit.run_try = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 100:
		assert_int(coach.pick_play(plays, sit, rng).category).is_equal(Play.Category.RUN)
	# A pass try calls only pass plays: a run can never score 2 without a forward pass.
	sit.run_try = false
	for i in 100:
		assert_bool(coach.pick_play(plays, sit, rng).category in Play.PASS_CATEGORIES).is_true()
	# Outside a try the whole playbook is open.
	var open_sit := _sit(1, 10.0, 50.0, 50.0, 0, 600.0, 1)
	var seen_run := false
	for i in 300:
		if coach.pick_play(plays, open_sit, rng).category == Play.Category.RUN:
			seen_run = true
	assert_bool(seen_run).is_true()


func test_audibles_only_fire_when_enabled_for_heavy_box_and_deep_shell() -> void:
	var plays := _load_plays(OFFENSE_DIR)
	var run_play := _play_of_category(plays, Play.Category.RUN)
	var deep_play := _play_of_category(plays, Play.Category.DEEP)

	# Pro (audible_enabled = false) never audibles.
	var pro := CoachAI.new(_tuning())
	var heavy_box := _sit(1, 10.0, 50.0, 30.0)
	heavy_box.defenders_in_box = 5
	assert_object(pro.check_audible(run_play, plays, heavy_box)).is_equal(run_play)

	# Legend (audible_enabled = true) checks out of RUN vs heavy box -> SHORT.
	var legend_t := _tuning()
	legend_t.audible_enabled = true
	var legend := CoachAI.new(legend_t)
	var hot_vs_box := legend.check_audible(run_play, plays, heavy_box)
	assert_int(hot_vs_box.category).is_equal(Play.Category.SHORT)

	# Legend checks out of DEEP vs 2-high deep shell -> RUN.
	var deep_shell := _sit(1, 10.0, 50.0, 30.0)
	deep_shell.deep_safeties = 2
	var hot_vs_shell := legend.check_audible(deep_play, plays, deep_shell)
	assert_int(hot_vs_shell.category).is_equal(Play.Category.RUN)


func test_works_for_11v11_playbook_without_assuming_7v7() -> void:
	var form := FormationFixtures.pro_set_11()
	var p_run := Play.new()
	p_run.display_name = "11v11 Power"
	p_run.category = Play.Category.RUN
	p_run.formation = form
	var p_deep := Play.new()
	p_deep.display_name = "11v11 Post"
	p_deep.category = Play.Category.DEEP
	p_deep.formation = form
	var book: Array[Play] = [p_run, p_deep]

	var short_sit := _sit(3, 1.0, 80.0, 20.0)
	var long_sit := _sit(3, 15.0, 70.0, 30.0)
	assert_object(CoachAI.coach_pick(book, short_sit)).is_equal(p_run)
	assert_object(CoachAI.coach_pick(book, long_sit)).is_equal(p_deep)


func test_tendency_countering_deep_wall_run_and_scramble_spam() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var def_plays := _load_plays(DEFENSE_DIR)
	var neutral := _sit(1, 5.0, 45.0, 35.0)

	# Deep pass spam -> Cover 2 Sink / Prevent outscore Cover 3 and MAN.
	var deep_coach := CoachAI.new(_tuning())
	var four_verts := _play_named(off_plays, "Four Verts")
	for i in 5:
		deep_coach.record_opponent_call(four_verts)
	var cover_2_sink := _play_named(def_plays, "Cover 2 Sink")
	var prevent := _play_named(def_plays, "Prevent")
	var cover_3 := _play_named(def_plays, "Cover 3")
	var cover_1 := _play_named(def_plays, "Cover 1 Man")
	assert_float(deep_coach.score_play(cover_2_sink, neutral)).is_greater(deep_coach.score_play(cover_3, neutral))
	assert_float(deep_coach.score_play(prevent, neutral)).is_greater(deep_coach.score_play(cover_1, neutral))

	# Wall-play spam -> Wall Trap outscores Cover 3 and Cover 1 Man.
	var wall_coach := CoachAI.new(_tuning())
	var wall_fade := _play_named(off_plays, "Wall Fade")
	for i in 5:
		wall_coach.record_opponent_call(wall_fade)
	var wall_trap := _play_named(def_plays, "Wall Trap")
	assert_float(wall_coach.memory.wall_play_share()).is_equal_approx(1.0, 0.001)
	assert_float(wall_coach.score_play(wall_trap, neutral)).is_greater(wall_coach.score_play(cover_3, neutral))
	assert_float(wall_coach.score_play(wall_trap, neutral)).is_greater(wall_coach.score_play(cover_1, neutral))

	# Run spam -> BLITZ / Goal Line box look outscore ZONE and SPECIAL.
	var run_coach := CoachAI.new(_tuning())
	var inside_zone := _play_named(off_plays, "Inside Zone")
	for i in 5:
		run_coach.record_opponent_call(inside_zone)
	var blitz := _play_of_category(def_plays, Play.Category.BLITZ)
	var goal_line := _play_named(def_plays, "Goal Line")
	var qb_spy := _play_named(def_plays, "QB Spy")
	assert_float(run_coach.score_play(blitz, neutral)).is_greater(run_coach.score_play(cover_3, neutral))
	assert_float(run_coach.score_play(goal_line, neutral)).is_greater(run_coach.score_play(qb_spy, neutral))

	# QB scramble / draw spam -> QB Spy is boosted above baseline.
	var spy_coach := CoachAI.new(_tuning())
	var base_spy := spy_coach.score_play(qb_spy, neutral)
	var qb_draw := _play_named(off_plays, "QB Draw")
	for i in 5:
		spy_coach.record_opponent_call(qb_draw)
	assert_float(spy_coach.memory.qb_run_share()).is_equal_approx(1.0, 0.001)
	assert_float(spy_coach.score_play(qb_spy, neutral)).is_greater(base_spy)


func test_tendency_counter_scales_from_rookie_to_pro_to_all_pro() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var def_plays := _load_plays(DEFENSE_DIR)
	var wall_fade := _play_named(off_plays, "Wall Fade")
	var wall_trap := _play_named(def_plays, "Wall Trap")
	var neutral := _sit(1, 5.0, 45.0, 35.0)

	var rookie_t := _tuning()
	rookie_t.tendency_window = 0
	var rookie := CoachAI.new(rookie_t)

	var pro_t := _tuning()
	pro_t.tendency_window = 5
	var pro := CoachAI.new(pro_t)

	var all_pro_t := _tuning()
	all_pro_t.tendency_window = 10
	var all_pro := CoachAI.new(all_pro_t)

	for coach: CoachAI in [rookie, pro, all_pro]:
		for i in 5:
			coach.record_opponent_call(wall_fade)

	assert_float(rookie.counter_score(wall_trap)).is_equal(0.0)
	assert_float(pro.tendency_window_scale()).is_equal_approx(1.0, 0.001)
	assert_float(all_pro.tendency_window_scale()).is_greater(pro.tendency_window_scale())
	assert_float(pro.counter_score(wall_trap)).is_greater(rookie.counter_score(wall_trap))
	assert_float(all_pro.counter_score(wall_trap)).is_greater(pro.counter_score(wall_trap))

	# tendency_scale_reference = 0 is valid and treats positive tendency_window as unscaled (1.0).
	var unscaled_t := _tuning()
	unscaled_t.tendency_scale_reference = 0
	assert_array(Array(unscaled_t.validate())).is_empty()
	var unscaled := CoachAI.new(unscaled_t)
	assert_float(unscaled.tendency_window_scale()).is_equal_approx(1.0, 0.001)


func test_trailing_desperation_boosts_trick_deep_wall_fourth_down_and_two_pt() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var coach := CoachAI.new(_tuning())
	var run_play := _play_of_category(off_plays, Play.Category.RUN)
	var deep_play := _play_named(off_plays, "Four Verts")
	var wall_fade := _play_named(off_plays, "Wall Fade")
	var trick_play := _play_of_category(off_plays, Play.Category.TRICK)

	var neutral := _sit(2, 6.0, 50.0, 30.0, 0, 180.0, 2)
	var late_trailing := _sit(4, 10.0, 55.0, 25.0, -7, 35.0, 4)

	assert_float(coach.score_play(trick_play, late_trailing)).is_greater(coach.score_play(trick_play, neutral))
	assert_float(coach.score_play(wall_fade, late_trailing)).is_greater(coach.score_play(deep_play, late_trailing))
	assert_float(coach.score_play(deep_play, late_trailing)).is_greater(coach.score_play(run_play, late_trailing))

	# Trailing big triggers aggressive 2-pt pass try even outside final minute.
	var big_deficit_try := _sit(1, 5.0, 5.0, 75.0, -coach.tuning.trail_aggressively_margin, 300.0, 3)
	big_deficit_try.is_try = true
	assert_int(coach.pick_try_type(big_deficit_try)).is_equal(CoachAI.TryChoice.PASS)

	# Yeet Mode active boosts trick/deep/wall and 2-pt pass try even when tied early.
	var yeet_sit := _sit(2, 6.0, 50.0, 30.0, 0, 180.0, 2)
	yeet_sit.yeet_mode_active = true
	assert_float(coach.score_play(trick_play, yeet_sit)).is_greater(coach.score_play(trick_play, neutral))
	assert_float(coach.score_play(wall_fade, yeet_sit)).is_greater(coach.score_play(wall_fade, neutral))
	var yeet_try := _sit(1, 5.0, 5.0, 75.0, 4, 180.0, 2)
	yeet_try.is_try = true
	yeet_try.yeet_mode_active = true
	assert_int(coach.pick_try_type(yeet_try)).is_equal(CoachAI.TryChoice.PASS)


func test_late_lead_clock_control_favors_run_and_safe_coverage() -> void:
	var off_plays := _load_plays(OFFENSE_DIR)
	var def_plays := _load_plays(DEFENSE_DIR)
	var coach := CoachAI.new(_tuning())

	var protect := _sit(1, 10.0, 45.0, 35.0, coach.tuning.protect_lead_margin, 30.0, 4)
	var run_play := _play_of_category(off_plays, Play.Category.RUN)
	var short_play := _play_of_category(off_plays, Play.Category.SHORT)
	var deep_play := _play_of_category(off_plays, Play.Category.DEEP)
	assert_float(coach.score_play(run_play, protect)).is_greater(coach.score_play(short_play, protect))
	assert_float(coach.score_play(run_play, protect)).is_greater(coach.score_play(deep_play, protect))

	var prevent := _play_named(def_plays, "Prevent")
	var cover_2_sink := _play_named(def_plays, "Cover 2 Sink")
	var wall_trap := _play_named(def_plays, "Wall Trap")
	var blitz := _play_of_category(def_plays, Play.Category.BLITZ)
	assert_float(coach.score_play(prevent, protect)).is_greater(coach.score_play(wall_trap, protect))
	assert_float(coach.score_play(cover_2_sink, protect)).is_greater(coach.score_play(blitz, protect))
