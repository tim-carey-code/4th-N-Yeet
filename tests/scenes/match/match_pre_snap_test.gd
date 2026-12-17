# Match-level tests for pre-snap audibles, flip play and the defender line of
# scrimmage clamp (issue #165). Stepped by hand (auto_run = false) on a test
# Events bus, with the HUD so the picker and audible strip exist.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _match: Match


func before() -> void:
	TranslationServer.set_locale("en")


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	for action: StringName in [&"snap", &"flip_play", &"audible", &"move_up", &"move_down"]:
		if InputMap.has_action(action):
			Input.action_release(action)
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make(human_team: int) -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = true
	_match.human_team = human_team
	_match.quarter_length_override_sec = 60.0
	_match.seed_value = 1
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func _run(frames: int, until: Callable) -> bool:
	for i in frames:
		if until.call():
			return true
		_match.step(STEP)
	return until.call()


## Starts the game, picks the idx-th play shown and steps to PRE_SNAP.
func _to_pre_snap(pick := 2) -> void:
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	_match.picker.select_index(pick)
	assert_bool(_run(300, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)).is_true()
	_match.step(STEP)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	_match.step(STEP)
	Input.action_release(action)
	_match.step(STEP)


## World x of each body of a team, by role.
func _xs(bodies: Dictionary) -> Dictionary:
	var out := {}
	for role: StringName in bodies:
		out[role] = (bodies[role] as Node3D).global_position.x
	return out


func _assert_mirrored(before: Dictionary, after: Dictionary) -> void:
	assert_int(after.size()).is_equal(before.size())
	for role: StringName in before:
		assert_float(after[role]).is_equal_approx(-float(before[role]), 0.01)


func _assert_lined_up_on(play: Play, bodies: Dictionary, team_dir: int) -> void:
	for slot: FormationSlot in play.formation.slots:
		var want := LiveBallPort.yd_to_world(
				Formation.to_field(slot.offset_yd, _match.los_field_yd, team_dir, 0.0), _match.setup.arena)
		var at := (bodies[slot.role] as Node3D).global_position
		assert_float(at.x).is_equal_approx(want.x, 0.01)
		assert_float(at.z).is_equal_approx(want.z, 0.01)


# --- Flip ---

func test_the_flip_button_mirrors_the_human_offense_and_flips_back() -> void:
	await _make(0)
	_to_pre_snap()
	var called := _match.offense_play
	var before := _xs(_match._off_bodies)
	_tap(&"flip_play")
	assert_bool(_match.human_flipped).is_true()
	assert_str(_match.audible_strip.get_callout()).contains(called.display_name)
	assert_bool(PreSnapAudibles.same_play(_match.offense_play, called)).is_true()
	assert_object(_match.offense_play).is_not_same(called)
	assert_bool(_run(300, func() -> bool: return not _match.is_pre_snap_shifting())).is_true()
	_assert_mirrored(before, _xs(_match._off_bodies))
	# Both drivers were re-prepared on the flipped play.
	assert_object(_match.offense_drivers[0].play).is_same(_match.offense_play)
	assert_object(_match.offense_drivers[0].coordinator).is_not_null()
	assert_object(_match.defense_drivers[1].offense_play).is_same(_match.offense_play)
	assert_object(_match.defense_drivers[1].coordinator).is_not_null()
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	_tap(&"flip_play")
	assert_bool(_match.human_flipped).is_false()
	assert_bool(_run(300, func() -> bool: return not _match.is_pre_snap_shifting())).is_true()
	_assert_mirrored(before, _assert_identity(_xs(_match._off_bodies)))


func _assert_identity(xs: Dictionary) -> Dictionary:
	# Flipping twice: every x is back where it started, i.e. the mirror of the mirror.
	var out := {}
	for role: StringName in xs:
		out[role] = -float(xs[role])
	return out


func test_the_flip_button_mirrors_a_human_defense() -> void:
	await _make(1)
	_to_pre_snap(1)
	var before := _xs(_match._def_bodies)
	_tap(&"flip_play")
	assert_bool(_match.human_flipped).is_true()
	assert_bool(_run(300, func() -> bool: return not _match.is_pre_snap_shifting())).is_true()
	_assert_mirrored(before, _xs(_match._def_bodies))
	assert_object(_match.defense_drivers[1].play).is_same(_match.defense_play)
	assert_object(_match.defense_drivers[1].coordinator).is_not_null()
	# Defenders face the offense (-attack dir), matching how they were lined up.
	var def_facing := 0.0 if _match.attack_dir_of(_match.offense_team) == -1 else PI
	for role: StringName in _match._def_bodies:
		assert_float(absf(angle_difference((_match._def_bodies[role] as Node3D).rotation.y, def_facing))).is_less(0.01)


func test_flip_and_audible_do_nothing_outside_pre_snap_or_for_a_cpu_game() -> void:
	await _make(0)
	_match.start()
	_run(5, func() -> bool: return _match.picker.visible)
	assert_int(_match.get_phase()).is_equal(Phase.PLAY_CALL)
	assert_bool(_match.flip_human_play()).is_false()
	assert_bool(_match.open_audibles()).is_false()


func test_the_snap_ends_the_flip_window() -> void:
	await _make(0)
	_to_pre_snap()
	for i in 90:
		_match.step(STEP)
	_tap(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	assert_bool(_match.flip_human_play()).is_false()
	assert_bool(_match.human_flipped).is_false()


# --- Audibles ---

func test_the_audible_button_opens_the_strip_and_a_pick_swaps_the_offense_play() -> void:
	await _make(0)
	_to_pre_snap()
	var called := _match.offense_play
	_tap(&"audible")
	assert_bool(_match.is_audible_open()).is_true()
	var offered := _match.audible_strip.get_plays()
	assert_int(offered.size()).is_between(1, 4)
	for p: Play in offered:
		assert_bool(p.is_offense()).is_true()
		assert_bool(PreSnapAudibles.same_play(p, called)).is_false()
	# The snap button is the strip's confirm: no snap while it is up.
	for i in 90:
		_match.step(STEP)
	_tap(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	var pick: Play = _match.audible_strip.choose(0)
	assert_bool(_match.is_audible_open()).is_false()
	assert_object(_match.offense_play).is_same(pick)
	assert_bool(_match.human_audibled).is_true()
	_assert_lined_up_on(pick, _match._off_bodies, 1)
	assert_object(_match.offense_drivers[0].play).is_same(pick)
	assert_object(_match.offense_drivers[0].coordinator).is_not_null()
	assert_object(_match.defense_drivers[1].offense_play).is_same(pick)
	assert_str(_match.audible_strip.get_callout()).contains(pick.display_name)
	# Then the snap button snaps.
	_tap(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)


func test_a_snap_press_that_picks_the_audible_does_not_also_snap() -> void:
	await _make(0)
	_to_pre_snap()
	for i in 90:
		_match.step(STEP)
	assert_bool(_match.open_audibles()).is_true()
	Input.action_press(&"snap")
	_match.audible_strip.choose(1)
	_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	Input.action_release(&"snap")
	_match.step(STEP)
	_tap(&"snap")
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)


func test_an_audible_swaps_a_human_defense_and_the_offense_ai_still_reads_it() -> void:
	await _make(1)
	_to_pre_snap(1)
	var called := _match.defense_play
	assert_bool(_match.open_audibles()).is_true()
	var offered := _match.audible_strip.get_plays()
	for p: Play in offered:
		assert_bool(p.is_offense()).is_false()
		assert_bool(PreSnapAudibles.same_play(p, called)).is_false()
	var pick: Play = _match.audible_strip.choose(offered.size() - 1)
	assert_object(_match.defense_play).is_same(pick)
	_assert_lined_up_on(pick, _match._def_bodies, -1)
	assert_object(_match.defense_drivers[1].play).is_same(pick)
	assert_object(_match.defense_drivers[1].coordinator).is_not_null()
	# The CPU offense still snaps by itself and the play runs.
	assert_bool(_run(300, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()


func test_the_audible_button_again_closes_the_strip_without_a_change() -> void:
	await _make(0)
	_to_pre_snap()
	var called := _match.offense_play
	_tap(&"audible")
	assert_bool(_match.is_audible_open()).is_true()
	_tap(&"audible")
	assert_bool(_match.is_audible_open()).is_false()
	assert_object(_match.offense_play).is_same(called)
	assert_bool(_match.human_audibled).is_false()


func test_a_flipped_play_audibled_starts_unflipped() -> void:
	await _make(0)
	_to_pre_snap()
	_tap(&"flip_play")
	assert_bool(_match.human_flipped).is_true()
	_match.open_audibles()
	var pick: Play = _match.audible_strip.choose(0)
	assert_bool(_match.human_flipped).is_false()
	_assert_lined_up_on(pick, _match._off_bodies, 1)


func test_on_a_run_try_the_strip_offers_no_pass_play() -> void:
	await _make(0)
	_to_pre_snap()
	# The try state as _finish_calls leaves it for a run try.
	_match._is_try = true
	_match.ball.forward_passes_disabled = true
	assert_bool(_match.open_audibles()).is_true()
	for p: Play in _match.audible_strip.get_plays():
		assert_bool(p.category in Play.PASS_CATEGORIES).is_false()
	_match.audible_strip.close()
	_match.ball.forward_passes_disabled = false
	assert_bool(_match.open_audibles()).is_true()
	for p: Play in _match.audible_strip.get_plays():
		assert_bool(p.category in Play.PASS_CATEGORIES).is_true()


func test_the_play_clock_snap_closes_an_open_strip_cleanly() -> void:
	await _make(0)
	_to_pre_snap()
	var called := _match.offense_play
	assert_bool(_match.open_audibles()).is_true()
	_match.clock.advance(_match.clock.get_play_clock_sec() + 0.1)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	assert_bool(_match.is_audible_open()).is_false()
	assert_str(_match.audible_strip.get_hint()).is_empty()
	assert_object(_match.offense_play).is_same(called)
	# A late pick from a stale strip changes nothing.
	assert_object(_match.audible_strip.choose(0)).is_null()
	assert_bool(_match.audible_to(_match.setup.offense_playbook[0])).is_false()


func test_pause_closes_the_strip_and_a_held_button_does_nothing_on_resume() -> void:
	await _make(0)
	_to_pre_snap()
	assert_bool(_match.open_audibles()).is_true()
	assert_bool(_match.pause_game()).is_true()
	assert_bool(_match.is_audible_open()).is_false()
	assert_bool(_match.flip_human_play()).is_false()
	Input.action_press(&"audible")
	Input.action_press(&"flip_play")
	_match.resume_game()
	_match.step(STEP)
	assert_bool(_match.is_audible_open()).is_false()
	assert_bool(_match.human_flipped).is_false()
	Input.action_release(&"audible")
	Input.action_release(&"flip_play")
	_match.step(STEP)
	_tap(&"audible")
	assert_bool(_match.is_audible_open()).is_true()


func test_the_hint_shows_while_lined_up() -> void:
	await _make(0)
	_to_pre_snap()
	var hint := _match.audible_strip.get_hint()
	assert_str(hint).contains("AUDIBLE")
	assert_str(hint).contains("FLIP")


func test_a_new_play_call_clears_the_flip() -> void:
	await _make(0)
	_to_pre_snap()
	_tap(&"flip_play")
	for i in 90:
		_match.step(STEP)
	_tap(&"snap")
	assert_bool(_run(1500, func() -> bool: return _match.get_phase() == Phase.PLAY_CALL)).is_true()
	assert_bool(_match.human_flipped).is_false()


# --- Line of scrimmage clamp ---

func _defense_side_yd(body: Node3D) -> float:
	# Yards past the line of scrimmage toward the defense's side (team 0 attacks +1).
	var y := LiveBallPort.world_to_yd(body.global_position, _match.setup.arena).y
	return (y - _match.los_field_yd) * Match.attack_dir_of(_match.offense_team)


func test_a_defender_pushed_onto_the_offense_is_held_behind_the_line_before_the_snap() -> void:
	await _make(1)
	_to_pre_snap(1)
	var gap := _match.pre_snap_tuning.los_gap_yd
	var body: PlayerController = _match.rosters[1][0]
	var at := LiveBallPort.world_to_yd(body.global_position, _match.setup.arena)
	# Walk him onto the QB, 3 yards into the backfield.
	var qb_spot := Vector2(at.x, _match.los_field_yd - 3.0 * Match.attack_dir_of(_match.offense_team))
	body.global_position = LiveBallPort.yd_to_world(qb_spot, _match.setup.arena) + Vector3(0.0, body.global_position.y, 0.0)
	body.velocity = Vector3(0.0, 0.0, -5.0)
	_match.step(STEP)
	assert_float(_defense_side_yd(body)).is_greater_equal(gap - 0.01)
	assert_float(body.velocity.z).is_greater_equal(0.0)
	# Every defender, whatever the formation, stays on his side.
	for d: PlayerController in _match.rosters[1]:
		assert_float(_defense_side_yd(d)).is_greater_equal(gap - 0.01)


func test_a_human_defender_running_at_the_line_cannot_cross_it_pre_snap() -> void:
	await _make(1)
	_to_pre_snap(1)
	var gap := _match.pre_snap_tuning.los_gap_yd
	var human: Array = (_match.rosters[1] as Array).filter(
			func(b: PlayerController) -> bool: return b.human_controlled)
	assert_int(human.size()).is_equal(1)
	# Take a defender lined up off the ball, so he has room to run at it.
	for i in (_match.rosters[1] as Array).size():
		if _defense_side_yd(_match.human_control.current) > 3.0:
			break
		_match.human_control.cycle(_match.rosters[1])
		_match.step(STEP)
	var body: PlayerController = _match.human_control.current
	assert_bool(body.human_controlled).is_true()
	# Shift him up to 2.5 yd off the ball first, so he reaches the line before
	# the CPU offense snaps.
	var at := LiveBallPort.world_to_yd(body.global_position, _match.setup.arena)
	var near := Vector2(at.x, _match.los_field_yd + 2.5 * Match.attack_dir_of(_match.offense_team))
	body.global_position = LiveBallPort.yd_to_world(near, _match.setup.arena) + Vector3(0.0, body.global_position.y, 0.0)
	var start := _defense_side_yd(body)
	# The stick held toward the offense (camera relative) until the CPU snaps.
	var dir := Match.attack_dir_of(_match.offense_team)
	var action := &"move_up" if body.stick_to_world(Vector2(0.0, -1.0)).z * dir < 0.0 else &"move_down"
	var closest := start
	Input.action_press(action)
	for i in 120:
		_match.step(STEP)
		if _match.get_phase() != Phase.PRE_SNAP:
			break
		closest = minf(closest, _defense_side_yd(body))
		assert_float(_defense_side_yd(body)).is_greater_equal(gap - 0.01)
	Input.action_release(action)
	# He really did run at the line and was stopped there.
	assert_float(closest).is_less(start)
	assert_float(closest).is_equal_approx(gap, 0.05)


func test_the_clamp_lets_go_at_the_snap() -> void:
	await _make(1)
	_to_pre_snap(1)
	assert_bool(_run(300, func() -> bool: return _match.get_phase() == Phase.LIVE)).is_true()
	var body: PlayerController = _match.rosters[1][0]
	var at := LiveBallPort.world_to_yd(body.global_position, _match.setup.arena)
	var past := Vector2(at.x, _match.los_field_yd - 2.0 * Match.attack_dir_of(_match.offense_team))
	body.global_position = LiveBallPort.yd_to_world(past, _match.setup.arena) + Vector3(0.0, body.global_position.y, 0.0)
	_match.step(STEP)
	assert_float(_defense_side_yd(body)).is_less(0.0)


# --- Both lines clamped (issue #235) ---

func _offense_side_yd(body: Node3D) -> float:
	# Yards short of the line of scrimmage on the offense's side (positive = behind it).
	var y := LiveBallPort.world_to_yd(body.global_position, _match.setup.arena).y
	return (_match.los_field_yd - y) * Match.attack_dir_of(_match.offense_team)


func _place(body: PlayerController, past_los_yd: float) -> void:
	# past_los_yd: yards past the line toward the defense's side.
	var at := LiveBallPort.world_to_yd(body.global_position, _match.setup.arena)
	var spot := Vector2(at.x, _match.los_field_yd + past_los_yd * Match.attack_dir_of(_match.offense_team))
	body.global_position = LiveBallPort.yd_to_world(spot, _match.setup.arena) + Vector3(0.0, body.global_position.y, 0.0)


func test_an_offensive_player_cannot_cross_the_line_before_the_snap() -> void:
	await _make(0)
	_to_pre_snap(2)
	var dir := Match.attack_dir_of(_match.offense_team)
	var body: PlayerController = _match.rosters[_match.offense_team][0]
	_place(body, 4.0)
	body.velocity = Vector3(0.0, 0.0, 6.0 * dir)
	_match.step(STEP)
	assert_float(_offense_side_yd(body)).is_greater_equal(-0.01)
	assert_float(body.velocity.z * dir).is_less_equal(0.0)
	for o: PlayerController in _match.rosters[_match.offense_team]:
		assert_float(_offense_side_yd(o)).is_greater_equal(-0.01)


func test_both_lines_are_clamped_in_both_attack_directions() -> void:
	await _make(1)
	_to_pre_snap(1)
	var gap := _match.pre_snap_tuning.los_gap_yd
	for team in [0, 1]:
		# Force who is on offense, so both attack directions run.
		_match.offense_team = team
		var dir := Match.attack_dir_of(team)
		var off: PlayerController = _match.rosters[team][0]
		var def: PlayerController = _match.rosters[1 - team][0]
		_place(off, 5.0)
		_place(def, -5.0)
		off.velocity = Vector3(0.0, 0.0, 8.0 * dir)
		def.velocity = Vector3(0.0, 0.0, -8.0 * dir)
		_match.step(STEP)
		assert_float(_offense_side_yd(off)).is_greater_equal(-0.01)
		assert_float(_defense_side_yd(def)).is_greater_equal(gap - 0.01)
		assert_float(off.velocity.z * dir).is_less_equal(0.0)
		assert_float(def.velocity.z * dir).is_greater_equal(0.0)


func test_the_clamp_also_holds_during_the_play_call() -> void:
	await _make(1)
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.get_phase() == Phase.PLAY_CALL)).is_true()
	var off: PlayerController = _match.rosters[_match.offense_team][0]
	_place(off, 4.0)
	_match.step(STEP)
	assert_float(_offense_side_yd(off)).is_greater_equal(-0.01)


func test_flip_twice_then_clock_snap_mid_shift_settles_everyone() -> void:
	await _make(0)
	_to_pre_snap()
	var before := _xs(_match._off_bodies)
	_tap(&"flip_play")
	_tap(&"flip_play")
	_tap(&"flip_play")
	assert_bool(_match.is_pre_snap_shifting()).is_true()
	# The play clock snaps the ball while the shift is still under way.
	_match.state_machine.snap_ball()
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	assert_bool(_match.is_pre_snap_shifting()).is_false()
	_assert_mirrored(before, _xs(_match._off_bodies))


func test_deep_defense_lineup_near_goal_line_clamps_inside_arena_and_floor() -> void:
	await _make(-1)
	var deep_def: Play = load("res://data/plays/defense/cover_3.tres")
	_match.offense_team = 0
	_match.los_field_yd = _match.setup.arena.field_length_yd - 2.0
	var dir := Match.attack_dir_of(0)
	var bodies := _match._line_up(1, deep_def, -dir)
	var half_w := _match.setup.arena.total_width_m() * 0.5
	var half_l := _match.setup.arena.total_length_m() * 0.5
	for role: StringName in bodies:
		var body: PlayerController = bodies[role]
		assert_float(absf(body.global_position.x)).is_less_equal(half_w - Match.LINEUP_WALL_MARGIN_M + 0.001)
		assert_float(absf(body.global_position.z)).is_less_equal(half_l - Match.LINEUP_WALL_MARGIN_M + 0.001)
		assert_float(body.global_position.y).is_equal_approx(0.0, 0.001)
	for i in 30:
		for body: PlayerController in _match.rosters[1]:
			body.physics_step(STEP)
			assert_float(body.global_position.y).is_greater_equal(-0.05)
