# Tests for CoachMemory and adaptive CoachAI play-calling (issue #341).
extends GdUnitTestSuite

var _tuning: CoachAITuning
var _coach: CoachAI


func before_test() -> void:
	_tuning = (load("res://data/difficulty/coach_ai_default.tres") as CoachAITuning).duplicate()
	_coach = CoachAI.new(_tuning)


func _play(name_str: String, cat: Play.Category, side: Formation.Side) -> Play:
	var p := Play.new()
	p.display_name = name_str
	p.category = cat
	var f := Formation.new()
	f.side = side
	p.formation = f
	return p


func _neutral_sit() -> CoachSituation:
	var s := CoachSituation.new()
	s.down = 1
	s.yards_to_go = 15.0
	s.yards_to_goal = 40.0
	s.yards_from_own_goal = 20.0
	s.quarter = 2
	s.time_remaining_s = 120.0
	return s


func test_default_tuning_with_memory_weights_is_valid() -> void:
	assert_array(Array(_tuning.validate())).is_empty()
	var bad := _tuning.duplicate() as CoachAITuning
	bad.memory_weight = -0.1
	assert_array(Array(bad.validate())).is_not_empty()


func test_spamming_same_opponent_play_boosts_counter_beyond_varied_calls() -> void:
	var sweep := _play("Power Sweep", Play.Category.RUN, Formation.Side.OFFENSE)
	var dive := _play("HB Dive", Play.Category.RUN, Formation.Side.OFFENSE)
	var blitz := _play("Edge Blitz", Play.Category.BLITZ, Formation.Side.DEFENSE)
	var sit := _neutral_sit()

	# Varied runs (no single play repeated).
	var varied := CoachAI.new(_tuning)
	varied.record_opponent_call(sweep)
	varied.record_opponent_call(dive)
	var varied_score := varied.score_play(blitz, sit)

	# Spamming the exact same run twice.
	_coach.record_opponent_call(sweep)
	_coach.record_opponent_call(sweep)
	var spam_score := _coach.score_play(blitz, sit)

	assert_float(_coach.memory.opponent_spam_score(Play.Category.RUN)).is_greater(0.0)
	assert_float(spam_score).is_greater(varied_score)


func test_stuffed_own_plays_drop_and_working_plays_rise() -> void:
	var good_play := _play("Slant Flat", Play.Category.SHORT, Formation.Side.OFFENSE)
	var bad_play := _play("Screen Left", Play.Category.SHORT, Formation.Side.OFFENSE)
	var sit := _neutral_sit()

	_coach.record_own_result(good_play, 12.0, false)
	_coach.record_own_result(bad_play, -4.0, true)

	assert_float(_coach.memory.own_efficiency(good_play)).is_greater(0.0)
	assert_float(_coach.memory.own_efficiency(bad_play)).is_less(0.0)
	assert_float(_coach.score_play(good_play, sit)).is_greater(_coach.score_play(bad_play, sit))


func test_repetition_fatigue_discourages_calling_same_play_back_to_back() -> void:
	var play_a := _play("Curl Flat", Play.Category.SHORT, Formation.Side.OFFENSE)
	var play_b := _play("Quick Slants", Play.Category.SHORT, Formation.Side.OFFENSE)
	var sit := _neutral_sit()
	_coach.record_own_result(play_a, 0.0, false)
	_coach.record_own_result(play_a, 0.0, false)
	assert_float(_coach.memory.own_repetition_share(play_a)).is_equal_approx(1.0, 0.001)
	assert_float(_coach.score_play(play_a, sit)).is_less(_coach.score_play(play_b, sit))


func test_reset_history_clears_adaptive_memory() -> void:
	var sweep := _play("Power Sweep", Play.Category.RUN, Formation.Side.OFFENSE)
	_coach.record_opponent_call(sweep)
	_coach.record_opponent_call(sweep)
	_coach.record_own_result(sweep, 10.0, false)
	_coach.reset_history()
	assert_float(_coach.memory.opponent_spam_score(Play.Category.RUN)).is_equal(0.0)
	assert_float(_coach.memory.own_efficiency(sweep)).is_equal(0.0)
	assert_float(_coach.memory.own_repetition_share(sweep)).is_equal(0.0)
