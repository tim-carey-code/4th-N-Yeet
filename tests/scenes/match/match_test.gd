# Tests for the match scene (issue #96): scenes/match/match.tscn wires the
# field, ball, state machine, clock, rules, tackles, AI drivers and Coach AI into
# a CPU-vs-CPU game. Stepped by hand (auto_run = false) on a test Events bus.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

class UnownedForwardPass extends Ball:
	func holding_team() -> int:
		return -1

var _bus: Node
var _match: Match
var _spots: Array = []
var _scores: Array = []
var _phases: Array = []
var _rejected: Array = []


func before_test() -> void:
	_spots.clear()
	_scores.clear()
	_phases.clear()
	_rejected.clear()
	_bus = EventsScript.new()
	_bus.match_ball_spotted.connect(func(s: float, d: bool) -> void: _spots.append([s, d]))
	_bus.match_scored.connect(func(t: int, k: int, p: int, a: int, b: int) -> void: _scores.append([t, k, p, a, b]))
	_bus.match_phase_changed.connect(func(p: int, _prev: int, t: bool) -> void: _phases.append([p, t]))
	_bus.match_transition_rejected.connect(func(r: StringName, p: int) -> void: _rejected.append([r, p]))


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make(quarter_s := 20.0, seed_value := 1, human_team := -1, with_hud := false,
		team_rosters: Array[TeamRoster] = [], team_config: TeamConfig = null) -> Match:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = with_hud
	_match.human_team = human_team
	_match.quarter_length_override_sec = quarter_s
	_match.seed_value = seed_value
	_match.team_rosters = team_rosters
	# These tests count on the next play call coming straight after a play; the
	# touchdown celebration (#394) and the post-play WHISTLE hold (#679) have
	# their own tests.
	_match.setup = _match.setup.duplicate() as MatchSetup
	_match.setup.touchdown_celebration_s = 0.0
	_match.setup.post_play_hold_s = 0.0
	if team_config != null:
		_match.setup.team_config = team_config
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


## Steps until until() is true or frames run out. Returns true if until() held.
func _run(frames: int, until: Callable) -> bool:
	for i in frames:
		if until.call():
			return true
		_match.step(STEP)
	return until.call()


func _phase_is(p: int) -> Callable:
	return func() -> bool: return _match.get_phase() == p


func test_setup_data_is_valid_and_builds_teams_from_it() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	assert_array(Array(setup.validate())).is_empty()
	await _make()
	assert_int(_match.rosters.size()).is_equal(2)
	for team in 2:
		assert_int((_match.rosters[team] as Array).size()).is_equal(setup.team_config.players_on_field)
		for body: PlayerController in _match.rosters[team]:
			assert_object(body.get_catcher()).is_not_null()
			assert_int(body.get_catcher().team).is_equal(team)
			assert_bool(body.human_controlled).is_false()


func test_bad_setup_is_reported() -> void:
	var setup := (load("res://data/match/capsule_match.tres") as MatchSetup).duplicate() as MatchSetup
	setup.max_play_s = 0.0
	setup.offense_playbook = [] as Array[Play]
	var errors := setup.validate()
	assert_bool(errors.size() >= 2).is_true()


func test_depth_chart_assigns_the_rostered_players_on_both_sides_of_the_ball() -> void:
	var roster := (load("res://data/teams/roster_wreckers.tres") as TeamRoster).duplicate() as TeamRoster
	await _make(20.0, 1, 0, false, [roster])
	var offense := _match.setup.offense_playbook[0]
	var defense := _match.setup.defense_playbook[0]
	var bench := offense.formation.slot_count()
	var qb := offense.formation.slots.find(offense.formation.slot_for(&"QB"))
	assert_bool(roster.swap_depth(offense.formation, qb, bench)).is_true()
	assert_bool(roster.swap_depth(defense.formation, 0, 1)).is_true()

	var attack := _match._line_up(0, offense, 1)
	var passer: PlayerController = attack[&"QB"]
	var promoted := roster.players[bench]
	assert_int(passer.jersey_number()).is_equal(promoted.jersey)
	assert_int(passer.player_data.throw_accuracy).is_equal(promoted.throw_accuracy)
	assert_int(passer.player_data.weight_lb).is_equal(promoted.weight_lb)
	assert_float(passer.tuning.top_speed_mps).is_equal_approx(
			passer.rating_mapping.movement_tuning_for(passer._base_tuning, promoted).top_speed_mps, 0.001)
	assert_vector(_match.stats_feed._slot_of(passer)).is_equal(Vector2i(0, bench))

	var defenders := _match._line_up(0, defense, -1)
	var defender: PlayerController = defenders[defense.formation.slots[0].role]
	assert_int(defender.jersey_number()).is_equal(roster.players[1].jersey)
	assert_int(defender.player_data.tackling).is_equal(roster.players[1].tackling)
	_match._apply_ratings(0, 2)
	assert_int(defender.jersey_number()).is_equal(roster.players[1].jersey)
	assert_int(defender.player_data.tackling).is_equal(mini(roster.players[1].tackling + 2, PlayerData.RATING_MAX))


func test_a_full_cpu_game_plays_to_game_end() -> void:
	await _make(20.0)
	var done := []
	_match.finished.connect(func(a: int, b: int) -> void: done.append([a, b]))
	assert_bool(_match.start()).is_true()
	assert_bool(_run(60 * 60 * 20, _phase_is(Phase.GAME_END))).is_true()
	assert_int(done.size()).is_equal(1)
	assert_int(done[0][0]).is_equal(_match.rules.get_score(0))
	assert_int(done[0][1]).is_equal(_match.rules.get_score(1))
	# Regulation can end tied: the rules send a tie to overtime as another
	# quarter (rules.gd), so the game may legally end past quarters_per_game.
	assert_int(_match.clock.get_quarter()).is_greater_equal(_match.setup.rules.quarters_per_game)
	# Every whistle was spotted exactly once, and the flow never stalled.
	var whistles := _phases.filter(func(p: Array) -> bool: return p[0] == Phase.WHISTLE).size()
	assert_int(_spots.size()).is_equal(whistles)
	assert_int(_match.plays_run).is_equal(whistles)
	assert_int(_match.plays_run).is_greater(8)
	# Both halves were played and the half break went on by itself.
	assert_bool(_phases.any(func(p: Array) -> bool: return p[0] == Phase.HALF_END)).is_true()
	print("Full CPU game: %d plays, score %d-%d, scores %s" % [_match.plays_run, done[0][0], done[0][1], str(_scores)])


## Plays whole games and checks every try: a run try never throws, tries start
## at the rules' spot, and the scoreboard equals the points announced.
func test_full_games_play_tries_by_the_rules() -> void:
	# Lambdas copy plain numbers, so the counts live in a dictionary.
	var n := {"tries": 0, "run": 0, "pass": 0, "points": 0, "scoring": 0}
	# Few tries convert (about 2% of run tries) and the coach picks a pass try by
	# chance, so seeded games run until every kind has been seen (at most seven).
	# Any play-AI change reshuffles the seeds' luck, so a fixed trio went flaky.
	for game_seed in [7, 9, 11, 13, 15, 17, 19]:
		if n.scoring > 0 and n.run > 0 and n.pass > 0:
			break
		await _make(60.0, game_seed)
		var throws := [0]
		_match.ball.thrown.connect(func(_r: BallCatcher, _lob: bool) -> void:
			if _match.rules.get_try_kind() == MatchRules.TryKind.RUN and _match.state_machine.is_try():
				throws[0] += 1)
		var seen_try_play := [false]
		_bus.match_phase_changed.connect(func(phase: int, _prev: int, is_try: bool) -> void:
			if phase == Phase.PRE_SNAP and is_try:
				seen_try_play[0] = true
				n.tries += 1
				if _match.rules.get_try_kind() == MatchRules.TryKind.RUN:
					assert_int(_match.offense_play.category).is_equal(Play.Category.RUN)
				var from_goal := _match.setup.arena.field_length_yd - _match.to_team_yd(_match.los_field_yd, _match.offense_team)
				if _match.rules.get_try_kind() == MatchRules.TryKind.RUN:
					n.run += 1
					assert_float(from_goal).is_equal_approx(_match.setup.rules.run_try_spot_yd, 0.001)
					assert_bool(_match.ball.forward_passes_disabled).is_true()
				else:
					n.pass += 1
					assert_float(from_goal).is_equal_approx(_match.setup.rules.pass_try_spot_yd, 0.001)
					assert_bool(_match.ball.forward_passes_disabled).is_false())
		_scores.clear()
		_match.start()
		# Exercise try scoring even when the CPU's drives produce no natural
		# conversion. The live match still spots the ball and awards the point.
		var exercise_conversion := [n.scoring == 0]
		var at_game_end := func() -> bool:
			if exercise_conversion[0] and _match.get_phase() == Phase.LIVE \
					and _match.state_machine.is_try() and _match.rules.get_try_kind() == MatchRules.TryKind.RUN \
					and _match.ball.state == Ball.State.HELD and _match.ball.holding_team() == _match.offense_team \
					and not _match.offense_drivers[_match.offense_team].handoff_pending():
				var arena := _match.setup.arena
				var goal_yd := _match.to_field_yd(arena.field_length_yd + 2.0, _match.offense_team)
				_match.ball.holder.global_position = LiveBallPort.yd_to_world(Vector2(0.0, goal_yd), arena)
				exercise_conversion[0] = false
			return _match.get_phase() == Phase.GAME_END
		assert_bool(_run(60 * 60 * 60, at_game_end)).is_true()
		assert_int(throws[0]).is_equal(0)
		var announced := [0, 0]
		for sc: Array in _scores:
			announced[sc[0]] += sc[2]
			if sc[1] >= MatchScore.Kind.TRY_RUN:
				n.points += sc[2]
				n.scoring += 1
		assert_int(_match.rules.get_score(0)).is_equal(announced[0])
		assert_int(_match.rules.get_score(1)).is_equal(announced[1])
		remove_child(_match)
		_match.free()
		_match = null
	assert_int(n.tries).is_greater(0)
	assert_int(n.scoring).is_greater(0)
	# The CPU coaches (#110) call both kinds of try across these games.
	assert_int(n.run).is_greater(0)
	assert_int(n.pass).is_greater(0)
	print("Tries over the games: %s" % str(n))


func test_first_play_lines_up_at_the_drive_start_and_snaps() -> void:
	await _make()
	_match.start()
	assert_bool(_run(5, _phase_is(Phase.PRE_SNAP))).is_true()
	var drive_start := _match.setup.rules.drive_start_yd
	assert_float(_match.to_team_yd(_match.los_field_yd, _match.offense_team)).is_equal_approx(drive_start, 0.001)
	assert_object(_match.offense_play).is_not_null()
	assert_object(_match.defense_play).is_not_null()
	# The offense driver gave the ball to its QB.
	assert_int(_match.ball.state).is_equal(Ball.State.HELD)
	assert_int(_match.ball.holding_team()).is_equal(_match.offense_team)
	assert_bool(_match.offense_drivers[_match.offense_team].active).is_true()
	assert_bool(_match.defense_drivers[1 - _match.offense_team].active).is_true()
	assert_bool(_match.offense_drivers[1 - _match.offense_team].active).is_false()
	assert_bool(_match.defense_drivers[_match.offense_team].active).is_false()
	assert_bool(_run(roundi(_match.setup.pre_snap_s / STEP) + 5, _phase_is(Phase.LIVE))).is_true()


func test_a_carrier_crossing_the_goal_line_scores_and_the_try_starts_at_the_gdd_spot() -> void:
	await _make(180.0)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	var scorer: PlayerController = _match.rosters[_match.offense_team][0]
	_match.ball.give_to(scorer)
	var goal_z := LiveBallPort.yd_to_world(Vector2(0, _match.to_field_yd(
			_match.setup.arena.field_length_yd + 1.0, _match.offense_team)), _match.setup.arena).z
	scorer.global_position = Vector3(0, 0, goal_z)
	_match.step(STEP)
	assert_int(_match.get_phase()).is_not_equal(Phase.LIVE)
	assert_bool(_run(5, _phase_is(Phase.PLAY_CALL))).is_true()
	assert_float(_spots[0][0]).is_greater_equal(_match.setup.arena.field_length_yd)
	assert_bool(_spots[0][1]).is_false()
	assert_int(_scores.size()).is_equal(1)
	# The try: the scoring team lines up at the run or pass try spot.
	assert_bool(_run(5, _phase_is(Phase.PRE_SNAP))).is_true()
	assert_bool(_phases.back()[1]).is_true()
	var from_goal := _match.setup.arena.field_length_yd - _match.to_team_yd(_match.los_field_yd, _match.offense_team)
	assert_bool(is_equal_approx(from_goal, _match.setup.rules.run_try_spot_yd)
			or is_equal_approx(from_goal, _match.setup.rules.pass_try_spot_yd)).is_true()
	# The coach saw 1st and goal from the try spot, not the touchdown's spot.
	var sit := _match.offense_situation
	assert_bool(sit.is_try).is_true()
	assert_int(sit.down).is_equal(1)
	assert_float(sit.yards_to_goal).is_equal_approx(from_goal, 0.001)
	assert_float(sit.yards_to_go).is_equal_approx(from_goal, 0.001)
	assert_float(sit.yards_from_own_goal).is_equal_approx(_match.setup.arena.field_length_yd - from_goal, 0.001)


func test_incomplete_pass_is_spotted_at_the_line() -> void:
	await _make(180.0)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	var los := _match.to_team_yd(_match.los_field_yd, _match.offense_team)
	# What Ball does on an incomplete pass: incomplete, then the whistle.
	_match.ball.state = Ball.State.DEAD
	_match.ball.holder = null
	_match.ball.global_position += Vector3(0, 0, 15)
	_match.ball.incomplete.emit()
	_bus.match_play_ended.emit()
	_match.step(STEP)
	assert_int(_spots.size()).is_equal(1)
	assert_float(_spots[0][0]).is_equal_approx(los, 0.001)
	assert_bool(_spots[0][1]).is_false()


func test_a_takeaway_is_spotted_for_the_defense() -> void:
	await _make(180.0)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	var defender: PlayerController = _match.rosters[1 - _match.offense_team][0]
	_match.ball.give_to(defender)
	_bus.match_play_ended.emit()
	_match.step(STEP)
	assert_int(_spots.size()).is_equal(1)
	assert_bool(_spots[0][1]).is_true()
	var expected := _match.to_team_yd(LiveBallPort.world_to_yd(defender.global_position, _match.setup.arena).y,
			_match.offense_team)
	assert_float(_spots[0][0]).is_equal_approx(expected, 0.01)


func test_a_big_hit_is_spotted_where_the_carrier_was_hit_not_where_he_landed() -> void:
	await _make(180.0)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	for d in _match.offense_drivers + _match.defense_drivers:
		d.active = false
	var carrier: PlayerController = _match.rosters[_match.offense_team][0]
	var tackler: PlayerController = _match.rosters[1 - _match.offense_team][0]
	_match.ball.give_to(carrier)
	var dir := Match.attack_dir_of(_match.offense_team)
	tackler.global_position = carrier.global_position - Vector3(0, 0, 1.0 * dir)
	# A copy: the default tuning is a shared resource every other suite loads.
	var t := _match.tackle.tuning.duplicate() as TackleTuning
	_match.tackle.tuning = t
	t.broken_tackle_base = 0.0
	t.stumble_base = 0.0
	t.wrap_base = 0.0
	t.big_hit_base = 1.0
	t.broken_tackle_shift = 0.0
	t.stumble_shift = 0.0
	t.wrap_shift = 0.0
	t.big_hit_shift = 0.0
	t.big_hit_fumble_chance = 0.0
	t.big_hit_attempt_fumble_bonus = 0.0
	t.low_turbo_fumble_bonus = 0.0
	var hit_at := carrier.global_position
	var part := TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 50.0, 50.0)
	assert_int(_match.tackle.attempt_tackle(carrier, part, tackler, part, Tackle.Attempt.BIG_HIT)) \
			.is_equal(Tackle.Outcome.BIG_HIT)
	# Let the body fly for a few frames before the whistle's spot is taken.
	for i in 4:
		carrier.physics_step(STEP)
	assert_float(absf(carrier.global_position.z - hit_at.z)).is_greater(0.05)
	_match.step(STEP)
	var expected := _match.to_team_yd(LiveBallPort.world_to_yd(hit_at, _match.setup.arena).y, _match.offense_team)
	assert_int(_spots.size()).is_equal(1)
	assert_float(_spots[0][0]).is_equal_approx(expected, 0.01)


func test_a_play_that_runs_too_long_is_whistled() -> void:
	await _make(180.0)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	# Freeze every AI so nothing ends the play.
	for d in _match.offense_drivers + _match.defense_drivers:
		d.active = false
	var frames := roundi(_match.setup.max_play_s / STEP) + 5
	assert_bool(_run(frames, func() -> bool: return _match.get_phase() != Phase.LIVE)).is_true()
	assert_float(_match._phase_time).is_less(STEP * 2)
	_match.step(STEP)
	assert_int(_spots.size()).is_equal(1)


func test_a_pass_in_the_air_when_the_play_runs_too_long_is_incomplete_at_the_line() -> void:
	await _make(180.0)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	for d in _match.offense_drivers + _match.defense_drivers:
		d.active = false
	var los := _match.to_team_yd(_match.los_field_yd, _match.offense_team)
	# A long pass still flying, 30 yards downfield, when max_play_s runs out.
	var b := _match.ball
	var dir := Match.attack_dir_of(_match.offense_team)
	var from := b.global_position + Vector3(0, 2, 0)
	b._start_flight(from, Vector3(0, 0, 0.5 * dir), 0.0, 1000.0)
	b.state = Ball.State.IN_FLIGHT
	b.holder = null
	b.global_position = from + Vector3(0, 0, 27.0 * dir)
	_match._phase_time = _match.setup.max_play_s
	_match.step(STEP)
	assert_int(_match.get_phase()).is_not_equal(Phase.LIVE)
	_match.step(STEP)
	assert_int(_spots.size()).is_equal(1)
	assert_float(_spots[0][0]).is_equal_approx(los, 0.001)
	assert_bool(_spots[0][1]).is_false()


func test_max_play_s_spots_ball_on_the_whistle_frame_not_after_next_tick_drift() -> void:
	await _make(180.0)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	for d in _match.offense_drivers + _match.defense_drivers:
		d.active = false
	var off := _match.offense_team
	var carrier: PlayerController = _match.rosters[off][0]
	var dir := Match.attack_dir_of(off)
	var whistle_pos := LiveBallPort.yd_to_world(Vector2(0.0, _match.to_field_yd(25.0, off)), _match.setup.arena)
	carrier.global_position = whistle_pos
	_match.ball.give_to(carrier)
	_match._phase_time = _match.setup.max_play_s - STEP * 0.5
	_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.WHISTLE)
	# Coasting after the whistle frame must not shift a max_play_s spot.
	carrier.global_position = whistle_pos + Vector3(0.0, 0.0, 12.0 * dir)
	assert_bool(_run(300, func() -> bool: return _spots.size() > 0)).is_true()
	assert_float(_spots[0][0]).is_equal_approx(25.0, 0.05)


func test_carrier_crossing_goal_line_and_tackled_same_frame_still_scores_td() -> void:
	await _make(180.0)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	for d in _match.offense_drivers + _match.defense_drivers:
		d.active = false
	var off := _match.offense_team
	var def := 1 - off
	var scorer: PlayerController = _match.rosters[off][0]
	var tackler: PlayerController = _match.rosters[def][0]
	_match.tackle.blocking = null
	_match.tackle.tuning = (_match.tackle.tuning as TackleTuning).duplicate() as TackleTuning
	_match.tackle.tuning.wrap_base = 1.0
	_match.tackle.tuning.broken_tackle_base = 0.0
	_match.tackle.tuning.stumble_base = 0.0
	_match.tackle.tuning.big_hit_base = 0.0
	var dir := Match.attack_dir_of(off)
	var goal_pos := LiveBallPort.yd_to_world(
			Vector2(0.0, _match.to_field_yd(_match.setup.arena.field_length_yd + 0.3, off)),
			_match.setup.arena)
	scorer.global_position = goal_pos
	tackler.global_position = goal_pos + Vector3(0.0, 0.0, 0.5 * dir)
	_match.ball.give_to(scorer)

	# Tackled in the same frame before _match.step checks _carrier_scored().
	_match.tackle.attempt_tackle(scorer,
			TackleParticipant.create(95.0, 6.0, 50.0, 50.0, 50.0, 50.0), tackler,
			TackleParticipant.create(95.0, 7.0, 50.0, 50.0, 70.0, 70.0))
	assert_bool(_run(300, _phase_is(Phase.PLAY_CALL))).is_true()
	assert_int(_scores.size()).is_equal(1)
	assert_float(_spots[0][0]).is_greater_equal(_match.setup.arena.field_length_yd)


# --- Human control (#28) ---

## Steps until the PRE_SNAP beat is over, then presses the human's snap button.
func _press_snap(action := &"snap") -> void:
	_run(300, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)
	_run(300, func() -> bool: return _match._phase_time >= _match.setup.pre_snap_s)
	Input.action_press(action)
	_match.step(STEP)
	Input.action_release(action)
	_match.step(STEP)


func _humans(team: int) -> Array:
	return (_match.rosters[team] as Array).filter(func(b: PlayerController) -> bool: return b.human_controlled)


func test_the_human_picks_the_play_and_plays_the_qb_on_offense() -> void:
	await _make(60.0, 1, 0, true)
	assert_object(_match.picker).is_not_null()
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	# Nothing moves on its own while the human picks.
	for i in 30:
		_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_array(_humans(0)).is_empty()
	var picked := _match.picker.select_index(2)
	assert_object(picked).is_not_null()
	assert_object(_match.offense_play).is_same(picked)
	assert_int(_match.offense_team).is_equal(0)
	_press_snap()
	assert_bool(_run(120, _phase_is(Phase.LIVE))).is_true()
	_match.step(STEP)
	var humans := _humans(0)
	assert_int(humans.size()).is_equal(1)
	# The QB (or, on a handoff, the carrier) holds the ball.
	assert_bool(_match.ball.holder == humans[0] or _match.ball.holder.get_parent() == humans[0]).is_true()
	assert_array(_humans(1)).is_empty()
	assert_bool(_match.ball.human_team == 0).is_true()


func test_a_human_on_defense_plays_one_defender_and_picks_a_defense() -> void:
	await _make(60.0, 1, 1, true)
	_match.start()
	_run(5, func() -> bool: return _match.picker.visible)
	var picked := _match.picker.select_index(1)
	assert_object(_match.defense_play).is_same(picked)
	assert_bool(_match.defense_play.is_offense()).is_false()
	assert_bool(_run(120, _phase_is(Phase.LIVE))).is_true()
	_match.step(STEP)
	assert_int(_humans(1).size()).is_equal(1)
	assert_array(_humans(0)).is_empty()
	# He is the AI's no more: the driver leaves him alone and the rest move.
	for i in 60:
		_match.step(STEP)
	var others_moved := (_match.rosters[1] as Array).any(func(b: PlayerController) -> bool:
		return not b.human_controlled and b.move_command != Vector3.ZERO)
	assert_bool(others_moved).is_true()


func test_a_whole_game_with_a_human_playing_through_the_picker() -> void:
	await _make(20.0, 3, 0, true)
	_match.start()
	var done := []
	_match.finished.connect(func(a: int, b: int) -> void: done.append([a, b]))
	for i in 60 * 60 * 20:
		if _match.get_phase() == Phase.GAME_END:
			break
		if _match.picker.visible:
			_match.picker.select_coach_pick()
		if _match.get_phase() == Phase.PRE_SNAP and _match.offense_team == 0 \
				and _match._phase_time >= _match.setup.pre_snap_s:
			Input.action_press(&"snap")
		_match.step(STEP)
		Input.action_release(&"snap")
	assert_int(done.size()).is_equal(1)
	assert_int(_match.plays_run).is_greater(8)


func test_the_stick_is_relative_to_the_camera_so_up_is_always_downfield() -> void:
	await _make(60.0, 1, 0)
	_match.start()
	_run(200, _phase_is(Phase.PRE_SNAP))
	var body: PlayerController = _match.rosters[0][0]
	assert_object(body.input_camera).is_same(_match.camera)
	var up := body.stick_to_world(Vector2(0.0, -1.0))
	assert_float(up.z * _match.attack_dir_of(_match.offense_team)).is_greater(0.9)


func test_stick_up_points_away_from_the_camera_when_team_1_has_the_ball() -> void:
	await _make(60.0, 1, 0)
	_match.start()
	_run(200, _phase_is(Phase.PRE_SNAP))
	# The camera as the match puts it behind a team 1 offense (attacking -Z).
	_match.camera.global_position = Vector3(0, 9, 11)
	_match.camera.look_at(Vector3(0, 1, 0))
	var body: PlayerController = _match.rosters[0][0]
	var up := body.stick_to_world(Vector2(0.0, -1.0))
	assert_float(up.z).is_less(-0.9)


## Steps a human-team-1 match to a PRE_SNAP where team 1 (or team 0) has the ball
## and lets the camera settle there. Returns false if that never happens.
func _to_pre_snap_with(offense: int) -> bool:
	_match.start()
	for i in 60 * 60 * 20:
		if _match.get_phase() == Phase.PLAY_CALL and _match.picker.visible:
			_match.picker.select_coach_pick()
		if _match.get_phase() == Phase.PRE_SNAP and _match.offense_team == offense:
			# The camera swings round to the new offense; give it a moment to settle (within pre_snap_s).
			for j in 20:
				_match.step(STEP)
				if _match.get_phase() != Phase.PRE_SNAP:
					break
			return _match.get_phase() == Phase.PRE_SNAP and _match.offense_team == offense
		if _match.get_phase() == Phase.GAME_END:
			return false
		_match.step(STEP)
	return false


func test_a_team_1_human_defends_with_stick_up_going_toward_team_0s_goal() -> void:
	await _make(60.0, 1, 1, true)
	assert_bool(_to_pre_snap_with(0)).is_true()
	var body: PlayerController = _match.rosters[1][0]
	assert_object(body.input_camera).is_same(_match.camera)
	# The camera looks the way team 0 attacks (+Z): stick up is +Z, right is -X.
	var up := body.stick_to_world(Vector2(0.0, -1.0))
	assert_float(up.z).is_greater(0.9)
	var right := body.stick_to_world(Vector2(1.0, 0.0))
	assert_float(right.x).is_less(-0.9)


func test_a_team_1_human_with_the_ball_has_stick_up_going_downfield_the_other_way() -> void:
	await _make(60.0, 1, 1, true)
	assert_bool(_to_pre_snap_with(1)).is_true()
	assert_int(Match.attack_dir_of(1)).is_equal(-1)
	var body: PlayerController = _match.rosters[1][0]
	assert_object(body.input_camera).is_same(_match.camera)
	# Camera behind team 1, looking toward -Z: up is -Z (downfield), right is +X.
	var up := body.stick_to_world(Vector2(0.0, -1.0))
	assert_float(up.z).is_less(-0.9)
	var right := body.stick_to_world(Vector2(1.0, 0.0))
	assert_float(right.x).is_greater(0.9)
	var diag := body.stick_to_world(Vector2(1.0, -1.0).normalized())
	assert_float(diag.length()).is_equal_approx(1.0, 0.01)
	assert_float(diag.z).is_less(0.0)
	assert_float(diag.x).is_greater(0.0)


func test_the_human_picks_the_try_after_his_touchdown() -> void:
	await _make(180.0, 1, 0, true)
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	_match.picker.select_index(0)
	_press_snap()
	assert_bool(_run(200, _phase_is(Phase.LIVE))).is_true()
	var scorer: PlayerController = _match.rosters[0][0]
	_match.ball.give_to(scorer)
	var goal_z := LiveBallPort.yd_to_world(Vector2(0, _match.to_field_yd(
			_match.setup.arena.field_length_yd + 1.0, 0)), _match.setup.arena).z
	scorer.global_position = Vector3(0, 0, goal_z)
	_match.step(STEP)
	# The try call: the picker opens in try mode with only run-try plays first.
	assert_bool(_run(30, func() -> bool: return _match.picker.visible and _match.picker.is_try)).is_true()
	for p: Play in _match.picker.get_shown_plays():
		assert_bool(p.category in Play.PASS_CATEGORIES).is_false()
	_match.picker.set_try_choice(CoachAI.TryChoice.PASS)
	var picked := _match.picker.select_index(0)
	assert_bool(picked.category in Play.PASS_CATEGORIES).is_true()
	assert_int(_match.rules.get_try_kind()).is_equal(MatchRules.TryKind.PASS)
	assert_bool(_match.ball.forward_passes_disabled).is_false()
	var from_goal := _match.setup.arena.field_length_yd - _match.rules.get_spot_yd()
	assert_float(from_goal).is_equal_approx(_match.setup.rules.pass_try_spot_yd, 0.001)


# --- Human snap and throw-away (#112) ---

func _human_to_pre_snap() -> void:
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	_match.picker.set_view(PlayPicker.View.FULL)
	_match.picker.select_index(2)
	assert_bool(_run(300, _phase_is(Phase.PRE_SNAP))).is_true()


func test_a_human_offense_waits_for_the_snap_button() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	# Well past the old automatic snap time: still lined up.
	for i in 300:
		_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	Input.action_press(&"snap")
	_match.step(STEP)
	Input.action_release(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	assert_int(_match.plays_run).is_equal(1)


func test_the_snap_button_is_ignored_during_the_line_up_beat() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	Input.action_press(&"snap")
	_match.step(STEP)
	Input.action_release(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	assert_bool(_run(100, _phase_is(Phase.LIVE))).is_false()


func test_a_snap_pressed_within_the_buffer_waits_for_the_line_up() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	_run(120, func() -> bool: return _match._phase_time >= _match.setup.pre_snap_s - 0.08)
	Input.action_press(&"snap")
	_match.step(STEP)
	Input.action_release(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	assert_bool(_run(8, _phase_is(Phase.LIVE))).is_true()


func test_a_buffered_move_follows_control_when_a_teammate_catches_the_ball() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	_match._update_human_control()
	var ball := _match.ball
	var passer := _match.human_control.current
	var receiver: PlayerController = _match.rosters[0][1] if _match.rosters[0][0] == passer else _match.rosters[0][0]
	ball._start_flight(ball.global_position, Vector3.BACK, 0.0, 0.1)
	ball.state = Ball.State.IN_FLIGHT
	# Sample the same forward-pass context even when the possession query has
	# no team to report. The catch and control handoff still use the real ball.
	var unowned := auto_free(UnownedForwardPass.new()) as Ball
	unowned.state = Ball.State.IN_FLIGHT
	unowned.team = ball.team
	_match.ball = unowned
	Input.action_press(&"spin")
	_match._sample_gameplay_input(STEP)
	Input.action_release(&"spin")
	_match.ball = ball
	var run := Vector3(0.0, 0.0, 8.0)
	passer._carrier_step(run, STEP)
	assert_str(String(_match._gameplay_input.action)).is_equal("spin")
	ball.give_to(receiver.get_catcher())
	ball.forward_passes_disabled = true
	_match._update_human_control()
	assert_object(_match.human_control.current).is_same(receiver)
	receiver._carrier_step(run, STEP)
	assert_int(receiver.carrier_moves.state).is_equal(CarrierMoves.State.SPIN)
	assert_str(String(_match._gameplay_input.action)).is_empty()


func test_the_whistle_clears_pending_input() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	Input.action_press(&"juke_left")
	_match._sample_gameplay_input(STEP)
	Input.action_release(&"juke_left")
	assert_str(String(_match._gameplay_input.action)).is_equal("juke_left")
	assert_bool(_match.state_machine.end_play()).is_true()
	assert_str(String(_match._gameplay_input.action)).is_empty()


func test_a_routine_down_reopens_the_human_play_picker_without_waiting() -> void:
	await _make(180.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	var carrier := _match.ball.holder
	_match.tackle.carrier_down.emit(carrier, Tackle.Outcome.WRAP)
	_bus.match_play_ended.emit()
	_assert_next_call_is_immediate()


func test_an_incompletion_reopens_the_human_play_picker_without_waiting() -> void:
	await _make(180.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	_match.ball.state = Ball.State.DEAD
	_match.ball.holder = null
	_match.ball.incomplete.emit()
	_bus.match_play_ended.emit()
	_assert_next_call_is_immediate()


func _assert_next_call_is_immediate() -> void:
	assert_int(_match.get_phase()).is_equal(Phase.WHISTLE)
	_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_int(_spots.size()).is_equal(1)
	_match.step(STEP)
	assert_bool(_match.picker.visible).is_true()
	assert_bool(_match.picker.is_try).is_false()


func test_an_early_tackle_retries_when_the_defenders_recovery_ends() -> void:
	await _make(60.0, 1, 1, true)
	_human_to_pre_snap()
	assert_bool(_run(300, _phase_is(Phase.LIVE))).is_true()
	var carrier: PlayerController = _match.rosters[0][0]
	var defender: PlayerController = _match.rosters[1][0]
	_match.ball.give_to(carrier)
	defender.global_position = carrier.global_position + Vector3(0.25, 0.0, 0.0)
	_match.human_control.current = defender
	_match.human_tackle.recover_s = 0.08
	var attempts := [0]
	_match.tackle.tackle_resolved.connect(func(_carrier: Node3D, _tackler: Node3D, _outcome: int) -> void:
		attempts[0] += 1)
	Input.action_press(&"tackle")
	_match._sample_gameplay_input(STEP)
	Input.action_release(&"tackle")
	_match._human_tackles(defender)
	assert_int(attempts[0]).is_equal(0)
	_match._sample_gameplay_input(0.08)
	_match.human_tackle.advance(0.08)
	_match._human_tackles(defender)
	assert_int(attempts[0]).is_equal(1)
	assert_str(String(_match._gameplay_input.action)).is_empty()


func test_pressing_tackle_mid_lunge_clears_input_without_falling_through() -> void:
	await _make(60.0, 1, 1, true)
	_human_to_pre_snap()
	assert_bool(_run(300, _phase_is(Phase.LIVE))).is_true()
	var carrier: PlayerController = _match.rosters[0][0]
	var defender: PlayerController = _match.rosters[1][0]
	_match.ball.give_to(carrier)
	_match.human_control.current = defender
	_match.tackle.tuning.lunge_windup_s = 0.05
	_match.tackle.tuning.lunge_active_s = 0.25
	_match.tackle.tuning.lunge_speed_mps = 11.0
	_match.tackle.tuning.lunge_reach_m = 1.6
	defender.global_position = carrier.global_position + Vector3(0.5, 0.0, 0.0)

	var attempts := [0]
	_match.tackle.tackle_resolved.connect(func(_c: Node3D, _t: Node3D, _o: int) -> void:
		attempts[0] += 1)

	assert_bool(defender.start_tackle_lunge(carrier.global_position - defender.global_position,
			carrier, _match.tackle, _match.setup.defense_ai, Tackle.Attempt.DIVE)).is_true()
	assert_bool(defender.is_in_tackle_lunge()).is_true()

	Input.action_press(&"tackle")
	_match._sample_gameplay_input(STEP)
	Input.action_release(&"tackle")
	_match._human_tackles(defender)
	assert_int(attempts[0]).is_equal(0)
	assert_str(String(_match._gameplay_input.action)).is_empty()


func test_lunge_whiff_sets_human_tackle_recover_and_gates_next_lunge() -> void:
	await _make(60.0, 1, 1, true)
	_human_to_pre_snap()
	assert_bool(_run(300, _phase_is(Phase.LIVE))).is_true()
	var carrier: PlayerController = _match.rosters[0][0]
	var defender: PlayerController = _match.rosters[1][0]
	_match.ball.give_to(carrier)
	_match.human_control.current = defender
	_match.tackle.tuning.lunge_windup_s = 0.0
	_match.tackle.tuning.lunge_active_s = 0.05
	_match.tackle.tuning.lunge_speed_mps = 11.0
	_match.tackle.tuning.lunge_whiff_recover_s = 0.4
	_match.tackle.tuning.lunge_reach_m = 1.6
	_match.tackle.tuning.dive_tackle_cooldown_s = 1.5
	_match.setup.defense_ai.missed_tackle_recover_s = 0.6
	defender.global_position = carrier.global_position + Vector3(15.0, 0.0, 0.0)

	Input.action_press(&"dive_tackle")
	_match._sample_gameplay_input(STEP)
	Input.action_release(&"dive_tackle")
	_match._human_tackles(defender)
	assert_bool(defender.is_in_tackle_lunge()).is_true()

	for _i in 6:
		defender.physics_step(STEP)
	assert_float(_match.human_tackle.recover_s).is_equal_approx(1.5, 0.001)

	# Clear lunge state and verify human_tackle.recover_s > 0 gates a new lunge.
	defender._reset_tackle_lunge()
	Input.action_press(&"dive_tackle")
	_match._sample_gameplay_input(STEP)
	Input.action_release(&"dive_tackle")
	_match._human_tackles(defender)
	assert_bool(defender.is_in_tackle_lunge()).is_false()


func test_the_play_clock_snaps_a_human_offense_that_never_presses() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	var left := _match.clock.get_play_clock_sec()
	assert_float(left).is_greater(0.0)
	_match.clock.advance(left + 0.1)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)


func test_a_slot_one_human_snaps_with_the_p2_action() -> void:
	await _make(60.0, 1, 0, true)
	_match.human_slot = 1
	_human_to_pre_snap()
	for i in 90:
		_match.step(STEP)
	# Slot 0's button does nothing now.
	Input.action_press(&"snap")
	_match.step(STEP)
	Input.action_release(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	if not InputMap.has_action(&"p2_snap"):
		return
	Input.action_press(&"p2_snap")
	_match.step(STEP)
	Input.action_release(&"p2_snap")
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)


func test_a_cpu_offense_still_snaps_by_itself_when_the_human_defends() -> void:
	await _make(60.0, 1, 1, true)
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	_match.picker.select_index(0)
	assert_bool(_run(400, _phase_is(Phase.LIVE))).is_true()


## Steps the match through a throw's windup (#263) so the ball is in the air.
func _finish_windup(ball: Ball) -> void:
	for i in 60:
		if not ball.is_winding_up():
			return
		_match.step(STEP)


func test_switch_player_takes_control_of_a_receiver_after_a_human_pass() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	_match.step(STEP)
	var qb := _match.human_control.current
	var ball := _match.ball
	var slot := 0
	while ball.receivers_by_slot[slot] == null:
		slot += 1
	var receiver := ball.receivers_by_slot[slot].get_parent() as PlayerController
	for catcher in ball.receivers_by_slot:
		if catcher != null:
			var body := catcher.get_parent() as PlayerController
			body.global_position = qb.global_position - Vector3(12.0, 0.0, 0.0)
	receiver.global_position = qb.global_position + Vector3(8.0, 0.0, 0.0)
	receiver.velocity = Vector3.ZERO
	assert_bool(ball.throw_to_slot(slot, true)).is_true()
	_finish_windup(ball)
	_match._update_human_control()
	assert_object(_match.human_control.current).is_same(qb)
	Input.action_press(&"switch_defender")
	_match._update_human_control()
	Input.action_release(&"switch_defender")
	assert_object(_match.human_control.current).is_same(receiver)
	assert_bool(receiver.human_controlled).is_true()


func test_switching_with_space_does_not_leave_a_jump_press_for_the_new_body() -> void:
	# Issue #438: switch_defender and jump share Space / A.
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	_match.step(STEP)
	var qb := _match.human_control.current
	var ball := _match.ball
	var slot := 0
	while ball.receivers_by_slot[slot] == null:
		slot += 1
	var receiver := ball.receivers_by_slot[slot].get_parent() as PlayerController
	for catcher in ball.receivers_by_slot:
		if catcher != null:
			(catcher.get_parent() as PlayerController).global_position = qb.global_position - Vector3(12.0, 0.0, 0.0)
	receiver.global_position = qb.global_position + Vector3(8.0, 0.0, 0.0)
	receiver.velocity = Vector3.ZERO
	assert_bool(ball.throw_to_slot(slot, true)).is_true()
	_finish_windup(ball)
	_match._update_human_control()
	var buffer: GameplayInputBuffer = _match._gameplay_input
	Input.action_press(&"switch_defender")
	Input.action_press(&"jump")
	buffer.sample(0, Match.GAMEPLAY_BUTTONS)
	buffer.remember(&"jump", 0.2)
	assert_bool(buffer.pressed(&"jump")).is_true()
	_match._update_human_control()
	Input.action_release(&"switch_defender")
	assert_object(_match.human_control.current).is_same(receiver)
	assert_bool(buffer.pressed(&"jump")).is_false()
	assert_str(String(buffer.action)).is_empty()
	# Let go, then a fresh press reads as a jump again.
	Input.action_release(&"jump")
	buffer.sample(0, Match.GAMEPLAY_BUTTONS)
	Input.action_press(&"jump")
	buffer.sample(0, Match.GAMEPLAY_BUTTONS)
	Input.action_release(&"jump")
	assert_bool(buffer.pressed(&"jump")).is_true()


func test_a_scripted_human_snaps_then_throws_the_ball_away() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	_match.step(STEP)
	var los_spot := _match.to_team_yd(_match.los_field_yd, 0)
	var downs_before := _match.rules.get_down()
	var press := InputEventAction.new()
	press.action = &"throw_away"
	press.pressed = true
	_match.ball._unhandled_input(press)
	assert_bool(_match.ball.is_winding_up()).is_true()
	_finish_windup(_match.ball)
	assert_int(_match.ball.state).is_equal(Ball.State.IN_FLIGHT)
	assert_bool(_run(300, _phase_is(Phase.PLAY_CALL))).is_true()
	# Dead where it landed, no turnover, the down counted, spotted at the line.
	assert_int(_match.offense_team).is_equal(0)
	assert_int(_match.rules.get_down()).is_equal(downs_before + 1)
	assert_float(_spots.back()[0]).is_equal_approx(los_spot, 0.01)
	assert_bool(_spots.back()[1]).is_false()


func test_play_call_shows_both_formations_in_the_wide_shot_and_the_pick_cuts_back() -> void:
	await _make(60.0, 1, 0, true)
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	assert_bool(_match.camera.play_call_shot).is_true()
	# Both teams are already lined up at the line of scrimmage behind the picker.
	var los_z := _match.los_field_yd
	var near := 0
	for team in 2:
		for body: PlayerController in _match.rosters[team]:
			var yd := LiveBallPort.world_to_yd(body.global_position, _match.setup.arena).y
			if absf(yd - los_z) <= 16.0:
				near += 1
	assert_int(near).is_equal(_match.rosters[0].size() + _match.rosters[1].size())
	# Expanding to the full playbook lets the human browse and highlight another play.
	_match.picker.set_view(PlayPicker.View.FULL)
	var before: Array = _match.rosters[0].map(func(b: PlayerController) -> Vector3: return b.global_position)
	_match.picker._focus_play(3)
	var after: Array = _match.rosters[0].map(func(b: PlayerController) -> Vector3: return b.global_position)
	assert_bool(before != after or _match.picker.get_shown_plays()[3].formation == _match.picker.get_shown_plays()[0].formation).is_true()
	_match.picker.select_index(3)
	assert_bool(_match.camera.play_call_shot).is_false()


func test_picker_manual_replay_enters_from_play_call_and_returns_on_exit() -> void:
	await _make(60.0, 1, 0, true)
	_match.start()
	# Play 1: pick a play, snap, run briefly, whistle, resolve hold.
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	assert_bool(_match.picker.replay_available).is_false()
	_match.picker.select_index(0)
	assert_bool(_run(120, _phase_is(Phase.PRE_SNAP))).is_true()
	_run(roundi(_match.setup.pre_snap_s / STEP) + 2, func() -> bool: return false)
	_match.state_machine.snap_ball()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	for i in 10:
		_match.step(STEP)
	_match._bus().match_play_ended.emit()
	assert_bool(_run(180, func() -> bool: return _match.get_phase() == Phase.PLAY_CALL and _match.picker.visible)).is_true()
	# Play 2 PLAY_CALL: manual replay is now offered and enters InstantReplay cleanly.
	assert_bool(_match.picker.replay_available).is_true()
	assert_bool(_match.picker.request_replay()).is_true()
	assert_bool(_match.instant_replay.is_active()).is_true()
	assert_bool(_match.pause_menu.visible).is_false()
	_match.instant_replay.exit()
	assert_bool(_match.instant_replay.is_active()).is_false()
	assert_bool(_match.pause_menu.visible).is_false()
	assert_bool(_match.picker.visible).is_true()


func test_a_snap_button_held_through_the_pause_menu_does_not_snap_on_resume() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	for i in 90:
		_match.step(STEP)
	assert_bool(_match.pause_game()).is_true()
	Input.action_press(&"snap")
	_match.resume_game()
	_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	Input.action_release(&"snap")
	_match.step(STEP)
	Input.action_press(&"snap")
	_match.step(STEP)
	Input.action_release(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)


func test_a_human_defender_is_picked_pre_snap_and_the_button_cycles() -> void:
	await _make(60.0, 1, 1, true)
	_match.start()
	_run(5, func() -> bool: return _match.picker.visible)
	_match.picker.select_index(1)
	assert_bool(_run(120, _phase_is(Phase.PRE_SNAP))).is_true()
	_match.step(STEP)
	var first := _humans(1)
	assert_int(first.size()).is_equal(1)
	# The match cycles with the same call the switch button makes.
	var second := _match.human_control.cycle(_match.rosters[1])
	assert_object(second).is_not_same(first[0])


func test_a_forced_fumble_turns_the_held_ball_loose_and_keeps_the_play_live() -> void:
	await _make(60.0, 1, 0, true)
	_match.start()
	_run(5, func() -> bool: return _match.picker.visible)
	_match.picker.select_index(2)
	_press_snap()
	assert_bool(_run(120, _phase_is(Phase.LIVE))).is_true()
	_match.step(STEP)
	var holder := _match.ball.holder
	assert_object(holder).is_not_null()
	_match.tackle.forced_fumble.emit(holder, holder, Vector3(0, 2.5, 0))
	assert_int(_match.ball.state).is_equal(Ball.State.LOOSE)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)


func test_a_hand_stepped_match_has_no_juice_so_timing_stays_exact() -> void:
	await _make(60.0, 1, -1, true)
	assert_object(_match.juice).is_null()
	assert_float(Engine.time_scale).is_equal(1.0)


func test_pause_and_leaving_the_scene_restore_time_scale_mid_effect() -> void:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_start = false
	_match.with_hud = true
	add_child(_match)
	await await_idle_frame()
	assert_object(_match.juice).is_not_null()
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	_match.ball.wall_caught.emit(null)
	assert_float(Engine.time_scale).is_less(1.0)
	_match.start()
	_match._phase = Phase.LIVE
	_match.pause_game()
	assert_float(Engine.time_scale).is_equal(1.0)
	_match.resume_game()
	_match.ball.wall_caught.emit(null)
	assert_float(Engine.time_scale).is_less(1.0)
	remove_child(_match)
	assert_float(Engine.time_scale).is_equal(1.0)
	_match.free()
	_match = null

## Builds a match like _make(), with a difficulty level for the CPU team (#169).
func _make_with_difficulty(level: StringName, human_team: int, setup: MatchSetup = null) -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = human_team
	_match.difficulty = level
	if setup != null:
		_match.setup = setup
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func test_the_cpu_team_plays_the_chosen_difficulty_and_the_human_team_its_own() -> void:
	var m := await _make_with_difficulty(&"legend", 0)
	var legend := m.setup.difficulty_levels.profile(&"legend")
	# Human team 0: the setup's own (Pro) tunings, the very same resources.
	assert_object(m.team_ai[0].coach).is_same(m.setup.coach_ai)
	assert_object(m.team_ai[0].offense).is_same(m.setup.offense_ai)
	assert_object(m.team_ai[0].defense).is_same(m.setup.defense_ai)
	assert_bool(m.coaches[0].tuning.audible_enabled).is_false()
	# CPU team 1: Legend.
	assert_bool(m.coaches[1].tuning.audible_enabled).is_true()
	assert_int(m.coaches[1].tuning.tendency_window).is_equal(legend.tendency_window)
	assert_float(m.team_ai[1].defense.reaction_delay_s).is_equal_approx(legend.reaction_delay_s, 0.0001)
	assert_float(m.team_ai[1].offense.qb_read_accuracy).is_equal_approx(legend.qb_read_accuracy, 0.0001)


func test_cpu_vs_cpu_gives_both_teams_the_chosen_difficulty() -> void:
	var m := await _make_with_difficulty(&"rookie", -1)
	for team in 2:
		assert_int(m.coaches[team].tuning.tendency_window).is_equal(0)
		assert_float(m.team_ai[team].defense.reaction_delay_s).is_equal_approx(0.45, 0.0001)


func test_without_difficulty_levels_every_team_plays_the_setup_tunings() -> void:
	var setup := (load("res://data/match/capsule_match.tres") as MatchSetup).duplicate() as MatchSetup
	setup.difficulty_levels = null
	var m := await _make_with_difficulty(&"legend", 0, setup)
	for team in 2:
		assert_object(m.team_ai[team].coach).is_same(setup.coach_ai)
		assert_object(m.team_ai[team].defense).is_same(setup.defense_ai)


func test_a_human_pass_leaves_the_receiver_to_the_ai_until_the_ball_arrives() -> void:
	# Issue #193: the human throws and lets go of the stick. The receiver must
	# keep running his AI route to the landing spot, not stop under human control.
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	for i in 30:
		_match.step(STEP)
	var ball := _match.ball
	var qb := ball.holder as PlayerController if ball.holder is PlayerController \
		else ball.holder.get_parent() as PlayerController
	# A route runner: his AI breaks to the ball (a blocker's does not, see #193 notes).
	var od: AIOffenseDriver = _match.offense_drivers[0]
	var target: PlayerController = null
	for slot in ball.receivers_by_slot.size():
		var catcher := ball.receivers_by_slot[slot]
		if catcher == null or catcher.get_parent() == qb:
			continue
		var role: StringName = od.players.find_key(catcher.get_parent())
		if not od.coordinator.brains.get(role) is ReceiverAI:
			continue
		if ball.throw_to_slot(slot, true):
			target = catcher.get_parent() as PlayerController
			break
	assert_object(target).override_failure_message("no receiver could be thrown to").is_not_null()
	_finish_windup(ball)
	assert_int(ball.state).is_equal(Ball.State.IN_FLIGHT)
	# This is about who steers the receiver: no swats or tips sending the ball
	# somewhere else (#866).
	ball.pass_tuning = ball.pass_tuning.duplicate()
	ball.pass_tuning.tip_enabled = false
	var landing := ball.position_in(ball.flight_time_left())
	var last_gap := INF
	for i in 400:
		var at := ball.global_position
		_match.step(STEP)
		# He reaches the landing spot, or meets the ball on its way there
		# (a pass is played where it meets his hands): measured after each
		# step, the one that plays the ball included.
		last_gap = minf(Vector2(target.global_position.x - landing.x, target.global_position.z - landing.z).length(),
				Vector2(target.global_position.x - at.x, target.global_position.z - at.z).length())
		if ball.state != Ball.State.IN_FLIGHT:
			break
		assert_bool(target.human_controlled).override_failure_message(
			"the human took the receiver mid-flight").is_false()
	assert_int(ball.state).is_not_equal(Ball.State.IN_FLIGHT)
	assert_float(last_gap).override_failure_message("receiver %.2f m from the landing spot" % last_gap) \
		.is_less_equal(ball.tuning.catch_radius_m)


func test_heat_d_plays_the_cpu_team_on_the_blend_at_that_d() -> void:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = 0
	_match.heat_d = 0.5
	add_child(_match)
	await await_idle_frame()
	var expected := DifficultyRamp.blend(_match.setup.difficulty_levels, 0.5)
	assert_float(_match.team_ai[1].defense.reaction_delay_s).is_equal_approx(expected.defense.reaction_delay_s, 0.0001)
	assert_float(_match.team_ai[1].offense.qb_read_accuracy).is_equal_approx(expected.offense.qb_read_accuracy, 0.0001)
	assert_object(_match.team_ai[0].coach).is_same(_match.setup.coach_ai)


func test_finished_handler_gets_the_final_score_and_stats() -> void:
	await _make(20.0)
	var got := []
	_match.finished_handler = func(a: int, b: int, stats: MatchStats) -> void: got.append([a, b, stats])
	_match.start()
	_bus.match_phase_changed.emit(Phase.GAME_END, Phase.WHISTLE, false)
	assert_int(got.size()).is_equal(1)
	assert_int(got[0][0]).is_equal(_match.rules.get_score(0))
	assert_object(got[0][2]).is_same(_match.stats_feed.stats)


func test_every_player_wears_their_teams_colours_on_the_bulky_body() -> void:
	await _make()
	var kits := _match.setup.uniforms()
	for team in 2:
		for body: PlayerController in _match.rosters[team]:
			# The bulky body (#793) wears its kit in its texture: no gear pieces over it.
			assert_array(body.find_children("Gear_*", "MeshInstance3D", true, false)).is_empty()
			var material := (body.find_child("BodyMesh", true, false) as MeshInstance3D).material_override as ShaderMaterial
			assert_object(material.get_shader_parameter("primary_color")).is_equal(kits[team].primary)
			# No helmets: the hair stays on show.
			assert_bool(body.find_child("HairMesh", true, false).visible).is_true()


func test_jersey_numbers_use_the_roster_or_slot_and_follow_player_changes() -> void:
	var roster := preload("res://data/teams/roster_wreckers.tres") as TeamRoster
	await _make(20.0, 1, -1, false, [roster])
	for team in 2:
		var numbers := {}
		for slot: int in _match.rosters[team].size():
			var player: PlayerController = _match.rosters[team][slot]
			var expected := roster.players[slot].jersey if team == 0 else slot + 1
			assert_int(player.jersey_number()).is_equal(expected)
			numbers[player.jersey_number()] = true
		assert_int(numbers.size()).is_equal(_match.rosters[team].size())
	var first: PlayerController = _match.rosters[0][0]
	var replacement := first.player_data.duplicate() as PlayerData
	for number: int in [0, 9, 42, 99]:
		replacement.jersey = number
		first.set_player_data(replacement)
		assert_int(first.jersey_number()).is_equal(number)
	first.set_player_data(null)
	assert_int(first.jersey_number()).is_equal(first.jersey_slot_number)


# --- Issue #209: the control ring ---


func _visible_rings() -> Array:
	var out: Array = []
	for roster: Array in _match.rosters:
		for b: PlayerController in roster:
			var ring := b.get_node_or_null("ControlRing") as ControlRing
			assert_object(ring).is_not_null()
			ring.refresh()
			if ring.visible:
				out.append(b)
	return out


func test_the_control_ring_follows_the_human_controlled_player() -> void:
	await _make(60.0, 1, 1, true)
	_match.start()
	_run(5, func() -> bool: return _match.picker.visible)
	# Picking a play: nobody is controlled, so no ring.
	assert_array(_visible_rings()).is_empty()
	_match.picker.select_index(1)
	assert_bool(_run(120, _phase_is(Phase.LIVE))).is_true()
	_match.step(STEP)
	var humans := _humans(1)
	assert_int(humans.size()).is_equal(1)
	assert_array(_visible_rings()).contains_exactly([humans[0]])
	# A switch moves the ring to the new body.
	var other: PlayerController = (_match.rosters[1] as Array).filter(
		func(b: PlayerController) -> bool: return b != humans[0])[0]
	HumanControl.new().apply(other, _match.rosters[1])
	assert_array(_visible_rings()).contains_exactly([other])


func test_no_control_ring_in_a_cpu_only_match() -> void:
	await _make(60.0, 1, -1)
	_match.start()
	_run(200, _phase_is(Phase.LIVE))
	assert_array(_visible_rings()).is_empty()


## Run plays cannot be thrown (#230); pass plays can.
func test_forward_passes_are_off_on_run_plays_and_on_for_pass_plays() -> void:
	await _make(60.0, 1, 0, true)
	var run_play: Play = null
	var pass_play: Play = null
	for p: Play in _match.setup.offense_playbook:
		if p.category == Play.Category.RUN and run_play == null:
			run_play = p
		elif p.category in Play.PASS_CATEGORIES and pass_play == null:
			pass_play = p
	assert_object(run_play).is_not_null()
	assert_object(pass_play).is_not_null()
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	_match.picker.set_view(PlayPicker.View.FULL)
	_match.picker.select_index(_match.picker.get_shown_plays().find(run_play))
	assert_bool(_match.ball.forward_passes_disabled).is_true()
	assert_bool(_run(300, _phase_is(Phase.PRE_SNAP))).is_true()
	# An audible to a pass play turns passing back on.
	_match._swap_human_play(pass_play)
	assert_bool(_match.ball.forward_passes_disabled).is_false()
	_match._swap_human_play(run_play)
	assert_bool(_match.ball.forward_passes_disabled).is_true()


## A human run play (#230): the QB and the back meet on their own, the human
## gets the back the moment he holds the ball.
func test_a_human_run_play_hands_off_by_itself_and_gives_the_stick_to_the_back() -> void:
	await _make(60.0, 1, 0, true)
	var run_play: Play = null
	for p: Play in _match.setup.offense_playbook:
		if p.category == Play.Category.RUN and p.display_name == "Inside Zone":
			run_play = p
	if run_play == null:
		for p: Play in _match.setup.offense_playbook:
			if p.category == Play.Category.RUN:
				run_play = p
				break
	assert_object(run_play).is_not_null()
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	_match.picker.set_view(PlayPicker.View.FULL)
	_match.picker.select_index(_match.picker.get_shown_plays().find(run_play))
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	var od: AIOffenseDriver = _match.offense_drivers[0]
	if od.coordinator.carry_role == &"":
		return # a QB-run play: no handoff to test
	assert_bool(od.handoff_pending()).is_true()
	var seen_pending_without_human := false
	for i in 240:
		_match.step(STEP)
		if od.handoff_pending() and _humans(0).is_empty():
			seen_pending_without_human = true
		if not od.handoff_pending():
			break
	assert_bool(seen_pending_without_human).is_true()
	assert_bool(od.handoff_pending()).is_false()
	_match.step(STEP)
	var humans := _humans(0)
	assert_int(humans.size()).is_equal(1)
	assert_object(_match.ball.holder).is_not_null()
	assert_bool(_match.ball.holder == humans[0] or _match.ball.holder.get_parent() == humans[0]).is_true()


## Catch in stride (#232): the receiver is still running when the ball arrives
## (no brake on the spot). What happens to his speed after the catch is covered
## in catch_stride_test.gd.
func test_a_receiver_catches_a_human_pass_on_the_move() -> void:
	await _make(60.0, 1, 0, true)
	_human_to_pre_snap()
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	for i in 30:
		_match.step(STEP)
	var ball := _match.ball
	var qb := ball.holder as PlayerController if ball.holder is PlayerController \
		else ball.holder.get_parent() as PlayerController
	var od: AIOffenseDriver = _match.offense_drivers[0]
	var target: PlayerController = null
	for slot in ball.receivers_by_slot.size():
		var catcher := ball.receivers_by_slot[slot]
		if catcher == null or catcher.get_parent() == qb:
			continue
		var role: StringName = od.players.find_key(catcher.get_parent())
		if not od.coordinator.brains.get(role) is ReceiverAI:
			continue
		if ball.throw_to_slot(slot, true):
			target = catcher.get_parent() as PlayerController
			break
	assert_object(target).override_failure_message("no receiver could be thrown to").is_not_null()
	_finish_windup(ball)
	var speed_at_arrival := 0.0
	for i in 400:
		_match.step(STEP)
		if ball.state != Ball.State.IN_FLIGHT:
			break
		speed_at_arrival = Vector2(target.velocity.x, target.velocity.z).length()
	# He ran through the spot, not parked on it.
	assert_float(speed_at_arrival).override_failure_message(
		"receiver arrived at %.2f m/s" % speed_at_arrival).is_greater(2.0)


func test_pre_snap_flip_moves_players_and_blocks_snap_until_set() -> void:
	await _make(180.0, 1, 0, true)
	_human_to_pre_snap()
	var wr1: PlayerController = _match._off_bodies[&"WR1"]
	var start_x := wr1.global_position.x
	assert_bool(_match.flip_human_play()).is_true()
	assert_bool(_match.is_pre_snap_shifting()).is_true()
	# No instant teleport: WR1 is still at start_x right after flipping.
	assert_float(wr1.global_position.x).is_equal_approx(start_x, 0.01)
	# Pressing snap while shifting must NOT start the play.
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	# Step until all shifting players reach their flipped positions.
	for i in 300:
		_match.step(STEP)
		if not _match.is_pre_snap_shifting():
			break
	assert_bool(_match.is_pre_snap_shifting()).is_false()
	assert_float(wr1.global_position.x).is_equal_approx(-start_x, 0.25)
	# Once set, snap succeeds.
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)


func _recap_snap() -> void:
	assert_bool(_run(300, _phase_is(Phase.LIVE))).is_true()
	for driver in _match.offense_drivers + _match.defense_drivers:
		driver.active = false


func _recap_spot(yards: float, carrier_team: int) -> void:
	var carrier: PlayerController = _match.rosters[carrier_team][0]
	carrier.global_position = LiveBallPort.yd_to_world(
			Vector2(0.0, _match.to_field_yd(yards, _match.offense_team)), _match.setup.arena)
	_match.ball.give_to(carrier)
	_bus.match_play_ended.emit()
	_match.step(STEP)


func test_drive_chart_spans_quarters_but_closes_at_halftime() -> void:
	await _make(20.0)
	_match.start()
	_recap_snap()
	var team := _match.offense_team
	var start := _match.rules.get_spot_yd()
	var play_name := _match.offense_play.display_name
	_match.clock.advance(20.0)
	_recap_spot(start + 3.0, team)
	assert_int(_match.get_phase()).is_equal(Phase.QUARTER_END)
	assert_array(_match.drive_log.drives_snapshot()).is_empty()
	assert_int(_match.drive_log.total_plays()).is_equal(1)

	_recap_snap()
	assert_int(_match.clock.get_quarter()).is_equal(2)
	_match.clock.advance(20.0)
	_recap_spot(start + 5.0, team)
	assert_int(_match.get_phase()).is_equal(Phase.HALF_END)
	var drives := _match.drive_log.drives_snapshot()
	assert_int(drives.size()).is_equal(1)
	var drive := drives[0]
	assert_int(drive["quarter"]).is_equal(1)
	assert_int(drive["result"]).is_equal(DriveLog.Result.END_OF_HALF)
	assert_float(drive["elapsed_s"]).is_equal_approx(40.0, 0.1)
	assert_float(drive["net_yards"]).is_equal_approx(5.0, 0.01)
	var plays: Array = drive["plays"]
	assert_int(plays[0]["down"]).is_equal(1)
	assert_int(plays[1]["down"]).is_equal(2)
	assert_str(plays[0]["play_name"]).is_equal(play_name)

	_recap_snap()
	assert_int(_match.drive_log.active_drive()["team"]).is_equal(1 - team)
	assert_int(_match.drive_log.active_drive()["quarter"]).is_equal(3)


func _recap_recover_fumble(yards: float, team: int) -> void:
	var recoverer: PlayerController = _match.rosters[team][0]
	recoverer.global_position = LiveBallPort.yd_to_world(
			Vector2(0.0, _match.to_field_yd(yards, _match.offense_team)), _match.setup.arena)
	var ball := _match.ball
	ball.fumble()
	ball.global_position = recoverer.global_position
	ball._try_recover()
	assert_object(ball.holder).is_same(recoverer.get_catcher())
	_bus.match_play_ended.emit()
	_match.step(STEP)


func test_drive_chart_distinguishes_recovered_and_lost_fumbles() -> void:
	await _make(180.0)
	_match.start()
	_recap_snap()
	var offense := _match.offense_team
	var start := _match.rules.get_spot_yd()
	_recap_recover_fumble(start + 2.0, offense)
	assert_array(_match.drive_log.drives_snapshot()).is_empty()

	_recap_snap()
	_recap_recover_fumble(start + 4.0, 1 - offense)
	var drives := _match.drive_log.drives_snapshot()
	assert_int(drives.size()).is_equal(1)
	var drive := drives[0]
	assert_int(drive["result"]).is_equal(DriveLog.Result.FUMBLE)
	var plays: Array = drive["plays"]
	assert_int(plays.size()).is_equal(2)
	for play: Dictionary in plays:
		assert_array(play["flags"]).contains([String(DriveLog.FLAG_FUMBLE)])


func test_final_snap_is_in_the_recap_once_and_rematch_starts_empty() -> void:
	await _make(20.0, 1, -1, true)
	_match.start()
	_recap_snap()
	var goal := _match.setup.arena.field_length_yd
	_recap_spot(goal + 1.0, _match.offense_team)
	_recap_snap()
	assert_bool(_match.state_machine.is_try()).is_true()
	_recap_spot(goal - 2.0, _match.offense_team)
	assert_int(_match.drive_log.total_plays()).is_equal(1)

	# Burn each quarter but leave one normal drive open on the final whistle.
	for quarter in _match.setup.rules.quarters_per_game:
		_recap_snap()
		_match.clock.advance(20.0)
		_recap_spot(_match.rules.get_spot_yd() + 1.0, _match.offense_team)
	assert_int(_match.get_phase()).is_equal(Phase.GAME_END)
	var drives := _match.drive_log.drives_snapshot()
	assert_int(drives.size()).is_equal(3)
	assert_int(drives[0]["result"]).is_equal(DriveLog.Result.TOUCHDOWN)
	assert_int(drives.back()["result"]).is_equal(DriveLog.Result.GAME_END)
	assert_int((drives.back()["plays"] as Array).size()).is_equal(2)
	assert_int(_match.drive_log.total_plays()).is_equal(5)
	assert_int(_match.end_screen.model.get_drive_rows().size()).is_equal(3)
	assert_str(_match.end_screen.model.get_drive_rows()[-1]).contains("2 plays")

	_match = _match.rematch()
	assert_int(_match.drive_log.drive_count()).is_equal(0)
	assert_array(Array(_match.end_screen.model.get_drive_rows())).is_empty()


func test_drive_chart_distinguishes_downs_safety_and_a_pick_six() -> void:
	await _make(180.0)
	_match.start()
	for down in _match.setup.rules.downs_per_series:
		_recap_snap()
		_recap_spot(_match.rules.get_spot_yd(), _match.offense_team)
	_recap_snap()
	_recap_spot(-1.0, _match.offense_team)

	_recap_snap()
	var defender: PlayerController = _match.rosters[1 - _match.offense_team][0]
	_match.ball.intercepted.emit(defender.get_catcher())
	_recap_spot(-1.0, 1 - _match.offense_team)
	var drives := _match.drive_log.drives_snapshot()
	assert_int(drives.size()).is_equal(3)
	assert_int(drives[0]["result"]).is_equal(DriveLog.Result.TURNOVER_ON_DOWNS)
	assert_int(drives[1]["result"]).is_equal(DriveLog.Result.SAFETY)
	assert_int(drives[2]["result"]).is_equal(DriveLog.Result.INTERCEPTION)
	assert_array(drives[2]["plays"][0]["flags"]).contains([
		String(DriveLog.FLAG_INTERCEPTION), String(DriveLog.FLAG_TOUCHDOWN),
	])


# --- Pre-snap stances (#525) ---

func _visual_of(body: PlayerController) -> PlayerVisual:
	return body.get_node_or_null("Visual") as PlayerVisual


func test_everyone_takes_their_role_stance_in_pre_snap_and_breaks_on_the_snap() -> void:
	await _make(180.0, 1, 0, true)
	_human_to_pre_snap()
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	for bodies: Dictionary in [_match._off_bodies, _match._def_bodies]:
		assert_bool(bodies.is_empty()).is_false()
		for role: StringName in bodies:
			var visual := _visual_of(bodies[role] as PlayerController)
			assert_object(visual).is_not_null()
			assert_bool(visual._pre_snap).is_true()
			assert_str(String(visual.stance_role)).is_equal(String(role))
	var qb := _visual_of(_match._off_bodies[&"QB"] as PlayerController)
	assert_str(String(qb.stance_tuning.stance_for(qb.stance_role))).is_equal("qb_gun")
	var center := _visual_of(_match._off_bodies[&"C"] as PlayerController)
	assert_str(String(center.stance_tuning.stance_for(center.stance_role))).is_equal("center")
	_press_snap()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	for bodies: Dictionary in [_match._off_bodies, _match._def_bodies]:
		for role: StringName in bodies:
			assert_bool(_visual_of(bodies[role] as PlayerController)._pre_snap).is_false()



# --- Directional fumble wiring (issue #680) ---

## One forced fumble through the wired match tackle node, with the same two
## bodies at the same spots in every match. Returns the launch velocity the
## match gave the loose ball. NOTE: a real 11v11 match cannot be built yet --
## the shipped formations, plays and rosters are 7-player (MatchSetup rejects
## them for an 11-player team), so the team-size half of this guard runs as a
## second 7v7 match until 11v11 data exists. The launch's signature has no
## team-size input (see fumble_launch_test), so this guards the wiring itself:
## the seeds, the snapshot and the forced_fumble -> ball.fumble connection.
func _forced_fumble_velocity() -> Vector3:
	await _make(20.0, 640)
	_match.start()
	assert_bool(_run(5, _phase_is(Phase.PRE_SNAP))).is_true()
	assert_bool(_run(roundi(_match.setup.pre_snap_s / STEP) + 5, _phase_is(Phase.LIVE))).is_true()
	var tackle := _match.tackle
	assert_int(tackle.fumble_scatter_rng.seed).is_equal(640 * 13 + 11)
	tackle.blocking = null  # no blockers near the test bodies
	tackle.tuning = (tackle.tuning as TackleTuning).duplicate() as TackleTuning
	tackle.tuning.wrap_fumble_chance = 1.0
	tackle.tuning.broken_tackle_base = 0.0
	tackle.tuning.stumble_base = 0.0
	tackle.tuning.wrap_base = 1.0
	tackle.tuning.big_hit_base = 0.0
	tackle.tuning.broken_tackle_shift = 0.0
	tackle.tuning.stumble_shift = 0.0
	tackle.tuning.wrap_shift = 0.0
	tackle.tuning.big_hit_shift = 0.0
	tackle.fumble_scatter_rng.seed = 99
	var carrier: PlayerController = _match.rosters[_match.offense_team][0]
	var tackler: PlayerController = _match.rosters[1 - _match.offense_team][0]
	carrier.global_position = Vector3(0.0, 0.0, 10.0)
	_match.ball.give_to(carrier)
	tackler.global_position = Vector3(0.0, 0.0, 8.0)
	carrier.velocity = Vector3.ZERO
	tackler.velocity = Vector3(6.0, 0.0, 0.0)
	var captured: Array = []
	tackle.forced_fumble.connect(func(_c: Node3D, _t: Node3D, v: Vector3) -> void:
		captured.append(v))
	var outcome: int = tackle.attempt_tackle(carrier,
			TackleParticipant.create(95.0, 7.0, 50.0, 50.0, 50.0, 50.0), tackler,
			TackleParticipant.create(95.0, 8.0, 50.0, 50.0, 70.0, 70.0))
	assert_int(outcome).is_equal(Tackle.Outcome.FUMBLE)
	assert_int(captured.size()).is_equal(1)
	# The wired match really handed the loose ball that velocity.
	assert_vector((_match.ball.get_node("Loose") as RigidBody3D).linear_velocity) \
			.is_equal_approx(captured[0], Vector3.ONE * 0.0001)
	return captured[0]


func test_a_forced_fumble_launches_the_same_ball_velocity_for_the_same_seed() -> void:
	var first := await _forced_fumble_velocity()
	var second := await _forced_fumble_velocity()
	assert_vector(second).is_equal(first)
	assert_float(second.y).is_equal_approx(_match.tackle.tuning.fumble_pop_mps, 0.001)
