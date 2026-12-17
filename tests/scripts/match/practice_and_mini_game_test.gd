# gdUnit4 tests for MatchMode, MiniGameRule, MiniGameSession, Practice mode,
# and Street Mini-Games in Match (issue #482).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const PRACTICE_MODE := preload("res://data/rules/mode_practice.tres")
const JUMP_BALL_MODE := preload("res://data/rules/mode_jump_ball.tres")
const CRUSH_MODE := preload("res://data/rules/mode_crush_carrier.tres")
const JUMP_BALL_RULE := preload("res://data/rules/mini_game_jump_ball.tres")
const Phase := MatchStateMachine.Phase


func _spawn_match(mode: MatchMode, with_hud := false) -> Match:
	var m := MATCH_SCENE.instantiate() as Match
	m.events = auto_free(EventsScript.new())
	m.auto_start = false
	m.auto_run = false
	m.with_hud = with_hud
	m.human_team = 0
	m.seed_value = 7
	m.match_mode = mode
	add_child(m)
	auto_free(m)
	return m


func test_rule_and_mode_resources_validate() -> void:
	for res in [PRACTICE_MODE, JUMP_BALL_MODE, CRUSH_MODE, JUMP_BALL_RULE]:
		assert_that(res.validate()).is_empty()


func test_mini_game_rule_rejects_invalid_values() -> void:
	var r := MiniGameRule.new()
	r.id = &""
	r.title_key = &""
	r.end_condition = MiniGameRule.EndCondition.TIMED
	r.duration_sec = 0.0
	r.start_spot_yd = -1.0
	r.points_per_completion = -5
	r.silver_score = 10
	r.bronze_score = 20
	var errs := r.validate()
	assert_int(errs.size()).is_greater_equal(5)

	var m := MatchMode.new()
	m.id = &"bad"
	m.kind = MatchMode.Kind.MINI_GAME
	m.mini_game = null
	assert_bool(m.validate().size() > 0).is_true()
	# A mini-game with its own scene needs no in-match rule.
	m.scene_path = "res://scenes/mini_games/crush_carrier.tscn"
	assert_that(m.validate()).is_empty()


func test_mini_game_session_timed_jump_ball_scoring_and_summary() -> void:
	var rule := JUMP_BALL_RULE.duplicate() as MiniGameRule
	rule.duration_sec = 10.0
	var session := MiniGameSession.new(rule)
	var summaries: Array[Dictionary] = []
	session.round_finished.connect(func(s: Dictionary) -> void: summaries.append(s))

	# 10 (catch) + (10 + 25) (wall catch) + 15 (TD) = 60 -> silver medal
	session.record_completion(false)
	session.record_completion(true)
	session.record_touchdown()
	assert_int(session.score).is_equal(60)
	assert_int(session.completions).is_equal(2)
	assert_int(session.wall_catches).is_equal(1)
	assert_int(session.touchdowns).is_equal(1)

	assert_bool(session.advance(5.0, false)).is_false()
	assert_float(session.time_remaining_sec).is_equal(10.0)
	assert_bool(session.advance(6.0, true)).is_false()
	assert_bool(session.advance(4.0, true)).is_true()
	assert_bool(session.is_finished).is_true()
	assert_int(summaries.size()).is_equal(1)
	assert_that(summaries[0]["tier_key"]).is_equal(&"HUD_MINIGAME_TIER_SILVER")


func test_mini_game_session_reps_defense_scoring() -> void:
	var rule := JUMP_BALL_RULE.duplicate() as MiniGameRule
	rule.end_condition = MiniGameRule.EndCondition.REPS
	rule.human_on_offense = false
	rule.points_per_tackle = 10
	rule.points_per_big_hit = 25
	rule.points_per_fumble = 20
	rule.points_per_sack = 15
	rule.target_reps = 3
	var session := MiniGameSession.new(rule)

	# 10 (tackle) + (10 + 25) (big hit) + 20 (fumble) + 15 (sack) = 80
	session.record_tackle(false)
	assert_bool(session.complete_rep()).is_false()
	session.record_tackle(true)
	session.record_fumble()
	assert_bool(session.complete_rep()).is_false()
	session.record_sack()
	assert_bool(session.complete_rep()).is_true()
	assert_bool(session.is_finished).is_true()
	assert_int(session.score).is_equal(80)
	assert_int(session.reps_completed).is_equal(3)


func test_practice_mode_has_no_clock_or_game_end_and_supports_reset_spot_swap() -> void:
	var m := _spawn_match(PRACTICE_MODE, true)
	await get_tree().process_frame
	assert_bool(m.is_practice_mode()).is_true()
	assert_bool(m.clock.untimed).is_true()
	assert_bool(m.clock.play_clock_enabled).is_false()
	assert_bool(m.state_machine.never_end_game).is_true()
	assert_object(m.practice_hud).is_not_null()

	m.start()
	m.step(0.016)
	# Pick plays to enter PRE_SNAP.
	m.picker.play_selected.emit(m.setup.offense_playbook[0], false, -1)
	assert_int(m.get_phase()).is_equal(Phase.PRE_SNAP)

	# Snap and advance clock: game clock remains 0 and never ends the game.
	m.state_machine.snap_ball()
	assert_int(m.get_phase()).is_equal(Phase.LIVE)
	m.step(0.5)
	assert_float(m.clock.get_game_clock_sec()).is_equal(0.0)

	# Instant reset with keep_plays=true returns straight to PRE_SNAP.
	m.practice_reset_play(true)
	assert_int(m.get_phase()).is_equal(Phase.PRE_SNAP)

	# Spot ball updates rules spot and field LOS.
	m.practice_spot_ball(40.0)
	assert_float(m.rules.get_spot_yd()).is_equal(40.0)
	m.practice_nudge_spot(5.0)
	assert_float(m.rules.get_spot_yd()).is_equal(45.0)

	# Swap offense/defense flips offense_team and enters PLAY_CALL.
	var prev_offense := m.offense_team
	m.practice_swap_sides()
	assert_int(m.offense_team).is_equal(1 - prev_offense)
	assert_int(m.get_phase()).is_equal(Phase.PLAY_CALL)


func test_mini_game_timed_round_ends_and_shows_summary() -> void:
	var short_rule := JUMP_BALL_RULE.duplicate() as MiniGameRule
	short_rule.duration_sec = 0.5
	var short_mode := JUMP_BALL_MODE.duplicate() as MatchMode
	short_mode.mini_game = short_rule

	var m := _spawn_match(short_mode, true)
	await get_tree().process_frame
	assert_bool(m.is_mini_game_mode()).is_true()
	assert_object(m.mini_game_hud).is_not_null()

	var finished_calls := [0]
	m.finished.connect(func(_s0: int, _s1: int) -> void: finished_calls[0] += 1)

	m.start()
	m.step(0.016)
	m.picker.play_selected.emit(m.setup.offense_playbook[0], false, -1)
	m.state_machine.snap_ball()
	assert_int(m.get_phase()).is_equal(Phase.LIVE)

	# Advance past 0.5s live timer to finish the mini-game round.
	m.step(0.6)
	assert_int(m.get_phase()).is_equal(Phase.GAME_END)
	assert_int(finished_calls[0]).is_equal(1)
	assert_bool(m.mini_game_hud.is_summary_visible()).is_true()


func test_practice_hud_buttons_never_take_focus_and_use_input_actions() -> void:
	var mode := PRACTICE_MODE.duplicate() as MatchMode
	mode.practice_spot_step_yd = 10.0
	var m := _spawn_match(mode, true)
	await get_tree().process_frame
	for btn: Button in [
		m.practice_hud.get_reset_button(),
		m.practice_hud.get_new_play_button(),
		m.practice_hud.get_spot_back_button(),
		m.practice_hud.get_spot_fwd_button(),
		m.practice_hud.get_swap_button(),
	]:
		assert_int(btn.focus_mode).is_equal(Control.FOCUS_NONE)
		assert_bool(btn.text.contains("{button}")).is_false()
		assert_bool(btn.text.contains("{step}")).is_false()
	assert_str(m.practice_hud.get_spot_fwd_button().text).contains("+10 YD")

	m.start()
	m.step(0.016)
	m.picker.play_selected.emit(m.setup.offense_playbook[0], false, -1)
	var before_spot := m.rules.get_spot_yd()
	var fwd := InputEventAction.new()
	fwd.action = &"practice_spot_forward"
	fwd.pressed = true
	m._unhandled_input(fwd)
	assert_float(m.rules.get_spot_yd()).is_equal_approx(before_spot + 10.0, 0.001)
	var swap := InputEventAction.new()
	swap.action = &"practice_swap_sides"
	swap.pressed = true
	var prev_off := m.offense_team
	m._unhandled_input(swap)
	assert_int(m.offense_team).is_equal(1 - prev_off)


## The practice controls must not share a default key or button with any other
## action, or a juke (R / Q) would also reset the play or swap sides (#489 review).
func test_practice_bindings_share_no_key_or_button_with_other_actions() -> void:
	var defaults := load("res://data/input/default_bindings.tres") as InputDefaults
	var owner := {}
	for action: StringName in defaults.actions:
		if String(action).begins_with("practice_"):
			continue
		var entry: Dictionary = defaults.actions[action]
		for device: String in ["keyboard", "controller"]:
			for binding: String in entry.get(device, PackedStringArray()):
				owner[binding] = action
	for action: StringName in defaults.actions:
		if not String(action).begins_with("practice_"):
			continue
		var entry: Dictionary = defaults.actions[action]
		for device: String in ["keyboard", "controller"]:
			for binding: String in entry.get(device, PackedStringArray()):
				assert_bool(owner.has(binding)).override_failure_message(
						"%s shares %s with %s" % [action, binding, owner.get(binding)]).is_false()


func test_practice_reset_and_spot_move_update_los_and_close_audibles() -> void:
	var m := _spawn_match(PRACTICE_MODE, true)
	await get_tree().process_frame
	m.start()
	m.step(0.016)
	m.picker.play_selected.emit(m.setup.offense_playbook[0], false, -1)
	assert_int(m.get_phase()).is_equal(Phase.PRE_SNAP)

	# Spot and nudge update the rendered blue LOS marker immediately.
	m.practice_spot_ball(40.0)
	assert_bool(m.field.scrimmage_marker.visible).is_true()
	assert_float(float(m.field.scrimmage_marker.get_meta(&"yards_from_home_goal"))) \
			.is_equal_approx(m.los_field_yd, 0.001)
	m.practice_nudge_spot(5.0)
	assert_float(float(m.field.scrimmage_marker.get_meta(&"yards_from_home_goal"))) \
			.is_equal_approx(m.los_field_yd, 0.001)

	# Reset after opening the audible strip closes it instead of leaving it stuck open.
	assert_bool(m.open_audibles()).is_true()
	assert_bool(m.is_audible_open()).is_true()
	m.practice_reset_play(true)
	assert_bool(m.is_audible_open()).is_false()
	assert_float(float(m.field.scrimmage_marker.get_meta(&"yards_from_home_goal"))) \
			.is_equal_approx(m.los_field_yd, 0.001)

	# Same when resetting back to PLAY_CALL (keep_plays=false).
	m.picker.play_selected.emit(m.setup.offense_playbook[0], false, -1)
	assert_bool(m.open_audibles()).is_true()
	m.practice_reset_play(false)
	assert_bool(m.is_audible_open()).is_false()
