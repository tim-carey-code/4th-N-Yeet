# The batch-1 clips wired into PlayerVisual (issue #517): hurdle, wall run, wall kick-off,
# knockdown fall and get-up play instead of the procedural poses, which stay as the
# fallback for a model without the clip.
class_name PlayerVisualBatch1ClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FRAME := 1.0 / 60.0


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _run(visual: PlayerVisual, frames: int) -> void:
	for i in frames:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)


func _state(visual: PlayerVisual) -> String:
	return String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))


func test_batch_1_clips_load_and_retarget_to_the_skeleton() -> void:
	var visual := _visual(_player())
	var prefix := String(visual.animation_player.get_animation(PlayerVisual.IDLE).track_get_path(0)) \
			.get_slice(":", 0) + ":"
	for clip: StringName in [PlayerVisual.HURDLE, PlayerVisual.STYLE_HURDLE, PlayerVisual.WALL_RUN,
			PlayerVisual.WALL_RUN_RIGHT,
			PlayerVisual.WALL_KICK_OFF, PlayerVisual.WALL_KICK_OFF_RIGHT,
			PlayerVisual.KNOCKDOWN_FALL, PlayerVisual.GET_UP]:
		assert_bool(visual.animation_player.has_animation(clip)).override_failure_message(String(clip)).is_true()
		var anim := visual.animation_player.get_animation(clip)
		for i in anim.get_track_count():
			assert_str(String(anim.track_get_path(i))).starts_with(prefix)
	assert_int(visual.animation_player.get_animation(PlayerVisual.WALL_RUN).loop_mode) \
			.is_equal(Animation.LOOP_LINEAR)
	assert_int(visual.animation_player.get_animation(PlayerVisual.HURDLE).loop_mode) \
			.is_equal(Animation.LOOP_NONE)


## How far the head sits to the body's left (+X facing +Z) of the hips in a clip at `time_s`.
func _head_lean_x(body: PlayerController, visual: PlayerVisual, clip: StringName, time_s: float) -> float:
	visual.animation_tree.active = false
	visual.animation_player.play(clip)
	visual.animation_player.seek(time_s, true)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var to_body := body.global_transform.affine_inverse() * skeleton.global_transform
	var head := to_body * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	var hips := to_body * skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin
	return head.x - hips.x


func test_the_wall_clips_lean_away_from_the_wall_and_the_right_copy_leans_the_other_way() -> void:
	var body := _player()
	var visual := _visual(body)
	# Authored for a wall on the left (+X): the body tips toward -X, away from it.
	assert_float(_head_lean_x(body, visual, PlayerVisual.WALL_RUN, 0.1)).is_less(-0.1)
	assert_float(_head_lean_x(body, visual, PlayerVisual.WALL_RUN_RIGHT, 0.1)).is_greater(0.1)
	assert_float(_head_lean_x(body, visual, PlayerVisual.WALL_KICK_OFF, 0.1)).is_less(-0.05)
	assert_float(_head_lean_x(body, visual, PlayerVisual.WALL_KICK_OFF_RIGHT, 0.1)).is_greater(0.05)


func test_a_wall_run_plays_the_clip_for_the_side_the_wall_is_on() -> void:
	var body := _player()
	var visual := _visual(body)
	# Facing +Z the body's left is +X, so a wall on the left has its normal pointing -X:
	# that is the clip as authored. A wall on the right takes the mirrored copy.
	body.wall_moves.start_wall_run(Vector3(0.0, 0.0, 7.0), Vector3.LEFT)
	assert_bool(body.is_wall_running()).is_true()
	_run(visual, 10)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.WALL_RUN))
	assert_str(_state(visual)).is_equal(String(PlayerVisual.WALL_RUN))
	body.wall_moves.state = WallMoves.State.NONE
	body.wall_moves.start_wall_run(Vector3(0.0, 0.0, 7.0), Vector3.RIGHT)
	_run(visual, 10)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.WALL_RUN_RIGHT))


func test_the_wall_clip_replaces_the_procedural_wall_pose_and_the_pose_is_the_fallback() -> void:
	var body := _player()
	var visual := _visual(body)
	body.wall_moves.start_wall_run(Vector3(0.0, 0.0, 7.0), Vector3.RIGHT)
	_run(visual, 6)
	assert_bool(visual._wall_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	visual._move_clips_ready[PlayerVisual.WALL_RUN_RIGHT] = false
	_run(visual, 6)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual._wall_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_a_wall_jump_plays_the_kick_off_then_returns_to_locomotion() -> void:
	var body := _player()
	var visual := _visual(body)
	body.wall_moves.wall_normal = Vector3.LEFT
	body.wall_jumped.emit()
	_run(visual, 6)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.WALL_KICK_OFF))
	assert_bool(visual._wall_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	# Fitted to the spring time: the clip's 0.333 s plays in spring_s.
	var scale := visual.animation_tree.get("parameters/wall_kick_off_scale/scale") as float
	assert_float(scale).is_equal_approx(
			visual.animation_player.get_animation(PlayerVisual.WALL_KICK_OFF).length / visual.tuning.spring_s, 0.01)
	_run(visual, int(visual.tuning.spring_s / FRAME) + 30)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_str(_state(visual)).is_equal("locomotion")


func test_the_hurdle_clip_replaces_the_procedural_hurdle_and_lands_with_the_jump() -> void:
	var body := _player()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	body.carrier_moves.start_hurdle(false)
	body.hurdled.emit()
	_run(visual, 6)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.HURDLE))
	assert_bool(visual._is_carrier_procedural_suppressed()).is_true()
	assert_bool(visual.carrier_motion.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_false()
	# The jump's height is the controller's, so the visual adds no lift of its own.
	assert_bool(visual.transform.origin.y < 0.05).is_true()
	# Frame 11 (the touchdown) falls on the controller's touchdown.
	var scale := visual.animation_tree.get("parameters/hurdle_scale/scale") as float
	assert_float(PlayerVisual.HURDLE_TOUCHDOWN_S / scale) \
			.is_equal_approx(body.wall_moves.hurdle_airtime(), 0.01)
	# The landing frames still play out after the jump window, then locomotion returns.
	_run(visual, int(body.wall_moves.hurdle_airtime() / FRAME) + 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.HURDLE))
	_run(visual, 80)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_str(_state(visual)).is_equal("locomotion")


func test_the_style_hurdle_clip_carries_the_turn_and_lands_with_the_jump() -> void:
	var body := _player()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	body.carrier_moves.start_hurdle(true)
	body.hurdled.emit()
	_run(visual, 6)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.STYLE_HURDLE))
	# The clip turns the body itself, so CarrierMotion's own 180 degree turn and lift are off:
	# otherwise the carrier would go round twice.
	assert_bool(visual._is_carrier_procedural_suppressed()).is_true()
	assert_bool(visual.carrier_motion.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_false()
	assert_bool(visual.transform.origin.y < 0.05).is_true()
	# Frame 26 (feet down) falls on the controller's touchdown.
	var scale := visual.animation_tree.get("parameters/style_hurdle_scale/scale") as float
	assert_float(PlayerVisual.STYLE_HURDLE_TOUCHDOWN_S / scale) \
			.is_equal_approx(body.wall_moves.hurdle_airtime(), 0.01)
	_run(visual, int(body.wall_moves.hurdle_airtime() / FRAME) + 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.STYLE_HURDLE))
	_run(visual, 80)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_str(_state(visual)).is_equal("locomotion")


func test_a_missing_style_hurdle_clip_keeps_the_procedural_spin() -> void:
	var body := _player()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	visual._move_clips_ready[PlayerVisual.STYLE_HURDLE] = false
	body.carrier_moves.start_hurdle(true)
	body.hurdled.emit()
	_run(visual, 6)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual._is_carrier_procedural_suppressed()).is_false()


func test_a_missing_hurdle_clip_keeps_the_procedural_hurdle() -> void:
	var body := _player()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	visual._move_clips_ready[PlayerVisual.HURDLE] = false
	body.carrier_moves.start_hurdle(false)
	body.hurdled.emit()
	_run(visual, 6)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual._is_carrier_procedural_suppressed()).is_false()


## A blocker and a defender on one Tackle/Blocking pair, ticked once so they connect.
func _knocked_down_blocker() -> Array:
	var blocker := _player()
	var defender := _player()
	var tackle := auto_free(Tackle.new()) as Tackle
	var blocking := auto_free(Blocking.new()) as Blocking
	add_child(tackle)
	add_child(blocking)
	tackle.blocking = blocking
	blocker.tackle = tackle
	defender.tackle = tackle
	defender.global_position = Vector3(0.0, 0.0, 0.8)
	var visual := _visual(blocker)
	visual._physics_process(FRAME)
	blocking.tuning = blocking.tuning.duplicate()
	blocking.tuning.shed_power_chance = 1.0
	blocking.tuning.power_down_s = 0.5
	blocking._roll_shed_move(blocker, defender)
	return [visual, blocking]


func test_a_knocked_down_blocker_plays_the_fall_then_the_get_up() -> void:
	var pair := _knocked_down_blocker()
	var visual: PlayerVisual = pair[0]
	var blocking: Blocking = pair[1]
	_run(visual, 8)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.KNOCKDOWN_FALL))
	# The authored fall carries the body down, so the pitch-and-drop pose stays off.
	assert_bool(visual._line_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	blocking._tick_downed(1.0)
	_run(visual, 6)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.GET_UP))
	assert_bool(visual._line_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	_run(visual, 60)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_str(_state(visual)).is_equal("locomotion")


func test_a_forward_fall_and_a_model_without_the_clip_use_the_procedural_knockdown() -> void:
	var visual := _visual(_player())
	visual._down_age_s = 0.5
	visual._knockdown_forward = true
	# A forward fall (a hurdled tackler) plays hurdled_fall (#737) or, without it, the coded pose.
	assert_str(String(visual._line_clip())).is_equal(String(PlayerVisual.HURDLED_FALL))
	visual._move_clips_ready[PlayerVisual.HURDLED_FALL] = false
	assert_str(String(visual._line_clip())).is_empty()
	visual._knockdown_forward = false
	assert_str(String(visual._line_clip())).is_equal(String(PlayerVisual.KNOCKDOWN_FALL))
	visual._move_clips_ready[PlayerVisual.KNOCKDOWN_FALL] = false
	assert_str(String(visual._line_clip())).is_empty()
	# With no clip the coded pose is back in the line pose.
	var pair := _knocked_down_blocker()
	var blocker_visual: PlayerVisual = pair[0]
	blocker_visual._move_clips_ready[PlayerVisual.KNOCKDOWN_FALL] = false
	_run(blocker_visual, 30)
	assert_str(String(blocker_visual.active_move_clip())).is_empty()
	assert_bool(blocker_visual._line_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_a_left_handed_body_gets_the_hurdle_fall_and_get_up_mirrored() -> void:
	var righty := _player()
	var lefty := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	lefty.human_controlled = false
	var data := PlayerData.new()
	data.dominant_hand = PlayerData.Hand.LEFT
	lefty.player_data = data
	add_child(lefty)
	for clip: StringName in [PlayerVisual.HURDLE, PlayerVisual.STYLE_HURDLE, PlayerVisual.KNOCKDOWN_FALL,
			PlayerVisual.GET_UP]:
		var r := _visual(righty).animation_player.get_animation(clip)
		var l := _visual(lefty).animation_player.get_animation(clip)
		# The ball arm is the right one in the clip as authored; mirrored it is the left.
		var r_track := r.find_track(NodePath(String(r.track_get_path(0)).get_slice(":", 0) + ":RightUpperArm"),
				Animation.TYPE_ROTATION_3D)
		var l_track := l.find_track(NodePath(String(l.track_get_path(0)).get_slice(":", 0) + ":LeftUpperArm"),
				Animation.TYPE_ROTATION_3D)
		var rq: Quaternion = r.track_get_key_value(r_track, 3)
		var lq: Quaternion = l.track_get_key_value(l_track, 3)
		assert_float(absf(rq.w - lq.w)).override_failure_message(String(clip)).is_less(0.0001)
	# The wall clips are not mirrored by handedness: both hands get the same left-wall clip.
	var rw := _visual(righty).animation_player.get_animation(PlayerVisual.WALL_RUN)
	var lw := _visual(lefty).animation_player.get_animation(PlayerVisual.WALL_RUN)
	var hips_r := rw.find_track(NodePath(String(rw.track_get_path(0)).get_slice(":", 0) + ":Hips"), Animation.TYPE_ROTATION_3D)
	var hips_l := lw.find_track(NodePath(String(lw.track_get_path(0)).get_slice(":", 0) + ":Hips"), Animation.TYPE_ROTATION_3D)
	assert_bool((rw.track_get_key_value(hips_r, 1) as Quaternion).is_equal_approx(
			lw.track_get_key_value(hips_l, 1) as Quaternion)).is_true()


func test_the_hurdle_jumps_higher_than_a_standing_jump_and_lands_later() -> void:
	var body := _player()
	var w := body.wall_moves
	var g := w.gravity_mps2
	var plain := w.start_jump(Vector3.ZERO, false).y
	w.state = WallMoves.State.NONE
	var hurdle := w.start_jump(Vector3.ZERO, true).y
	w.state = WallMoves.State.NONE
	var plain_peak := plain * plain / (2.0 * g)
	var hurdle_peak := hurdle * hurdle / (2.0 * g)
	assert_float(plain_peak).is_equal_approx(w.tuning.standing_jump_height_m, 0.001)
	assert_float(hurdle_peak).is_equal_approx(
			w.tuning.standing_jump_height_m + w.tuning.hurdle_extra_height_m, 0.001)
	assert_float(hurdle_peak).is_greater(plain_peak + 0.2)
	assert_float(w.hurdle_airtime()).is_greater(w.wall_catch_airtime())

