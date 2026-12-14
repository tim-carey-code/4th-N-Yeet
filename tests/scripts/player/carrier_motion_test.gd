# Tests for the ball carrier move animations (issue #391): which motion a move
# plays, the mirrored key poses, the posed bones, and that every motion settles
# back to the plain run.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const Channel := CarrierPose.Channel
const Motion := CarrierMotion.Motion
const FRAME := 1.0 / 60.0

var _tuning: CarrierMotionTuning = preload("res://data/players/carrier_motion_tuning.tres")
var _body: PlayerController
var _visual: PlayerVisual
var _motion: CarrierMotion


func before_test() -> void:
	_body = _player()
	_visual = _body.get_node("Visual") as PlayerVisual
	_motion = _visual.carrier_motion


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.carrier_moves_need_ball = false
	add_child(body)
	body.set_physics_process(false)
	return body


func _step(seconds: float) -> void:
	for i in ceili(seconds / FRAME):
		_motion.step(FRAME)


func _start(action: StringName, style := false) -> void:
	_body._start_carrier_move(action, Vector3(0.0, 0.0, 8.0), false, style)


func _left_handed() -> void:
	var data := PlayerData.new()
	data.dominant_hand = PlayerData.Hand.LEFT
	_body.player_data = data


func test_tuning_is_valid_and_catches_mistakes() -> void:
	assert_array(_tuning.validate()).is_empty()
	for bad: Array in [["blend_in_s", 0.0], ["head_fake_share", 1.0], ["toss_share", 0.1],
			["style_hurdle_return_share", 0.1], ["juke_hop_lift_m", -1.0], ["grab", null],
			["wall_catch_finish", null], ["wall_catch_finish_s", 0.0]]:
		var t := _tuning.duplicate() as CarrierMotionTuning
		t.set(bad[0], bad[1])
		assert_array(t.validate()).override_failure_message("%s was accepted" % bad[0]).is_not_empty()


func test_each_move_plays_its_own_motion() -> void:
	_body.carrier_moves.tuning = _body.carrier_moves.tuning.duplicate()
	var t := _body.carrier_moves.tuning
	t.juke_side_hop_weight = 0.0
	_start(&"juke_left")
	assert_int(_motion.motion).is_equal(Motion.JUKE_STEP)
	t.juke_side_hop_weight = 1.0
	t.juke_side_step_weight = 0.0
	_start(&"juke_left")
	assert_int(_motion.motion).is_equal(Motion.JUKE_HOP)
	_start(&"juke_left", true)
	assert_int(_motion.motion).is_equal(Motion.HEAD_FAKE)
	_start(&"spin")
	assert_int(_motion.motion).is_equal(Motion.SPIN)
	_start(&"stiff_arm")
	assert_int(_motion.motion).is_equal(Motion.STIFF_ARM)
	_start(&"stiff_arm", true)
	assert_int(_motion.motion).is_equal(Motion.STYLE_STIFF_ARM)
	for style: bool in [false, true]:
		_body.carrier_moves.reset()
		_body.carrier_moves.start_hurdle(style)
		_body.hurdled.emit()
		assert_int(_motion.motion).is_equal(Motion.STYLE_HURDLE if style else Motion.HURDLE)
	_start(&"dive")
	assert_int(_motion.motion).is_equal(Motion.NONE)


func test_every_motion_settles_back_to_the_run() -> void:
	for motion: int in Motion.values():
		_motion.play(motion, 0.4)
		_step(0.2)
		if motion != Motion.NONE:
			assert_bool(_motion.is_active()).is_true()
		_step(0.6)
		assert_bool(_motion.is_active()).is_false()
		assert_array(_motion.current).is_equal(CarrierPose.neutral())
		assert_bool(_motion.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_a_juke_leans_into_its_side_and_mirrors() -> void:
	var lean := {}
	for side: int in [-1, 1]:
		_motion.play(Motion.JUKE_STEP, _tuning.juke_step_s, side > 0)
		_step(_tuning.blend_in_s)
		# The body faces +Z with its left on +X.
		lean[side] = (_motion.body_transform(0.9).basis * Vector3.UP).x
	assert_float(lean[-1]).is_greater(0.2)
	assert_float(lean[1]).is_equal_approx(-lean[-1], 0.001)


func test_the_head_fake_sells_the_wrong_way_then_cuts() -> void:
	_motion.play(Motion.HEAD_FAKE, _tuning.head_fake_s)
	_step(_tuning.head_fake_s * _tuning.head_fake_share * 0.8)
	var sold := _motion.current
	_step(_tuning.head_fake_s * 0.5)
	var cut := _motion.current
	# Going left: the head turns right first (negative yaw), then left.
	assert_float(sold[Channel.HEAD].y).is_less(-10.0)
	assert_float(cut[Channel.HEAD].y).is_greater(10.0)
	assert_float(sold[Channel.BODY].z * cut[Channel.BODY].z).is_less(0.0)


func test_a_mirrored_pose_flips_twice_into_itself_and_keeps_the_ball_arm() -> void:
	var pose := _tuning.head_fake
	var to_left := pose.channels(false, false)
	var to_right := pose.channels(true, false)
	assert_vector(to_right[Channel.LEFT_THIGH]).is_equal(CarrierPose._flip(to_left[Channel.RIGHT_THIGH]))
	assert_vector(to_right[Channel.RIGHT_SHIN]).is_equal(CarrierPose._flip(to_left[Channel.LEFT_SHIN]))
	# The ball does not change hands because of the way the juke goes.
	assert_vector(to_right[Channel.RIGHT_ARM]).is_equal(to_left[Channel.RIGHT_ARM])
	var lefty := pose.channels(false, true)
	assert_vector(lefty[Channel.LEFT_ARM]).is_equal(CarrierPose._flip(to_left[Channel.RIGHT_ARM]))


func test_the_style_hurdle_is_backwards_mid_jump_and_forward_by_the_landing() -> void:
	assert_float(CarrierMotion.style_hurdle_yaw_deg(0.0, _tuning)).is_equal(0.0)
	assert_float(CarrierMotion.style_hurdle_yaw_deg(_tuning.style_hurdle_back_share, _tuning)).is_equal_approx(180.0, 0.01)
	assert_float(CarrierMotion.style_hurdle_yaw_deg(_tuning.style_hurdle_return_share, _tuning)).is_equal_approx(180.0, 0.01)
	assert_float(CarrierMotion.style_hurdle_yaw_deg(1.0, _tuning)).is_equal_approx(360.0, 0.01)
	_body.carrier_moves.start_hurdle(true)
	_body.hurdled.emit()
	var airtime := _body.wall_moves.hurdle_airtime()
	_step(airtime * 0.5)
	assert_float((_motion.body_transform(0.9).basis * Vector3.BACK).z).is_less(-0.8)
	_step(airtime * 0.5)
	# Landing must not unwind the turn: the body keeps facing forward.
	for i in 12:
		_motion.step(FRAME)
		assert_float((_motion.body_transform(0.9).basis * Vector3.BACK).z).is_greater(0.8)


func test_the_free_arm_reaches_out_and_not_the_ball_arm() -> void:
	var skeleton := _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	for left_handed: bool in [false, true]:
		if left_handed:
			_left_handed()
		_start(&"stiff_arm")
		_step(_tuning.blend_in_s * 2.0)
		_visual.animation_tree.advance(FRAME)
		var free := "Right" if left_handed else "Left"
		var ball := "Left" if left_handed else "Right"
		assert_float(_arm_extension(skeleton, free)).is_greater(0.95)
		assert_float(_arm_extension(skeleton, ball)).is_less(0.85)


## How straight an arm is: shoulder to hand over the length of the arm.
func _arm_extension(skeleton: Skeleton3D, side: String) -> float:
	var at := func(bone: String) -> Vector3:
		return skeleton.get_bone_global_pose(skeleton.find_bone(side + bone)).origin
	var shoulder: Vector3 = at.call("UpperArm")
	var elbow: Vector3 = at.call("LowerArm")
	var hand: Vector3 = at.call("Hand")
	return shoulder.distance_to(hand) / (shoulder.distance_to(elbow) + elbow.distance_to(hand))


func test_the_arm_follows_the_beaten_tackler() -> void:
	var tackle := auto_free(Tackle.new()) as Tackle
	add_child(tackle)
	_body.tackle = tackle
	var tackler := auto_free(Node3D.new()) as Node3D
	add_child(tackler)
	tackler.global_position = _body.global_position + Vector3(1.0, 0.0, 0.2)
	_start(&"stiff_arm")
	_step(_tuning.blend_in_s * 2.0)
	var before := _motion.current[Channel.LEFT_ARM].x
	tackle.move_beat_tackle.emit(_body, tackler, CarrierMoves.State.STIFF_ARM)
	_step(_tuning.blend_in_s * 2.0)
	assert_float(_motion.current[Channel.LEFT_ARM].x).is_greater(before + 0.1)
	# The whistle ends it.
	tackle.carrier_down.emit(_body, Tackle.Outcome.WRAP)
	assert_int(_motion.motion).is_equal(Motion.NONE)


func test_the_posed_bones_do_not_build_up_and_every_one_has_a_track() -> void:
	var skeleton := _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	_visual.apply(0.0, false, false)
	_motion.play(Motion.STIFF_ARM, 100.0)
	_step(1.0)
	var chest := skeleton.find_bone(CarrierMotion.CHEST_BONE)
	_visual.animation_tree.advance(0.0)
	var first := skeleton.get_bone_pose_rotation(chest)
	for i in 20:
		_visual.animation_tree.advance(0.0)
	assert_float(first.angle_to(skeleton.get_bone_pose_rotation(chest))).is_equal_approx(0.0, 0.01)
	# A posed bone without a track would keep its pose after the move.
	var bones := [CarrierMotion.CHEST_BONE, CarrierMotion.HEAD_BONE]
	for limb: Array in CarrierMotion.LIMBS:
		bones.append(limb[1])
	for clip: StringName in [PlayerVisual.IDLE, PlayerVisual.JOG, PlayerVisual.SPRINT]:
		var animation := _visual.animation_player.get_animation(clip)
		var tracks := {}
		for i in animation.get_track_count():
			if animation.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				tracks[animation.track_get_path(i).get_concatenated_subnames()] = true
		for bone: StringName in bones:
			assert_bool(skeleton.find_bone(bone) >= 0 and tracks.has(bone)) \
					.override_failure_message("%s has no rotation track for %s" % [clip, bone]).is_true()


func test_a_juke_keeps_facing_the_run() -> void:
	_body.move_command = Vector3(0.0, 0.0, 1.0)
	for i in 60:
		_body.physics_step(FRAME)
	_body.juke_command = 1
	_body.physics_step(FRAME)
	_body.juke_command = 0
	for i in 5:
		_body.physics_step(FRAME)
		assert_int(_body.carrier_moves.state).is_equal(CarrierMoves.State.JUKE)
		assert_float(absf(wrapf(_body.rotation.y, -PI, PI))).is_less(0.1)


func test_a_tossed_defender_reels() -> void:
	var tackle := auto_free(Tackle.new()) as Tackle
	add_child(tackle)
	_body.tackle = tackle
	# The coded reel, the fallback without the big_hit_react clip (#737).
	_visual._move_clips_ready[PlayerVisual.BIG_HIT_REACT_CLIP] = false
	_visual._physics_process(FRAME)
	tackle.tackler_tossed.emit(null, _body)
	assert_int(_visual.current_action()).is_equal(PlayerVisual.Action.BIG_HIT_REACT)


func test_landing_a_wall_catch_holds_the_finish_pose_then_settles() -> void:
	_body.wall_catch_landed.emit()
	assert_int(_motion.motion).is_equal(Motion.WALL_CATCH_FINISH)
	_step(_tuning.wall_catch_finish_s * 0.5)
	assert_int(_motion.motion).is_equal(Motion.WALL_CATCH_FINISH)
	_step(_tuning.wall_catch_finish_s * 0.6)
	assert_int(_motion.motion).is_equal(Motion.NONE)
	_step(_tuning.blend_out_s + 0.1)
	assert_bool(_motion.is_active()).is_false()


func test_the_wall_catch_finish_throws_both_arms_out_whichever_hand_holds_the_ball() -> void:
	for left_handed: bool in [false, true]:
		var c := _tuning.wall_catch_finish.channels(false, left_handed)
		assert_float(c[Channel.LEFT_ARM].x).is_greater(0.9)
		assert_float(c[Channel.RIGHT_ARM].x).is_less(-0.9)
		assert_float(c[Channel.LEFT_FOREARM].x).is_greater(0.9)
		assert_float(c[Channel.RIGHT_FOREARM].x).is_less(-0.9)
		# Feet wide: each thigh points outward on its own side.
		assert_float(c[Channel.LEFT_THIGH].x).is_greater(0.0)
		assert_float(c[Channel.RIGHT_THIGH].x).is_less(0.0)


func test_a_new_wall_catch_cuts_the_finish_pose_off() -> void:
	_body.wall_catch_landed.emit()
	assert_int(_motion.motion).is_equal(Motion.WALL_CATCH_FINISH)
	_body.wall_catch_started.emit(Vector3.RIGHT)
	assert_int(_motion.motion).is_equal(Motion.NONE)


func test_a_wall_jump_cuts_the_finish_pose_off() -> void:
	_body.wall_catch_landed.emit()
	assert_int(_motion.motion).is_equal(Motion.WALL_CATCH_FINISH)
	_body.wall_jumped.emit()
	assert_int(_motion.motion).is_equal(Motion.NONE)
