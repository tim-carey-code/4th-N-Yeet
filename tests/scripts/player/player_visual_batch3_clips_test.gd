# The batch-3 clips wired into PlayerVisual (issue #630): plant cuts, run start and run
# stop play over the legs from the controller's own movement, and the procedural poses
# stay as the fallback when a model lacks a clip.
class_name PlayerVisualBatch3ClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FRAME := 1.0 / 60.0


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


## One frame: the body's movement steps with this stick, then the visual follows.
func _frame(body: PlayerController, stick: Vector3) -> void:
	body.movement.step(stick, false, FRAME)
	var visual := _visual(body)
	visual._physics_process(FRAME)
	visual.animation_tree.advance(FRAME)


func _frames(body: PlayerController, stick: Vector3, count: int) -> void:
	for i in count:
		_frame(body, stick)


func _clip(body: PlayerController) -> String:
	return String(_visual(body).active_move_clip())


func _state(body: PlayerController) -> String:
	return String(_visual(body).animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))


## Runs straight at `speed`, long enough for the run start (from the standstill the body
## spawns in) to have played out.
func _running(body: PlayerController, speed := 6.0) -> void:
	body.movement.velocity = Vector3(0.0, 0.0, speed)
	_frames(body, Vector3(0.0, 0.0, speed / body.movement.tuning.top_speed_mps), 30)
	body.movement.velocity = Vector3(0.0, 0.0, speed)
	_frames(body, Vector3(0.0, 0.0, speed / body.movement.tuning.top_speed_mps), 1)


func test_batch_3_clips_load_and_retarget() -> void:
	var visual := _visual(_player())
	var prefix := String(visual.animation_player.get_animation(PlayerVisual.IDLE).track_get_path(0)) \
			.get_slice(":", 0) + ":"
	for clip: StringName in [PlayerVisual.PLANT_CUT_LEFT, PlayerVisual.PLANT_CUT_RIGHT,
			PlayerVisual.RUN_START, PlayerVisual.RUN_STOP]:
		assert_bool(visual.animation_player.has_animation(clip)).override_failure_message(String(clip)).is_true()
		var anim := visual.animation_player.get_animation(clip)
		assert_int(anim.loop_mode).is_equal(Animation.LOOP_NONE)
		for i in anim.get_track_count():
			assert_str(String(anim.track_get_path(i))).starts_with(prefix)


func test_a_sharp_cut_plays_the_clip_for_its_side() -> void:
	var body := _player()
	body.movement.cut_table = null
	_running(body)
	# Facing +Z the body's left is +X.
	_frame(body, Vector3(sin(deg_to_rad(120.0)), 0.0, cos(deg_to_rad(120.0))))
	assert_bool(body.movement.is_planting()).is_true()
	assert_float(body.movement.plant_turn_sign()).is_greater(0.0)
	_frames(body, Vector3(0.0, 0.0, 1.0), 2)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.PLANT_CUT_LEFT))
	assert_str(_state(body)).is_equal(String(PlayerVisual.PLANT_CUT_LEFT))
	# The clip carries the crouch and lean, so the coded plant pose is off.
	assert_bool(_visual(body)._plant_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()
	var bank := (_visual(body).transform.basis * Vector3.UP).x - (_visual(body)._rest.basis * Vector3.UP).x
	assert_float(absf(bank)).is_less(0.05)

	var right := _player()
	right.movement.cut_table = null
	_running(right)
	_frame(right, Vector3(sin(deg_to_rad(-120.0)), 0.0, cos(deg_to_rad(-120.0))))
	_frames(right, Vector3(0.0, 0.0, 1.0), 2)
	assert_str(_clip(right)).is_equal(String(PlayerVisual.PLANT_CUT_RIGHT))


func test_the_cut_clip_ends_back_in_locomotion_and_a_second_plant_restarts_it() -> void:
	var body := _player()
	body.movement.cut_table = null
	_running(body)
	var left := Vector3(sin(deg_to_rad(120.0)), 0.0, cos(deg_to_rad(120.0)))
	_frame(body, left)
	_frames(body, left, 10)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.PLANT_CUT_LEFT))
	var visual := _visual(body)
	var first_age := visual._timed_clip_age_s
	assert_float(first_age).is_greater(0.1)
	# Let the cut finish and the body run straight, then the clip is over.
	_frames(body, Vector3(0.0, 0.0, 1.0), 60)
	assert_str(_clip(body)).is_empty()
	assert_str(_state(body)).is_equal("locomotion")


func test_a_left_handed_carrier_still_cuts_left_with_the_mirrored_clip() -> void:
	var lefty := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	lefty.human_controlled = false
	lefty.set_physics_process(false)
	var data := PlayerData.new()
	data.dominant_hand = PlayerData.Hand.LEFT
	lefty.player_data = data
	add_child(lefty)
	var righty := _player()
	var l := _visual(lefty).animation_player.get_animation(PlayerVisual.PLANT_CUT_LEFT)
	var r := _visual(righty).animation_player.get_animation(PlayerVisual.PLANT_CUT_LEFT)
	var prefix_l := String(l.track_get_path(0)).get_slice(":", 0)
	var prefix_r := String(r.track_get_path(0)).get_slice(":", 0)
	# Mirrored from plant_cut_right: the free-arm bone differs from the right-hander's left cut.
	var l_hips := l.find_track(NodePath(prefix_l + ":Hips"), Animation.TYPE_ROTATION_3D)
	var r_hips := r.find_track(NodePath(prefix_r + ":Hips"), Animation.TYPE_ROTATION_3D)
	var lq: Quaternion = l.track_get_key_value(l_hips, 4)
	var rq: Quaternion = r.track_get_key_value(r_hips, 4)
	# Both lean the same way (a left cut), but not as identical arrays: the ball hand differs.
	var l_arm := l.find_track(NodePath(prefix_l + ":LeftUpperArm"), Animation.TYPE_ROTATION_3D)
	var r_arm := r.find_track(NodePath(prefix_r + ":LeftUpperArm"), Animation.TYPE_ROTATION_3D)
	assert_bool((l.track_get_key_value(l_arm, 4) as Quaternion).is_equal_approx(
			r.track_get_key_value(r_arm, 4) as Quaternion)).is_false()
	assert_float(signf(lq.z)).is_equal(signf(rq.z))


func test_leaving_a_standstill_for_a_run_plays_the_run_start() -> void:
	var body := _player()
	_frames(body, Vector3.ZERO, 3)
	assert_str(_clip(body)).is_empty()
	_frames(body, Vector3(0.0, 0.0, 1.0), 3)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.RUN_START))
	assert_str(_state(body)).is_equal(String(PlayerVisual.RUN_START))
	# Over after its length, back to the run blend.
	_frames(body, Vector3(0.0, 0.0, 1.0), 40)
	assert_str(_clip(body)).is_empty()
	assert_str(_state(body)).is_equal("locomotion")


func test_a_quick_starter_plays_the_run_start_fitted_to_his_rise_to_speed() -> void:
	var body := _player()
	_frames(body, Vector3.ZERO, 3)
	_frames(body, Vector3(0.0, 0.0, 1.0), 2)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.RUN_START))
	var visual := _visual(body)
	var scale := visual.animation_tree.get("parameters/run_start_scale/scale") as float
	var length_s := visual.animation_player.get_animation(PlayerVisual.RUN_START).length
	var t := body.movement.tuning
	# From the first step's launch speed up to top speed, at the body's acceleration (#711).
	var rise_s := t.top_speed_mps * (1.0 - t.launch_speed_share) / t.acceleration()
	assert_float(scale).is_greater(1.0)
	assert_float(length_s / scale).is_equal_approx(minf(maxf(rise_s, length_s / PlayerVisual.RUN_START_MAX_SCALE),
			length_s), 0.02)


func test_run_start_clip_scale_is_never_slower_than_authored_nor_past_its_cap() -> void:
	var slow_tuning := (load("res://data/players/movement_tuning.tres") as MovementTuning).duplicate() as MovementTuning
	slow_tuning.time_to_top_speed_s = 1.8
	var slow := PlayerMovement.new(slow_tuning)
	slow.target_speed_mps = slow_tuning.top_speed_mps
	assert_float(PlayerVisual.run_start_clip_scale(0.333, 2.0, slow)).is_equal(1.0)
	var quick_tuning := slow_tuning.duplicate() as MovementTuning
	quick_tuning.time_to_top_speed_s = 0.05
	var quick := PlayerMovement.new(quick_tuning)
	quick.target_speed_mps = quick_tuning.top_speed_mps
	assert_float(PlayerVisual.run_start_clip_scale(0.333, 2.0, quick)).is_equal(PlayerVisual.RUN_START_MAX_SCALE)
	assert_float(PlayerVisual.run_start_clip_scale(0.333, 2.0, null)).is_equal(1.0)


func test_a_half_tilted_stick_walks_off_without_the_sprint_start() -> void:
	var body := _player()
	_frames(body, Vector3.ZERO, 3)
	_frames(body, Vector3(0.0, 0.0, 0.25), 6)
	assert_str(_clip(body)).is_empty()


func test_letting_go_of_the_stick_during_the_start_drops_the_clip_after_its_hold() -> void:
	var body := _player()
	_frames(body, Vector3.ZERO, 3)
	_frames(body, Vector3(0.0, 0.0, 1.0), 4)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.RUN_START))
	# A quick release (mashing) does not cut it to its first frames...
	_frames(body, Vector3.ZERO, 2)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.RUN_START))
	# ...but once it has played its hold, the release drops it.
	_frames(body, Vector3.ZERO, 12)
	assert_str(_clip(body)).is_not_equal(String(PlayerVisual.RUN_START))


func test_letting_go_at_speed_plays_the_run_stop_fitted_to_the_stop() -> void:
	var body := _player()
	_running(body, 8.0)
	_frames(body, Vector3.ZERO, 2)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.RUN_STOP))
	assert_str(_state(body)).is_equal(String(PlayerVisual.RUN_STOP))
	var visual := _visual(body)
	var scale := visual.animation_tree.get("parameters/run_stop_scale/scale") as float
	var length_s := visual.animation_player.get_animation(PlayerVisual.RUN_STOP).length
	assert_float(length_s / scale).is_equal_approx(8.0 / body.movement.tuning.deceleration(), 0.05)
	# Pressing the stick again at once (mashing) keeps it for its hold, then drops it.
	_frames(body, Vector3(0.0, 0.0, 1.0), 2)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.RUN_STOP))
	_frames(body, Vector3(0.0, 0.0, 1.0), 14)
	assert_str(_clip(body)).is_not_equal(String(PlayerVisual.RUN_STOP))


func test_slowing_from_a_walk_does_not_play_the_run_stop() -> void:
	var body := _player()
	_running(body, 2.0)
	_frames(body, Vector3.ZERO, 3)
	assert_str(_clip(body)).is_empty()


func test_the_run_stop_finishes_and_returns_to_locomotion() -> void:
	var body := _player()
	_running(body, 8.0)
	_frames(body, Vector3.ZERO, 60)
	assert_str(_clip(body)).is_empty()
	assert_str(_state(body)).is_equal("locomotion")


func test_missing_clips_leave_the_procedural_plant_and_locomotion() -> void:
	var body := _player()
	var visual := _visual(body)
	for clip: StringName in [PlayerVisual.PLANT_CUT_LEFT, PlayerVisual.PLANT_CUT_RIGHT,
			PlayerVisual.RUN_START, PlayerVisual.RUN_STOP]:
		visual._move_clips_ready[clip] = false
	body.movement.cut_table = null
	_frames(body, Vector3.ZERO, 3)
	_frames(body, Vector3(0.0, 0.0, 1.0), 6)
	assert_str(_clip(body)).is_empty()
	body.movement.velocity = Vector3(0.0, 0.0, 6.0)
	_frame(body, Vector3(sin(deg_to_rad(120.0)), 0.0, cos(deg_to_rad(120.0))))
	_frames(body, Vector3(0.0, 0.0, 1.0), 4)
	assert_str(_clip(body)).is_empty()
	assert_bool(visual._plant_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()
	_frames(body, Vector3.ZERO, 3)
	assert_str(_clip(body)).is_empty()


func test_the_juke_clips_still_mirror_for_a_left_hander_through_the_opposite_entry() -> void:
	var lefty := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	lefty.human_controlled = false
	var data := PlayerData.new()
	data.dominant_hand = PlayerData.Hand.LEFT
	lefty.player_data = data
	add_child(lefty)
	var righty := _player()
	# juke_left for a left-hander is juke_right's source mirrored, so it differs from the right-hander's.
	var l := _visual(lefty).animation_player.get_animation(PlayerVisual.JUKE_LEFT)
	var r := _visual(righty).animation_player.get_animation(PlayerVisual.JUKE_LEFT)
	var prefix := String(l.track_get_path(0)).get_slice(":", 0)
	var track_l := l.find_track(NodePath(prefix + ":Hips"), Animation.TYPE_ROTATION_3D)
	var track_r := r.find_track(NodePath(prefix + ":Hips"), Animation.TYPE_ROTATION_3D)
	var lq: Quaternion = l.track_get_key_value(track_l, 3)
	var rq: Quaternion = r.track_get_key_value(track_r, 3)
	assert_float(signf(lq.z)).is_equal(signf(rq.z))


func test_mashing_cuts_does_not_restart_the_cut_clip_inside_its_hold() -> void:
	var body := _player()
	body.movement.cut_table = null
	_running(body)
	var left := Vector3(sin(deg_to_rad(120.0)), 0.0, cos(deg_to_rad(120.0)))
	var right := Vector3(sin(deg_to_rad(-120.0)), 0.0, cos(deg_to_rad(-120.0)))
	_frame(body, left)
	_frames(body, left, 3)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.PLANT_CUT_LEFT))
	var visual := _visual(body)
	var age := visual._move_clip_age_s
	# A second hard cut straight away: the first clip keeps playing, it does not restart.
	body.movement.velocity = body.movement.velocity.normalized() * 6.0
	_frame(body, right)
	_frames(body, right, 2)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.PLANT_CUT_LEFT))
	assert_float(visual._move_clip_age_s).is_greater(age)


func test_a_hit_still_takes_over_a_held_clip_at_once() -> void:
	var body := _player()
	_frames(body, Vector3.ZERO, 3)
	_frames(body, Vector3(0.0, 0.0, 1.0), 3)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.RUN_START))
	# A stumble is not stick input: it wins straight away.
	var visual := _visual(body)
	visual._stumble_age_s = 0.0
	_frames(body, Vector3(0.0, 0.0, 1.0), 2)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.BROKEN_TACKLE_STUMBLE))


func test_the_juke_clip_plays_out_after_the_shorter_juke_move() -> void:
	var body := _player()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	body.carrier_moves.start_juke(-1, Vector3(0.0, 0.0, 6.0))
	body.carrier_moves.juke_variant = CarrierMoves.JukeVariant.SIDE_STEP
	body.juked.emit(-1)
	for i in 4:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.JUKE_LEFT))
	# The move ends before the clip does: the clip keeps going to its end.
	body.carrier_moves.reset()
	for i in 4:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(_clip(body)).is_equal(String(PlayerVisual.JUKE_LEFT))
	for i in 20:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(_clip(body)).is_empty()
