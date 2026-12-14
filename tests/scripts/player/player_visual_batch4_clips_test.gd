# The batch-4 snap and air clips (issue #739): which one SnapAirClips picks and how
# fast, and PlayerVisual showing it from the body's own movement and signals.
class_name PlayerVisualBatch4ClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_TUNING := preload("res://data/rules/ball_tuning.tres")
const MOVEMENT := preload("res://data/players/movement_tuning.tres")
const WALL := preload("res://data/players/wall_move_tuning.tres")
const FRAME := 1.0 / 60.0


func _body() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _frames(body: PlayerController, count: int) -> void:
	for i in count:
		var visual := _visual(body)
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)


func _step(clips: SnapAirClips, airborne: bool, speed := 0.0, blocked := false,
		kick_off := false) -> void:
	clips.step(FRAME, airborne, blocked, kick_off, 0.0, MOVEMENT.gravity_mps2, 0.5, speed,
			0.45, 0.45, 1.5, 5.8)


func test_the_clips_load_and_the_air_clips_last_one_standing_jump() -> void:
	var visual := _visual(_body())
	for clip: StringName in [SnapAirClips.CENTER_STANCE, SnapAirClips.CENTER_SNAP,
			SnapAirClips.QB_SHOTGUN_STANCE, SnapAirClips.QB_CATCH_SNAP, SnapAirClips.JUMP_AIR,
			SnapAirClips.SWAT_LEAP, SnapAirClips.LAND_RUN, SnapAirClips.LAND_STAND]:
		assert_bool(visual.animation_player.has_animation(clip)).override_failure_message(String(clip)).is_true()
	var airtime := 2.0 * sqrt(2.0 * MOVEMENT.gravity_mps2 * WALL.standing_jump_height_m) / MOVEMENT.gravity_mps2
	for clip: StringName in [SnapAirClips.JUMP_AIR, SnapAirClips.SWAT_LEAP]:
		assert_float(visual.animation_player.get_animation(clip).length) \
				.override_failure_message("%s: rebuild it" % clip).is_equal_approx(airtime, 1.0 / 60.0)


func test_the_snap_takes_the_release_and_the_flight_and_the_catch_meets_it() -> void:
	var near := SnapAirClips.snap_time_s(2.7, BALL_TUNING)
	var far := SnapAirClips.snap_time_s(4.6, BALL_TUNING)
	assert_float(near).is_equal_approx(0.1 + 2.7 / BALL_TUNING.snap_speed_mps, 0.001)
	assert_float(far).is_greater(near)
	assert_float(SnapAirClips.QB_CATCH_S / SnapAirClips.catch_scale(far)).is_equal_approx(far, 0.001)
	assert_float(SnapAirClips.catch_scale(10.0)).is_equal(SnapAirClips.CATCH_MIN_SCALE)
	assert_float(SnapAirClips.catch_scale(0.01)).is_equal(SnapAirClips.CATCH_MAX_SCALE)


func test_air_clips_are_fitted_to_the_time_left_in_the_air() -> void:
	# Up at 4 m/s from the turf under 20 m/s2: 0.4 s.
	assert_float(SnapAirClips.time_to_touchdown(4.0, 20.0, 0.0)).is_equal_approx(0.4, 0.001)
	assert_float(SnapAirClips.air_scale(0.45, 0.9)).is_equal(0.5)
	assert_float(SnapAirClips.air_scale(0.45, 0.1)).is_equal(2.0)


func test_a_jump_shows_jump_air_and_lands_by_speed() -> void:
	for case: Array in [[5.0, SnapAirClips.LAND_RUN], [0.0, SnapAirClips.LAND_STAND]]:
		var clips := SnapAirClips.new()
		clips.jumped()
		_step(clips, true, case[0])
		assert_str(String(clips.air)).is_equal("jump_air")
		_step(clips, false, case[0])
		assert_str(String(clips.air)).is_empty()
		assert_str(String(clips.land)).is_equal(String(case[1]))


func test_a_hurdle_and_a_dive_get_no_air_or_landing_clip() -> void:
	var clips := SnapAirClips.new()
	clips.jumped()
	clips.hurdled()
	_step(clips, true)
	_step(clips, false)
	assert_str(String(clips.air)).is_empty()
	assert_str(String(clips.land)).is_empty()
	clips.swatted()
	_step(clips, true)
	assert_str(String(clips.air)).is_equal("swat_leap")
	_step(clips, true, 0.0, true)
	_step(clips, false)
	assert_str(String(clips.land)).is_empty()


func test_off_the_wall_the_air_clip_starts_at_its_apex_after_the_kick() -> void:
	var clips := SnapAirClips.new()
	clips.off_wall()
	_step(clips, true, 5.0, false, true)
	assert_str(String(clips.air)).is_empty()
	_step(clips, true, 5.0)
	assert_str(String(clips.air)).is_equal("jump_air")
	assert_float(clips.air_entry_s).is_equal_approx(0.45 * SnapAirClips.APEX_SHARE, 0.001)


func test_the_landing_is_shown_until_it_ends_or_the_stick_drops_it() -> void:
	var clips := SnapAirClips.new()
	clips.jumped()
	_step(clips, true)
	_step(clips, false)
	assert_bool(clips.landing_on(0.3, true, 0.6)).is_true()
	clips.land_age_s = 0.2
	assert_bool(clips.landing_on(0.3, false, 0.6)).is_true()
	assert_bool(clips.landing_on(0.3, true, 0.6)).is_false()
	assert_str(String(clips.land)).is_empty()


func test_a_center_snaps_from_his_stance() -> void:
	var body := _body()
	var visual := _visual(body)
	visual.set_pre_snap(true, &"C")
	_frames(body, 30)
	assert_str(String(visual.stance_kind())).is_equal("center")
	assert_bool(visual.is_stance_clip_on()).is_true()
	visual.set_pre_snap(false)
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())).is_equal("center_snap")
	assert_bool(visual.is_stance_clip_on()).is_false()
	_frames(body, 30)
	assert_str(String(visual.active_move_clip())).is_not_equal("center_snap")


func test_a_qb_waits_in_the_shotgun() -> void:
	var body := _body()
	var visual := _visual(body)
	visual.set_pre_snap(true, &"QB")
	_frames(body, 30)
	assert_str(String(visual.stance_kind())).is_equal("qb_gun")
	assert_bool(visual.is_stance_clip_on()).is_true()


func test_a_jumping_body_plays_the_air_clip_then_the_landing() -> void:
	var body := _body()
	var visual := _visual(body)
	_frames(body, 2)
	body.wall_moves.state = WallMoves.State.AIRBORNE
	body.jumped.emit()
	_frames(body, 3)
	assert_str(String(visual.active_move_clip())).is_equal("jump_air")
	body.wall_moves.state = WallMoves.State.NONE
	_frames(body, 3)
	assert_str(String(visual.active_move_clip())).is_equal("land_stand")


func test_the_snap_is_drawn_from_the_turf_to_the_qb_and_changes_nothing_else() -> void:
	var events: Node = auto_free(preload("res://scripts/autoload/events.gd").new())
	var ball := auto_free((load("res://scenes/match/ball.tscn") as PackedScene).instantiate()) as Ball
	ball.events = events
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)
	var center := _body()
	var qb := _body()
	center.global_position = Vector3.ZERO
	qb.global_position = Vector3(0.0, 0.0, -4.0)
	events.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	ball.give_to(qb)
	var mesh := ball._mesh
	ball.ready_snap(center)
	assert_bool(ball.is_snap_drawn()).is_true()
	assert_object(ball.holder).is_equal(qb)
	assert_float(mesh.global_position.distance_to(
			center.global_transform * ball.tuning.snap_ball_local_m)).is_less(0.01)
	assert_float(ball.snap_arrival_s()).is_equal_approx(SnapAirClips.snap_time_s(4.0, ball.tuning), 0.001)
	events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	# The drop-back does not move the arrival: the catch and the toss timer keep to it.
	var arrival := ball.snap_arrival_s()
	qb.global_position = Vector3(0.0, 0.0, -7.0)
	assert_float(ball.snap_arrival_s()).is_equal_approx(arrival, 0.001)
	qb.global_position = Vector3(0.0, 0.0, -4.0)
	for i in 12:
		ball.advance(FRAME)
	# Mid-flight: off the turf, between the two.
	assert_float(mesh.global_position.z).is_between(-4.0, -0.6)
	for i in 30:
		ball.advance(FRAME)
	assert_bool(ball.is_snap_drawn()).is_false()
	assert_float(mesh.global_position.distance_to(qb.global_position)).is_less(2.0)
	assert_object(ball.holder).is_equal(qb)
