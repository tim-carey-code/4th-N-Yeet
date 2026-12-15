# Batch 10 ball play clips (issue #755): the picks, the recovery state, and the
# player visual showing them when the Ball calls it.
class_name BallPlayClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const STRIDE := preload("res://data/players/catch_stride_tuning.tres")
const TUNING := preload("res://data/players/ball_play_tuning.tres")
const BALL_TUNING := preload("res://data/rules/ball_tuning.tres")
const DT := 1.0 / 60.0
const PLAIN := &"catch_hands"


func _body() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _ball() -> Ball:
	var ball := auto_free(BALL_SCENE.instantiate()) as Ball
	ball.set_physics_process(false)
	ball.set_process(false)
	add_child(ball)
	return ball


func test_a_ball_along_the_run_is_taken_over_the_shoulder() -> void:
	var run := Vector3(0.0, 0.0, 6.0)
	assert_str(String(BallPlayClips.catch_clip_for(PLAIN, 3.0, run, Vector3(0.0, -1.0, 1.0), STRIDE, TUNING))) \
			.is_equal("catch_over_shoulder")


func test_a_high_ball_is_taken_high_and_the_rest_with_the_hands() -> void:
	var back := Vector3(0.0, -1.0, -1.0)
	var run := Vector3(0.0, 0.0, 6.0)
	assert_str(String(BallPlayClips.catch_clip_for(PLAIN, TUNING.high_catch_height_m, run, back, STRIDE, TUNING))) \
			.is_equal("catch_high")
	assert_str(String(BallPlayClips.catch_clip_for(PLAIN, 1.6, Vector3.ZERO, back, STRIDE, TUNING))) \
			.is_equal("catch_hands")


func test_a_recovery_is_scooped_on_the_run_and_fallen_on_when_slow() -> void:
	assert_str(String(BallPlayClips.recover_clip_for(5.0, TUNING))).is_equal("recover_scoop")
	assert_str(String(BallPlayClips.recover_clip_for(0.5, TUNING))).is_equal("recover_fall_on")
	var clips := BallPlayClips.new()
	clips.start_recovery(BallPlayClips.RECOVER_FALL_ON, 0.8, 0.4)
	assert_bool(clips.is_ball_on_turf()).is_true()
	clips.step(BallPlayClips.FALL_ON_GRAB_S + 0.01, 0.0, false, TUNING)
	assert_bool(clips.is_ball_on_turf()).is_false()
	clips.step(0.5, 0.0, false, TUNING)
	assert_str(String(clips.active_clip())).is_equal("get_up_prone")
	clips.step(0.4, 0.0, false, TUNING)
	assert_str(String(clips.active_clip())).is_empty()


func test_running_off_or_a_tackle_ends_the_recovery() -> void:
	var clips := BallPlayClips.new()
	clips.start_recovery(BallPlayClips.RECOVER_FALL_ON, 0.8, 0.4)
	clips.step(DT, TUNING.recover_cancel_speed_mps + 1.0, false, TUNING)
	assert_str(String(clips.active_clip())).is_empty()
	clips.start_recovery(BallPlayClips.RECOVER_SCOOP, 0.4, 0.4)
	clips.step(DT, 6.0, true, TUNING)
	assert_str(String(clips.active_clip())).is_empty()


func test_the_eight_clips_load() -> void:
	var v := _visual(_body())
	for clip: StringName in [BallPlayClips.QB_HANDOFF, BallPlayClips.RB_TAKE_HANDOFF, BallPlayClips.QB_PUMP_FAKE,
			BallPlayClips.CATCH_OVER_SHOULDER, BallPlayClips.CATCH_HIGH, BallPlayClips.DROP_REACT,
			BallPlayClips.RECOVER_SCOOP, BallPlayClips.RECOVER_FALL_ON]:
		assert_bool(v.animation_player.has_animation(clip)).override_failure_message(String(clip)).is_true()
	assert_float(v.animation_player.get_animation(BallPlayClips.QB_PUMP_FAKE).length) \
			.override_failure_message("rebuild qb_pump_fake") \
			.is_equal_approx(BALL_TUNING.pump_fake_s, 1.0 / 30.0)


func test_a_handoff_moves_possession_at_once_and_both_bodies_show_it() -> void:
	var qb := _body()
	var back := _body()
	back.position = Vector3(1.0, 0.0, 0.0)
	var ball := _ball()
	ball.give_to(qb)
	ball.hand_off(back)
	assert_object(ball.holder).is_same(back)
	assert_str(String(_visual(qb).upper_body.active_clip())).is_equal("qb_handoff")
	assert_str(String(_visual(back).upper_body.active_clip())).is_equal("rb_take_handoff")


func test_a_recovery_keeps_the_ball_on_the_turf_until_the_grab() -> void:
	var body := _body()
	var v := _visual(body)
	assert_bool(v.play_recovery()).is_true()
	assert_bool(v.is_ball_on_turf()).is_true()
	v._physics_process(DT)
	assert_str(String(v._move_clip)).is_equal("recover_fall_on")
	assert_bool(v.is_ball_in_palms()).is_true()


func test_losing_the_ball_ends_the_recovery() -> void:
	var body := _body()
	var v := _visual(body)
	var ball := _ball()
	ball.give_to(body)
	v.set_held_ball(ball)
	assert_bool(v.play_recovery()).is_true()
	ball.state = Ball.State.LOOSE
	v._physics_process(DT)
	assert_str(String(v.ball_play.active_clip())).is_empty()


func test_a_drop_reaction_needs_a_catch_attempt_and_a_ball_at_the_hands() -> void:
	var v := _visual(_body())
	v.play_drop_react(Vector3.ZERO, BALL_TUNING.catch_radius_m)
	assert_bool(v.upper_body.is_playing()).is_false()
	v.try_start_catch_hands(0.1, 0.5)
	v.play_drop_react(Vector3(10.0, 0.0, 0.0), BALL_TUNING.catch_radius_m)
	assert_str(String(v.upper_body.active_clip())).is_equal("catch_hands")
	v.play_drop_react(Vector3(0.2, 1.4, 0.0), BALL_TUNING.catch_radius_m)
	assert_str(String(v.upper_body.active_clip())).is_equal("drop_react")
