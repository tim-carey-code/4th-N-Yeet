# Checks for the character model on the player body (issue #124): the capsule
# keeps the collision, the animation tree follows speed and state, and the
# playback rate matches stride to ground speed.
class_name PlayerVisualTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")

var _tuning: PlayerVisualTuning = preload("res://data/players/player_visual_tuning.tres")


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func test_tuning_is_valid() -> void:
	assert_array(_tuning.validate()).is_empty()


func test_capsule_still_owns_collision_and_has_no_capsule_mesh() -> void:
	var body := _player()
	var shape := body.get_node("Shape") as CollisionShape3D
	assert_object(shape.shape).is_instanceof(CapsuleShape3D)
	assert_object(body.get_node_or_null("Mesh")).is_null()
	assert_object(body.find_child("BodyMesh", true, false)).is_not_null()
	# The model is visual only: no physics bodies came with it.
	assert_array(_visual(body).find_children("*", "CollisionObject3D", true, false)).is_empty()


func test_tree_runs_on_the_model_player() -> void:
	var visual := _visual(_player())
	assert_bool(visual.animation_tree.active).is_true()
	for clip in [PlayerVisual.IDLE, PlayerVisual.JOG, PlayerVisual.SPRINT]:
		assert_bool(visual.animation_player.has_animation(clip)).is_true()


func test_blend_position_follows_speed() -> void:
	var visual := _visual(_player())
	var last := -1.0
	for speed in [0.0, 2.0, _tuning.jog_speed_mps, _tuning.sprint_speed_mps]:
		visual.apply(speed, false, false)
		var param := visual.animation_tree.get(PlayerVisual.BLEND_PARAM) as float
		assert_float(param).is_equal_approx(speed, 0.0001)
		assert_float(param).is_greater(last)
		last = param


func test_driving_the_controller_changes_the_parameters() -> void:
	var body := _player()
	var visual := _visual(body)
	visual.apply(0.0, false, false)
	var idle_param := visual.animation_tree.get(PlayerVisual.BLEND_PARAM) as float
	body.move_command = Vector3(0.0, 0.0, 1.0)
	body.turbo_command = true
	for i in 90:
		body.physics_step(1.0 / 60.0)
		visual._physics_process(1.0 / 60.0)
	assert_float(visual.animation_tree.get(PlayerVisual.BLEND_PARAM)).is_greater(idle_param + 4.0)


func test_stride_matches_ground_speed_at_jog_and_sprint() -> void:
	assert_float(PlayerVisual.scale_for_speed(0.0, _tuning)).is_equal(1.0)
	assert_float(PlayerVisual.scale_for_speed(_tuning.jog_speed_mps, _tuning)).is_equal_approx(1.0, 0.001)
	assert_float(PlayerVisual.scale_for_speed(_tuning.sprint_speed_mps, _tuning)).is_equal_approx(1.0, 0.001)


func test_time_scale_stays_inside_the_limits_and_grows_with_speed() -> void:
	var last := 0.0
	for tenth in range(0, 110):
		var speed := tenth / 10.0
		var scale := PlayerVisual.scale_for_speed(speed, _tuning)
		assert_float(scale).is_between(_tuning.min_time_scale, _tuning.max_time_scale)
		if speed >= _tuning.jog_speed_mps:
			assert_float(scale).is_greater_equal(last - 0.0001)
			last = scale
	assert_float(PlayerVisual.scale_for_speed(9.6, _tuning)).is_greater(1.3)


func test_airborne_holds_the_pose_and_down_drops_to_idle() -> void:
	var visual := _visual(_player())
	visual.apply(8.0, true, false)
	assert_float(visual.animation_tree.get(PlayerVisual.SCALE_PARAM)).is_equal(0.0)
	visual.apply(8.0, false, true)
	assert_float(visual.animation_tree.get(PlayerVisual.BLEND_PARAM)).is_equal(0.0)
	assert_float(visual.animation_tree.get(PlayerVisual.SCALE_PARAM)).is_equal(1.0)


func test_jog_pose_differs_from_idle_pose() -> void:
	var visual := _visual(_player())
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var foot := skeleton.find_bone("LeftFoot")
	visual.apply(0.0, false, false)
	visual.animation_tree.advance(0.5)
	var idle_pose := skeleton.get_bone_pose(foot)
	visual.apply(_tuning.jog_speed_mps, false, false)
	visual.animation_tree.advance(0.5)
	var jog_pose := skeleton.get_bone_pose(foot)
	assert_bool(idle_pose.origin.is_equal_approx(jog_pose.origin) and idle_pose.basis.is_equal_approx(jog_pose.basis)).is_false()


# --- Run motion and run styles (issue #287) ---

const FRAME := 1.0 / 60.0


## A visual whose body has this archetype (-1 for no player data), style picked.
func _styled(archetype: int) -> PlayerVisual:
	var body := _player()
	if archetype >= 0:
		var data := PlayerData.new()
		data.archetype = archetype
		body.player_data = data
	var visual := _visual(body)
	visual._refresh_style()
	return visual


func _run(visual: PlayerVisual, frames: int, speed: float, yaw_rate := 0.0) -> void:
	for i in frames:
		visual.step_motion(FRAME, speed, yaw_rate, false, false)


func test_the_style_follows_the_archetype() -> void:
	for id in [PlayerData.Archetype.BRUISER, PlayerData.Archetype.ENFORCER, PlayerData.Archetype.ANCHOR]:
		assert_object(PlayerVisual.style_for(id, _tuning)).is_same(_tuning.heavy_style)
	for id in [PlayerData.Archetype.SPEEDSTER, PlayerData.Archetype.SCRAMBLER, PlayerData.Archetype.BALLHAWK]:
		assert_object(PlayerVisual.style_for(id, _tuning)).is_same(_tuning.agile_style)
	for id in [PlayerData.Archetype.POSSESSION, PlayerData.Archetype.FIELD_GENERAL, PlayerData.Archetype.HYBRID, -1]:
		assert_object(PlayerVisual.style_for(id, _tuning)).is_same(_tuning.balanced_style)


func test_a_body_with_no_player_data_runs_balanced() -> void:
	var visual := _styled(-1)
	assert_object(visual.run_style).is_same(_tuning.balanced_style)
	_run(visual, 30, _tuning.sprint_speed_mps)
	assert_float(visual.lean_rad).is_greater(0.0)


func test_sprinting_leans_forward_and_heavy_leans_deeper_than_agile() -> void:
	var heavy := _styled(PlayerData.Archetype.BRUISER)
	var agile := _styled(PlayerData.Archetype.SPEEDSTER)
	_run(heavy, 90, _tuning.sprint_speed_mps)
	_run(agile, 90, _tuning.sprint_speed_mps)
	assert_float(agile.lean_rad).is_greater(0.0)
	assert_float(heavy.lean_rad).is_greater(agile.lean_rad)
	assert_float(heavy.lean_rad).is_less_equal(deg_to_rad(_tuning.heavy_style.max_lean_deg) + 0.0001)


func test_leaning_grows_with_speed_and_with_acceleration() -> void:
	var slow := _styled(-1)
	var fast := _styled(-1)
	_run(slow, 90, _tuning.jog_speed_mps)
	_run(fast, 90, _tuning.sprint_speed_mps)
	assert_float(fast.lean_rad).is_greater(slow.lean_rad)
	# A burst of acceleration leans further than the same speed held steady.
	var steady := _styled(-1)
	var burst := _styled(-1)
	_run(steady, 60, 4.0)
	_run(burst, 60, 4.0)
	steady.step_motion(FRAME, 4.0, 0.0, false, false)
	burst.step_motion(FRAME, 4.5, 0.0, false, false)
	assert_float(burst.lean_rad).is_greater(steady.lean_rad)


func test_a_cut_banks_into_the_turn_and_agile_banks_harder_than_heavy() -> void:
	var heavy := _styled(PlayerData.Archetype.BRUISER)
	var agile := _styled(PlayerData.Archetype.SPEEDSTER)
	_run(heavy, 30, _tuning.sprint_speed_mps)
	_run(agile, 30, _tuning.sprint_speed_mps)
	_run(heavy, 6, _tuning.sprint_speed_mps, 6.0)
	_run(agile, 6, _tuning.sprint_speed_mps, 6.0)
	# Turning left (positive turn rate) rolls the top of the body to the left,
	# which is local +X.
	assert_float(agile.bank_rad).is_less(0.0)
	assert_float(heavy.bank_rad).is_less(0.0)
	assert_float(absf(agile.bank_rad)).is_greater(absf(heavy.bank_rad))
	assert_float(agile.transform.basis.y.x).is_greater(0.0)
	var right := _styled(-1)
	_run(right, 30, _tuning.sprint_speed_mps)
	_run(right, 6, _tuning.sprint_speed_mps, -6.0)
	assert_float(right.bank_rad).is_greater(0.0)
	assert_float(right.transform.basis.y.x).is_less(0.0)


func test_bank_and_lean_never_pass_the_style_limits() -> void:
	var visual := _styled(PlayerData.Archetype.SPEEDSTER)
	_run(visual, 120, _tuning.sprint_speed_mps, 100.0)
	assert_float(absf(visual.bank_rad)).is_less_equal(deg_to_rad(_tuning.agile_style.max_bank_deg) + 0.0001)
	assert_float(visual.lean_rad).is_less_equal(deg_to_rad(_tuning.agile_style.max_lean_deg) + 0.0001)


func test_a_standing_player_has_no_run_motion() -> void:
	var visual := _styled(-1)
	_run(visual, 60, 0.0)
	assert_float(visual.lean_rad).is_equal_approx(0.0, 0.0001)
	assert_float(visual.bank_rad).is_equal_approx(0.0, 0.0001)
	assert_float(visual.bob_m).is_equal_approx(0.0, 0.0001)
	assert_float(visual.sway_rad).is_equal_approx(0.0, 0.0001)


func test_motion_settles_smoothly_back_to_upright_when_stopping() -> void:
	var visual := _styled(PlayerData.Archetype.BRUISER)
	_run(visual, 90, _tuning.sprint_speed_mps)
	var last := visual.lean_rad
	assert_float(last).is_greater(0.05)
	for i in 90:
		visual.step_motion(FRAME, 0.0, 0.0, false, false)
		assert_float(visual.lean_rad).is_less_equal(last + 0.0001)
		last = visual.lean_rad
	assert_float(visual.lean_rad).is_equal_approx(0.0, 0.01)
	assert_float(visual.bob_m).is_equal_approx(0.0, 0.001)


func test_being_airborne_or_diving_drops_the_motion() -> void:
	for state in [[true, false], [false, true]]:
		var visual := _styled(-1)
		_run(visual, 60, _tuning.sprint_speed_mps)
		for i in 120:
			visual.step_motion(FRAME, _tuning.sprint_speed_mps, 3.0, state[0], state[1])
		assert_float(visual.lean_rad).is_equal_approx(0.0, 0.01)
		assert_float(visual.bank_rad).is_equal_approx(0.0, 0.01)


func test_only_the_visual_node_moves_not_the_body() -> void:
	var body := _player()
	var visual := _visual(body)
	var body_before := body.transform
	var shape := body.get_node("Shape") as CollisionShape3D
	var shape_before := shape.transform
	_run(visual, 60, _tuning.sprint_speed_mps, 4.0)
	assert_bool(visual.transform.is_equal_approx(Transform3D.IDENTITY)).is_false()
	assert_bool(body.transform.is_equal_approx(body_before)).is_true()
	assert_bool(shape.transform.is_equal_approx(shape_before)).is_true()


func test_the_turn_rate_wraps_around_pi_and_ignores_a_spin() -> void:
	var body := _player()
	var visual := _visual(body)
	body.rotation.y = PI - 0.01
	visual._yaw_rate(FRAME)
	body.rotation.y = -PI + 0.01
	assert_float(visual._yaw_rate(FRAME)).is_equal_approx(0.02 / FRAME, 0.01)


func test_cadence_makes_heavy_steps_slower_and_agile_faster_inside_the_limits() -> void:
	var heavy := _styled(PlayerData.Archetype.BRUISER)
	var agile := _styled(PlayerData.Archetype.SPEEDSTER)
	var plain := _styled(-1)
	for v: PlayerVisual in [heavy, agile, plain]:
		v.apply(_tuning.jog_speed_mps, false, false)
	assert_float(heavy.time_scale).is_less(plain.time_scale)
	assert_float(agile.time_scale).is_greater(plain.time_scale)
	assert_float(plain.time_scale).is_equal_approx(PlayerVisual.scale_for_speed(_tuning.jog_speed_mps, _tuning), 0.0001)
	for v: PlayerVisual in [heavy, agile]:
		assert_float(v.time_scale).is_between(_tuning.min_time_scale, _tuning.max_time_scale)
	# Standing still the clip plays at its normal rate for everyone.
	heavy.apply(0.0, false, false)
	assert_float(heavy.time_scale).is_equal(1.0)


func test_a_missing_sprint_clip_keeps_sprint_and_a_real_one_plugs_in() -> void:
	var t := _tuning.duplicate(true) as PlayerVisualTuning
	var visual := _styled(PlayerData.Archetype.SPEEDSTER)
	visual.tuning = t
	t.agile_style.sprint_clip = &"Sprint_Agile_Missing"
	visual._refresh_style()
	assert_str(visual._sprint_clip).is_equal(PlayerVisual.SPRINT)
	# A clip the model does have is used for the sprint point, no code change.
	t.agile_style.sprint_clip = PlayerVisual.JOG
	visual._refresh_style()
	assert_str(visual._sprint_clip).is_equal(PlayerVisual.JOG)
	visual.apply(_tuning.sprint_speed_mps, false, false)
	assert_bool(visual.animation_tree.active).is_true()


func test_run_motion_tuning_is_validated() -> void:
	assert_array(_tuning.validate()).is_empty()
	var negative := _tuning.duplicate(true) as PlayerVisualTuning
	negative.heavy_style.bob_m = -0.1
	assert_array(negative.validate()).is_not_empty()
	var no_cadence := _tuning.duplicate(true) as PlayerVisualTuning
	no_cadence.agile_style.cadence_scale = 0.0
	assert_array(no_cadence.validate()).is_not_empty()
	var missing := _tuning.duplicate(true) as PlayerVisualTuning
	missing.balanced_style = null
	assert_array(missing.validate()).is_not_empty()
	var both := _tuning.duplicate(true) as PlayerVisualTuning
	both.agile_archetypes.append(PlayerData.Archetype.BRUISER)
	assert_array(both.validate()).is_not_empty()
	var no_rate := _tuning.duplicate(true) as PlayerVisualTuning
	no_rate.motion_release_hz = 0.0
	assert_array(no_rate.validate()).is_not_empty()


func test_wall_run_pose_leans_out_from_the_wall() -> void:
	# The wall is on the body's -X side, so its normal points to +X.
	var pose := PlayerVisual.wall_run_pose(Vector3.RIGHT, 0.0, _tuning)
	var head := pose.basis * Vector3.UP
	assert_float(head.x).is_greater(0.3)
	assert_float(rad_to_deg(Vector3.UP.angle_to(head))).is_equal_approx(_tuning.wall_lean_deg, 0.01)


func test_wall_steps_bob_and_the_spring_settles() -> void:
	var peak := PlayerVisual.wall_run_pose(Vector3.RIGHT, 0.5 / _tuning.wall_step_hz, _tuning)
	assert_float(peak.origin.y).is_equal_approx(_tuning.wall_step_bob_m, 0.0001)
	var start := PlayerVisual.spring_pose(0.0, _tuning)
	assert_float(start.basis.y.y).is_equal_approx(1.0 + _tuning.spring_stretch, 0.0001)
	var done := PlayerVisual.spring_pose(_tuning.spring_s, _tuning)
	assert_float(done.basis.y.y).is_equal_approx(1.0, 0.0001)


# --- Run motion and the wall pose together (#287 with #259) ---

func test_the_wall_pose_and_the_run_motion_compose() -> void:
	var plain := _styled(-1)
	var walled := _styled(-1)
	_run(plain, 60, _tuning.sprint_speed_mps)
	_run(walled, 60, _tuning.sprint_speed_mps)
	walled._wall_pose = PlayerVisual.wall_run_pose(Vector3.RIGHT, 0.0, _tuning)
	plain.step_motion(FRAME, _tuning.sprint_speed_mps, 0.0, false, false)
	walled.step_motion(FRAME, _tuning.sprint_speed_mps, 0.0, false, false)
	# The wall lean sits on top of the run motion instead of replacing it.
	var expected := walled._wall_pose * plain.transform
	assert_bool(walled.transform.is_equal_approx(expected)).is_true()
	assert_bool(walled.transform.is_equal_approx(walled._wall_pose)).is_false()
	assert_float(walled.lean_rad).is_greater(0.0)


func test_the_run_motion_eases_out_during_a_wall_run() -> void:
	var visual := _styled(-1)
	_run(visual, 60, _tuning.sprint_speed_mps)
	assert_float(visual.lean_rad).is_greater(0.05)
	visual._wall_pose = PlayerVisual.wall_run_pose(Vector3.RIGHT, 0.0, _tuning)
	# The visual passes "airborne" while wall running.
	for i in 120:
		visual.step_motion(FRAME, _tuning.sprint_speed_mps, 0.0, true, false)
	assert_float(visual.lean_rad).is_equal_approx(0.0, 0.01)
	var wall_only := visual._wall_pose
	assert_bool(visual.transform.basis.is_equal_approx(wall_only.basis)).is_true()


func test_the_models_rest_transform_is_kept_under_the_motion() -> void:
	var visual := _styled(-1)
	visual._rest = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0))
	_run(visual, 1, 0.0)
	assert_float(visual.transform.origin.y).is_equal_approx(0.2, 0.0001)


func test_throw_pose_leans_back_in_the_windup_and_snaps_forward_at_the_release() -> void:
	var idle := PlayerVisual.throw_pose(0.0, INF, false, _tuning)
	assert_bool(idle.is_equal_approx(Transform3D.IDENTITY)).is_true()
	var back := PlayerVisual.throw_pose(1.0, INF, false, _tuning)
	# +Z is forward: the head goes toward -Z in the windup, +Z at the release.
	assert_float((back.basis * Vector3.UP).z).is_less(-0.1)
	var through := PlayerVisual.throw_pose(0.0, 0.0, false, _tuning)
	assert_float((through.basis * Vector3.UP).z).is_greater(0.1)
	var settled := PlayerVisual.throw_pose(0.0, _tuning.throw_follow_s, false, _tuning)
	assert_bool(settled.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_a_left_hander_turns_the_other_way() -> void:
	var right := PlayerVisual.throw_pose(1.0, INF, false, _tuning)
	var left := PlayerVisual.throw_pose(1.0, INF, true, _tuning)
	assert_float((right.basis * Vector3.FORWARD).x * (left.basis * Vector3.FORWARD).x).is_less(0.0)
	assert_float((right.basis * Vector3.UP).z).is_equal_approx((left.basis * Vector3.UP).z, 0.0001)


func test_the_model_winds_up_and_drops_the_pose_on_a_cancel() -> void:
	var body := _player()
	var ball := auto_free(Ball.new()) as Ball
	add_child(ball)
	body.ball = ball
	var visual := _visual(body)
	visual._physics_process(1.0 / 60.0)
	ball.throw_started.emit(body, 0.15)
	assert_bool(visual.is_winding_up()).is_true()
	for i in 6:
		visual._physics_process(1.0 / 60.0)
	assert_float((visual._throw_pose.basis * Vector3.UP).z).is_less(-0.01)
	ball.throw_cancelled.emit(body)
	visual._physics_process(1.0 / 60.0)
	assert_bool(visual.is_winding_up()).is_false()
	assert_bool(visual._throw_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	ball.throw_started.emit(body, 0.15)
	ball.throw_released.emit(body)
	assert_bool(visual.is_winding_up()).is_false()
	assert_bool(visual.is_following_through()).is_true()


func test_a_cancelled_throw_from_the_stance_does_not_leave_the_body_turned() -> void:
	# Issue #439: a windup started from the pocket stance remembers its yaw. A sack
	# cancels the throw, and the body must go back to square, not stay at that yaw.
	var body := _player()
	var ball := auto_free(Ball.new()) as Ball
	add_child(ball)
	body.ball = ball
	var visual := _visual(body)
	visual._physics_process(1.0 / 60.0)
	visual._stance_yaw = -deg_to_rad(65.0)
	ball.throw_started.emit(body, 0.26)
	for i in 4:
		visual._physics_process(1.0 / 60.0)
	assert_bool(visual._throw_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()
	ball.throw_cancelled.emit(body)
	visual._physics_process(1.0 / 60.0)
	visual._physics_process(1.0 / 60.0)
	assert_bool(visual._throw_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	assert_float(visual._throw_start_yaw).is_equal(0.0)


# --- Action poses: dive, tackle/big-hit, strip, hit-react (#288) ---

func test_dive_pose_lays_the_player_forward_and_recovers_to_locomotion() -> void:
	var idle := PlayerVisual.dive_pose(0.0, _tuning)
	assert_bool(idle.is_equal_approx(Transform3D.IDENTITY)).is_true()
	var full := PlayerVisual.dive_pose(1.0, _tuning)
	# +Z is forward: pitching +75 deg tilts Vector3.UP strongly toward +Z.
	assert_float((full.basis * Vector3.UP).z).is_greater(0.9)
	assert_float(rad_to_deg(Vector3.UP.angle_to(full.basis * Vector3.UP))).is_equal_approx(_tuning.dive_pitch_deg, 0.05)

	var body := _player()
	var visual := _visual(body)
	# The coded dive and slide, the fallback without the carrier_dive clip (#737).
	visual._move_clips_ready[PlayerVisual.CARRIER_DIVE] = false
	body.carrier_moves.start_dive(Vector3(0.0, 0.0, 8.0))
	for i in 12:
		visual._physics_process(FRAME)
	assert_int(visual.current_action()).is_equal(PlayerVisual.Action.DIVE)
	assert_float((visual._action_pose.basis * Vector3.UP).z).is_greater(0.7)
	body.carrier_moves.reset()
	for i in 60:
		visual._physics_process(FRAME)
	assert_int(visual.current_action()).is_equal(PlayerVisual.Action.NONE)
	assert_bool(visual._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_tackle_big_hit_strip_and_hit_react_poses_peak_and_settle() -> void:
	var wrap := PlayerVisual.tackle_pose(_tuning.tackle_lunge_s * 0.25, Tackle.Attempt.WRAP, _tuning)
	var big := PlayerVisual.tackle_pose(_tuning.tackle_lunge_s * 0.25, Tackle.Attempt.BIG_HIT, _tuning)
	assert_float((wrap.basis * Vector3.UP).z).is_greater(0.3)
	assert_float((big.basis * Vector3.UP).z).is_greater((wrap.basis * Vector3.UP).z)
	assert_bool(PlayerVisual.tackle_pose(_tuning.tackle_lunge_s, Tackle.Attempt.WRAP, _tuning)
			.is_equal_approx(Transform3D.IDENTITY)).is_true()

	var right_strip := PlayerVisual.strip_pose(_tuning.strip_swipe_s * 0.25, false, _tuning)
	var left_strip := PlayerVisual.strip_pose(_tuning.strip_swipe_s * 0.25, true, _tuning)
	assert_float((right_strip.basis * Vector3.FORWARD).x * (left_strip.basis * Vector3.FORWARD).x).is_less(0.0)
	assert_bool(PlayerVisual.strip_pose(_tuning.strip_swipe_s, false, _tuning)
			.is_equal_approx(Transform3D.IDENTITY)).is_true()

	var react := PlayerVisual.hit_react_pose(_tuning.hit_react_s * 0.25, false, _tuning)
	var heavy := PlayerVisual.hit_react_pose(_tuning.hit_react_s * 0.25, true, _tuning)
	assert_float((react.basis * Vector3.UP).z).is_less(-0.2)
	assert_float((heavy.basis * Vector3.UP).z).is_less((react.basis * Vector3.UP).z)


func test_tackle_and_strip_signals_drive_visual_actions_and_return_to_none() -> void:
	var tackler := _player()
	var carrier := _player()
	var tackle := auto_free(Tackle.new()) as Tackle
	add_child(tackle)
	tackler.tackle = tackle
	carrier.tackle = tackle
	var tackler_vis := _visual(tackler)
	var carrier_vis := _visual(carrier)
	tackler_vis._physics_process(FRAME)
	carrier_vis._physics_process(FRAME)

	tackle.tackle_attempted.emit(carrier, tackler, Tackle.Attempt.BIG_HIT)
	assert_int(tackler_vis.current_action()).is_equal(PlayerVisual.Action.BIG_HIT)
	tackle.tackle_resolved.emit(carrier, tackler, Tackle.Outcome.BIG_HIT)
	assert_int(carrier_vis.current_action()).is_equal(PlayerVisual.Action.BIG_HIT_REACT)
	for i in 30:
		tackler_vis._physics_process(FRAME)
		carrier_vis._physics_process(FRAME)
	assert_int(tackler_vis.current_action()).is_equal(PlayerVisual.Action.NONE)
	assert_int(carrier_vis.current_action()).is_equal(PlayerVisual.Action.NONE)

	tackle.strip_attempted.emit(carrier, tackler)
	assert_int(tackler_vis.current_action()).is_equal(PlayerVisual.Action.STRIP)
	for i in 25:
		tackler_vis._physics_process(FRAME)
	assert_int(tackler_vis.current_action()).is_equal(PlayerVisual.Action.NONE)


func test_action_pose_tuning_is_validated() -> void:
	assert_array(_tuning.validate()).is_empty()
	for key: String in ["dive_pitch_deg", "tackle_pitch_deg", "big_hit_pitch_deg", "strip_twist_deg"]:
		var bad := _tuning.duplicate(true) as PlayerVisualTuning
		bad.set(key, 95.0)
		assert_array(bad.validate()).is_not_empty()
	for key: String in ["tackle_lunge_s", "strip_swipe_s", "hit_react_s"]:
		var bad := _tuning.duplicate(true) as PlayerVisualTuning
		bad.set(key, 0.0)
		assert_array(bad.validate()).is_not_empty()


# --- Head-first dive slide and wall-move polish (#389, #392) ---

func test_the_dive_holds_the_layout_and_skids_before_getting_up() -> void:
	assert_float(PlayerVisual.slide_blend(0.0, _tuning)).is_equal_approx(1.0, 0.0001)
	var mid := PlayerVisual.slide_blend(_tuning.dive_slide_s * 0.5, _tuning)
	assert_float(mid).is_between(0.2, 0.8)
	assert_float(PlayerVisual.slide_blend(_tuning.dive_slide_s, _tuning)).is_equal(0.0)
	assert_float(PlayerVisual.slide_blend(INF, _tuning)).is_equal(0.0)
	var flat := _tuning.duplicate(true) as PlayerVisualTuning
	flat.dive_slide_s = 0.0
	assert_float(PlayerVisual.slide_blend(0.0, flat)).is_equal(0.0)


func test_a_dive_lands_into_a_slide_then_stands_up() -> void:
	var body := _player()
	var visual := _visual(body)
	# The coded dive and slide, the fallback without the carrier_dive clip (#737).
	visual._move_clips_ready[PlayerVisual.CARRIER_DIVE] = false
	body.carrier_moves.start_dive(Vector3(0.0, 0.0, 8.0))
	for i in 12:
		visual._physics_process(FRAME)
	assert_int(visual.current_action()).is_equal(PlayerVisual.Action.DIVE)
	# The dive ends: the body is still laid out a moment later (the easing alone
	# would be nearly upright by now), then is back on its feet.
	body.carrier_moves.reset()
	for i in roundi(_tuning.dive_slide_s * 0.6 / FRAME):
		visual._physics_process(FRAME)
	assert_int(visual.current_action()).is_equal(PlayerVisual.Action.DIVE)
	assert_float((visual._action_pose.basis * Vector3.UP).z).is_greater(0.3)
	for i in roundi(_tuning.dive_slide_s / FRAME) + 30:
		visual._physics_process(FRAME)
	assert_int(visual.current_action()).is_equal(PlayerVisual.Action.NONE)
	assert_bool(visual._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_the_wall_bank_is_25_to_30_degrees_and_the_knees_alternate() -> void:
	assert_float(_tuning.wall_lean_deg).is_between(25.0, 30.0)
	var a := PlayerVisual.wall_run_pose(Vector3.RIGHT, 0.5 / _tuning.wall_step_hz, _tuning)
	var b := PlayerVisual.wall_run_pose(Vector3.RIGHT, 1.5 / _tuning.wall_step_hz, _tuning)
	# Consecutive steps roll to opposite sides about the body's forward axis.
	assert_float(a.basis.x.y - b.basis.x.y).is_greater(sin(deg_to_rad(_tuning.wall_knee_roll_deg)))
	# Each step is quick: a faster cadence than a walk and a visible bob.
	assert_float(_tuning.wall_step_hz).is_greater_equal(10.0)
	assert_float(_tuning.wall_step_bob_m).is_greater_equal(0.12)


func test_the_wall_kick_off_pushes_the_body_away_from_the_wall_and_settles() -> void:
	# The wall is on the -X side, so its normal (away from the wall) is +X.
	var start := PlayerVisual.spring_pose(0.0, _tuning, Vector3.RIGHT)
	assert_float(start.origin.x).is_equal_approx(_tuning.spring_kick_m, 0.0001)
	assert_float((start.basis * Vector3.UP).x).is_greater(0.2)
	var plain := PlayerVisual.spring_pose(0.0, _tuning)
	assert_float(plain.origin.length()).is_equal(0.0)
	var mid := PlayerVisual.spring_pose(_tuning.spring_s * 0.5, _tuning, Vector3.RIGHT)
	assert_float(mid.origin.x).is_between(0.0, start.origin.x)
	var done := PlayerVisual.spring_pose(_tuning.spring_s, _tuning, Vector3.RIGHT)
	assert_bool(done.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_a_wall_jump_starts_the_kick_off_away_from_that_wall() -> void:
	var body := _player()
	var visual := _visual(body)
	# The procedural kick-off is the fallback for a model without the clip (#517).
	visual._move_clips_ready[PlayerVisual.WALL_KICK_OFF_RIGHT] = false
	body.wall_moves.wall_normal = Vector3.RIGHT
	body.wall_jumped.emit()
	visual._physics_process(FRAME)
	assert_float(visual._wall_pose.origin.length()).is_greater(0.01)
	# The kick-off shifts the body along the wall's normal, whatever way it faces.
	var shift := body.global_basis * visual._wall_pose.origin
	assert_float(shift.normalized().dot(Vector3.RIGHT)).is_greater(0.9)


func test_dive_and_wall_polish_tuning_is_validated() -> void:
	for key: String in ["dive_slide_s", "spring_kick_m"]:
		var bad := _tuning.duplicate(true) as PlayerVisualTuning
		bad.set(key, -0.1)
		assert_array(bad.validate()).is_not_empty()
	var roll := _tuning.duplicate(true) as PlayerVisualTuning
	roll.wall_knee_roll_deg = 60.0
	assert_array(roll.validate()).is_not_empty()
	var kick := _tuning.duplicate(true) as PlayerVisualTuning
	kick.spring_kick_deg = 95.0
	assert_array(kick.validate()).is_not_empty()


# --- Full QB throw motion and Style trick throws (#388) ---

func test_the_whole_throw_motion_takes_about_seven_tenths_of_a_second() -> void:
	var ball := load("res://data/rules/ball_tuning.tres") as BallTuning
	assert_float(ball.throw_windup_s).is_greater_equal(0.35)
	var total := ball.throw_windup_s + _tuning.throw_follow_s
	assert_float(total).is_between(0.65, 0.85)
	assert_array(_tuning.validate()).is_empty()


func test_the_body_turns_toward_the_target_while_planting_then_cocks_back() -> void:
	var yaw := deg_to_rad(40.0)
	var target_dir := Vector3(sin(yaw), 0.0, cos(yaw))
	# Early in the windup (planting) the front (+X) shoulder turns toward the target,
	# without cocking back yet.
	var plant := PlayerVisual.throw_pose(_tuning.throw_plant_share, INF, false, _tuning, yaw)
	var front_shoulder := plant.basis * Vector3.RIGHT
	assert_float(front_shoulder.dot(target_dir)).is_greater(0.5)
	assert_float((plant.basis * Vector3.UP).dot(target_dir)).is_greater(-0.05)
	# At the top of the windup he leans back away from the target.
	var top := PlayerVisual.throw_pose(1.0, INF, false, _tuning, yaw)
	assert_float((top.basis * Vector3.UP).dot(target_dir)).is_less(-0.1)


func test_the_cock_rolls_the_shoulders_and_a_left_hander_mirrors_it() -> void:
	var right := PlayerVisual.throw_pose(1.0, INF, false, _tuning)
	var left := PlayerVisual.throw_pose(1.0, INF, true, _tuning)
	assert_float((right.basis * Vector3.UP).x * (left.basis * Vector3.UP).x).is_less(0.0)
	assert_float(absf((right.basis * Vector3.UP).x)).is_greater(0.02)


func test_behind_the_back_wraps_the_chest_further_than_a_plain_throw() -> void:
	var plain := PlayerVisual.throw_pose(1.0, INF, false, _tuning)
	var trick := PlayerVisual.throw_pose(1.0, INF, false, _tuning, 0.0, PlayerVisual.Trick.BEHIND_BACK)
	var plain_turn := absf(Vector3.BACK.signed_angle_to(plain.basis * Vector3.BACK, Vector3.UP))
	var trick_turn := absf(Vector3.BACK.signed_angle_to(trick.basis * Vector3.BACK, Vector3.UP))
	assert_float(rad_to_deg(trick_turn)).is_greater(rad_to_deg(plain_turn) + 20.0)
	assert_float(rad_to_deg(trick_turn)).is_greater(35.0 + _tuning.behind_back_twist_deg - 5.0)


func test_through_the_legs_folds_forward_then_snaps_up_at_the_release() -> void:
	var fold := PlayerVisual.throw_pose(1.0, INF, false, _tuning, 0.0, PlayerVisual.Trick.THROUGH_LEGS)
	assert_float(rad_to_deg(Vector3.UP.angle_to(fold.basis * Vector3.UP))).is_equal_approx(_tuning.through_legs_pitch_deg, 0.5)
	assert_float((fold.basis * Vector3.UP).z).is_greater(0.7)
	var release := PlayerVisual.throw_pose(0.0, 0.0, false, _tuning, 0.0, PlayerVisual.Trick.THROUGH_LEGS)
	assert_float(rad_to_deg(Vector3.UP.angle_to(release.basis * Vector3.UP))).is_less(_tuning.throw_follow_deg + 1.0)
	var settled := PlayerVisual.throw_pose(0.0, _tuning.throw_follow_s, false, _tuning, 0.0, PlayerVisual.Trick.THROUGH_LEGS)
	assert_bool(settled.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_the_trick_depends_on_which_side_the_target_is() -> void:
	# A right-hander's hand is on the -X side: a target there goes through the legs,
	# one across his body goes behind the back. A left-hander is the mirror.
	assert_int(PlayerVisual.trick_for(Vector3(-1, 0, 0.2), false)).is_equal(PlayerVisual.Trick.THROUGH_LEGS)
	assert_int(PlayerVisual.trick_for(Vector3(1, 0, 0.2), false)).is_equal(PlayerVisual.Trick.BEHIND_BACK)
	assert_int(PlayerVisual.trick_for(Vector3(1, 0, 0.2), true)).is_equal(PlayerVisual.Trick.THROUGH_LEGS)
	assert_int(PlayerVisual.trick_for(Vector3(-1, 0, 0.2), true)).is_equal(PlayerVisual.Trick.BEHIND_BACK)


func test_the_model_takes_its_aim_and_trick_from_the_ball_signals() -> void:
	var body := _player()
	var ball := auto_free(Ball.new()) as Ball
	add_child(ball)
	body.ball = ball
	var visual := _visual(body)
	visual._physics_process(FRAME)
	# A plain throw to the body's +X side (right-hander: across his body).
	ball.throw_started.emit(body, 0.15)
	ball.throw_aimed.emit(body, Vector3.RIGHT, false)
	assert_float(visual._aim_yaw).is_greater(1.0)
	assert_int(visual._trick).is_equal(PlayerVisual.Trick.NONE)
	ball.throw_started.emit(body, 0.15)
	ball.throw_aimed.emit(body, Vector3.RIGHT, true)
	assert_int(visual._trick).is_equal(PlayerVisual.Trick.BEHIND_BACK)
	# A new throw forgets the old trick, and another body's throw is ignored.
	ball.throw_started.emit(body, 0.15)
	assert_int(visual._trick).is_equal(PlayerVisual.Trick.NONE)
	var other := Node3D.new()
	add_child(other)
	ball.throw_aimed.emit(other, Vector3.LEFT, true)
	other.free()
	assert_int(visual._trick).is_equal(PlayerVisual.Trick.NONE)


func test_throw_motion_tuning_is_validated() -> void:
	for key: String in ["throw_plant_share"]:
		for bad_value: float in [0.0, 1.0]:
			var bad := _tuning.duplicate(true) as PlayerVisualTuning
			bad.set(key, bad_value)
			assert_array(bad.validate()).is_not_empty()
	for key: String in ["throw_cock_roll_deg", "behind_back_twist_deg", "behind_back_roll_deg", "through_legs_pitch_deg"]:
		var bad := _tuning.duplicate(true) as PlayerVisualTuning
		bad.set(key, 95.0)
		assert_array(bad.validate()).is_not_empty()



## Issue #394: flair on the visual.
func _flair_hip_shift(v: PlayerVisual) -> float:
	return (v._flair_pose * Vector3(0.3, 1.7, 0.2)).distance_to(Vector3(0.3, 1.7, 0.2))


## Takes authored clips out of the library, as if their files were missing, so a
## test drives the coded FlairPose fallback (#738's clips play instead when present;
## player_visual_celebrate_clips_test.gd covers that side).
func _take_out_clips(v: PlayerVisual, clips: Array[StringName]) -> void:
	var lib := v.animation_player.get_animation_library(&"")
	for clip in clips:
		if lib.has_animation(clip):
			lib.remove_animation(clip)
		v._move_clips_ready.erase(clip)


func test_a_celebration_plays_then_ends_and_eases_the_run_out() -> void:
	var body := _player()
	var v := _visual(body)
	_take_out_clips(v, [PlayerVisual.CELEBRATE_SPIKE, PlayerVisual.CELEBRATE_BACKFLIP,
			PlayerVisual.CELEBRATE_ARCADE_POSE])
	assert_bool(v.is_in_flair()).is_false()
	body.celebrate()
	v._step_flair(0.5)
	assert_bool(v.is_in_flair()).is_true()
	assert_float(_flair_hip_shift(v)).is_greater(0.05)
	v._step_flair(v.flair.celebration_s)
	assert_bool(v.is_in_flair()).is_false()
	assert_float(_flair_hip_shift(v)).is_equal(0.0)


func test_a_taunt_plays_on_the_taunt_signal_and_ends_with_its_duration() -> void:
	var body := _player()
	var v := _visual(body)
	_take_out_clips(v, [PlayerVisual.TAUNT_HIGH_STEP])
	body.carrier_moves.start_taunt()
	body.taunted.emit()
	v._step_flair(0.1)
	assert_bool(v.is_in_flair()).is_true()
	assert_float(_flair_hip_shift(v)).is_greater(0.0)
	v._step_flair(body.carrier_tuning.taunt_duration_s)
	assert_bool(v.is_in_flair()).is_false()


func test_a_style_run_blends_in_while_held_and_out_after() -> void:
	var body := _player()
	var v := _visual(body)
	body._style_run = true
	v._step_flair(v.flair.style_run_blend_s * 2.0)
	assert_float(v._style_run_blend).is_equal(1.0)
	assert_bool(v.is_in_flair()).is_false()
	body._style_run = false
	v._step_flair(v.flair.style_run_blend_s * 2.0)
	assert_float(v._style_run_blend).is_equal(0.0)


func test_teammates_pick_different_flair_by_roster_index() -> void:
	var a := _visual(_player())
	var b := _visual(_player())
	a.controller.roster_index = 0
	b.controller.roster_index = 1
	assert_int(a._pick(a.flair.celebration_order)).is_not_equal(b._pick(b.flair.celebration_order))


## Review of #412: a cancelled taunt stops, and leaving and re-entering the tree is safe.
func test_a_cancelled_taunt_stops_the_visual() -> void:
	var body := _player()
	var v := _visual(body)
	body.carrier_moves.start_taunt()
	body.taunted.emit()
	v._step_flair(0.1)
	assert_bool(v.is_in_flair()).is_true()
	body.carrier_moves.reset()
	v._step_flair(0.01)
	assert_bool(v.is_in_flair()).is_false()


func test_the_visual_can_leave_the_tree_twice_without_errors() -> void:
	var body := _player()
	var v := _visual(body)
	body.remove_child(v)
	body.add_child(v)
	body.remove_child(v)
	assert_bool(body.taunted.is_connected(v._on_taunted)).is_false()
	body.add_child(v)


# --- Line play (issue #393) ---

func test_line_play_tuning_is_valid_and_catches_bad_values() -> void:
	assert_array(_tuning.validate()).is_empty()
	var bad := _tuning.duplicate() as PlayerVisualTuning
	bad.swim_s = 0.0
	bad.knockdown_pitch_deg = 95.0
	bad.power_lunge_m = -1.0
	assert_int(bad.validate().size()).is_greater_equal(3)


func test_lockup_pitches_the_blocker_forward_and_drops_the_defender() -> void:
	assert_bool(PlayerVisual.lockup_pose(0.0, true, _tuning).is_equal_approx(Transform3D.IDENTITY)).is_true()
	var blocker := PlayerVisual.lockup_pose(1.0, true, _tuning)
	var defender := PlayerVisual.lockup_pose(1.0, false, _tuning)
	var hips := Vector3(0.0, _tuning.pivot_height_m, 0.0)
	# The poses turn about the hips: the head goes forward, the hips only shift.
	assert_float((blocker.basis * Vector3.UP).z).is_greater(0.1)
	assert_float((blocker * Vector3(0.0, 1.7, 0.0)).z).is_greater(0.2)
	assert_float((blocker * hips).z).is_equal_approx(_tuning.lockup_punch_m, 0.001)
	# The defender drives lower and harder than the blocker.
	assert_float((defender.basis * Vector3.UP).z).is_greater((blocker.basis * Vector3.UP).z)
	assert_float((defender * hips).y).is_equal_approx(hips.y - _tuning.lockup_defender_drop_m, 0.001)
	# Half way in is half way there.
	assert_float((PlayerVisual.lockup_pose(0.5, false, _tuning) * hips).y).is_greater((defender * hips).y)


func test_each_shed_move_has_its_own_shape_and_ends_at_rest() -> void:
	for move: int in [Blocking.ShedMove.SWIM, Blocking.ShedMove.RIP, Blocking.ShedMove.POWER]:
		var dur := PlayerVisual.shed_duration(move, _tuning)
		assert_float(dur).is_greater(0.0)
		assert_bool(PlayerVisual.shed_pose(move, dur, 1.0, _tuning).is_equal_approx(Transform3D.IDENTITY)).is_true()
		assert_bool(PlayerVisual.shed_pose(move, dur * 0.25, 1.0, _tuning).is_equal_approx(Transform3D.IDENTITY)).is_false()
	var swim_r := PlayerVisual.shed_pose(Blocking.ShedMove.SWIM, _tuning.swim_s * 0.25, 1.0, _tuning)
	var swim_l := PlayerVisual.shed_pose(Blocking.ShedMove.SWIM, _tuning.swim_s * 0.25, -1.0, _tuning)
	assert_float(swim_r.origin.x).is_greater(0.0)
	assert_float(swim_l.origin.x).is_less(0.0)
	var hips := Vector3(0.0, _tuning.pivot_height_m, 0.0)
	var rip := PlayerVisual.shed_pose(Blocking.ShedMove.RIP, _tuning.rip_s * 0.25, 1.0, _tuning)
	assert_float((rip * hips).y).is_less(hips.y - 0.1)
	var power := PlayerVisual.shed_pose(Blocking.ShedMove.POWER, _tuning.power_s * 0.25, 1.0, _tuning)
	assert_float((power * hips).z).is_equal_approx(_tuning.power_lunge_m, 0.001)
	assert_float(absf((power * hips).x)).is_less(0.001)


func test_knockdown_falls_backward_holds_then_gets_up() -> void:
	assert_bool(PlayerVisual.knockdown_pose(-1.0, -1.0, _tuning).is_equal_approx(Transform3D.IDENTITY)).is_true()
	var down := PlayerVisual.knockdown_pose(_tuning.knockdown_fall_s, -1.0, _tuning)
	var hips := Vector3(0.0, _tuning.pivot_height_m, 0.0)
	assert_float((down.basis * Vector3.UP).z).is_less(-0.9)
	assert_float((down * hips).y).is_equal_approx(hips.y - _tuning.knockdown_drop_m, 0.001)
	# Holding down longer does not move him further.
	var held := PlayerVisual.knockdown_pose(5.0, -1.0, _tuning)
	assert_bool(held.is_equal_approx(down)).is_true()
	# Getting up eases back to standing.
	var rising := PlayerVisual.knockdown_pose(-1.0, _tuning.knockdown_getup_s * 0.5, _tuning)
	assert_float((rising.basis * Vector3.UP).z).is_greater((down.basis * Vector3.UP).z)
	assert_bool(PlayerVisual.knockdown_pose(-1.0, _tuning.knockdown_getup_s, _tuning).is_equal_approx(
			Transform3D.IDENTITY)).is_true()


func test_a_hurdled_tackler_falls_forward_not_backward() -> void:
	var back := PlayerVisual.knockdown_pose(_tuning.knockdown_fall_s, -1.0, _tuning)
	var forward := PlayerVisual.knockdown_pose(_tuning.knockdown_fall_s, -1.0, _tuning, true)
	assert_float((forward.basis * Vector3.UP).z).is_greater(0.9)
	assert_float((back.basis * Vector3.UP).z).is_less(-0.9)
	var hips := Vector3(0.0, _tuning.pivot_height_m, 0.0)
	assert_float((forward * hips).z).is_equal_approx(_tuning.knockdown_back_m, 0.001)
	assert_float((back * hips).z).is_equal_approx(-_tuning.knockdown_back_m, 0.001)
	assert_float((forward * hips).y).is_equal_approx((back * hips).y, 0.001)


## A blocker and a defender on one Tackle/Blocking pair, visuals ticked once so they connect.
func _line_pair() -> Dictionary:
	var blocker := _player()
	var defender := _player()
	var tackle := auto_free(Tackle.new()) as Tackle
	var blocking := auto_free(Blocking.new()) as Blocking
	add_child(tackle)
	add_child(blocking)
	tackle.blocking = blocking
	blocker.tackle = tackle
	defender.tackle = tackle
	blocker.global_position = Vector3.ZERO
	defender.global_position = Vector3(0.0, 0.0, 0.8)
	var pair := {"blocker": blocker, "defender": defender, "blocking": blocking,
			"bv": _visual(blocker), "dv": _visual(defender)}
	(pair["bv"] as PlayerVisual)._physics_process(FRAME)
	(pair["dv"] as PlayerVisual)._physics_process(FRAME)
	return pair


func test_a_held_block_locks_both_bodies_up_and_a_play_ending_releases_them() -> void:
	var pair := _line_pair()
	var blocking: Blocking = pair["blocking"]
	var bv: PlayerVisual = pair["bv"]
	var dv: PlayerVisual = pair["dv"]
	var blockers: Array[PlayerController] = [pair["blocker"]]
	var defenders: Array[PlayerController] = [pair["defender"]]
	blocking.step(FRAME, blockers, defenders, Vector3(0, 0, -20))
	assert_bool(blocking.is_held(pair["defender"])).is_true()
	for i in 20:
		bv._physics_process(FRAME)
		dv._physics_process(FRAME)
	assert_bool(bv.is_in_line_play()).is_true()
	assert_bool(dv.is_in_line_play()).is_true()
	if bv._lockup_clip() != &"":
		# The authored lockup clips carry the lean, so the code pose stays out.
		assert_str(String(bv._lockup_clip())).is_equal(String(PlayerVisual.BLOCK_ENGAGE_BLOCKER))
		assert_str(String(dv._lockup_clip())).is_equal(String(PlayerVisual.BLOCK_ENGAGE_DEFENDER))
		assert_bool(bv._line_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
		assert_bool(dv._line_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	else:
		# The defender sits lower than the blocker in the code lockup.
		var hips := Vector3(0.0, _tuning.pivot_height_m, 0.0)
		assert_float((dv._line_pose * hips).y).is_less((bv._line_pose * hips).y)
	assert_float(bv._hands_weight).is_greater(0.5)
	blocking.release_all()
	var held := bv._hands_weight
	bv._physics_process(FRAME)
	# The arms ease off the chest instead of snapping (#730).
	assert_float(bv._hands_weight).is_between(held * 0.5, held - 0.001)
	for i in 20:
		bv._physics_process(FRAME)
		dv._physics_process(FRAME)
	assert_float(bv._hands_weight).is_equal(0.0)
	assert_bool(bv.is_in_line_play()).is_false()
	assert_bool(dv.is_in_line_play()).is_false()


func test_a_shed_signal_plays_the_move_on_the_defender_only() -> void:
	var pair := _line_pair()
	var blocking: Blocking = pair["blocking"]
	var bv: PlayerVisual = pair["bv"]
	var dv: PlayerVisual = pair["dv"]
	blocking.shed_move.emit(pair["blocker"], pair["defender"], Blocking.ShedMove.SWIM, false)
	assert_bool(dv.is_in_line_play()).is_true()
	assert_bool(bv.is_in_line_play()).is_false()
	for i in int(_tuning.swim_s / FRAME) + 3:
		dv._physics_process(FRAME)
	assert_bool(dv.is_in_line_play()).is_false()


func test_a_power_knockdown_lays_the_blocker_out_until_he_is_up() -> void:
	var pair := _line_pair()
	var blocking: Blocking = pair["blocking"]
	var bv: PlayerVisual = pair["bv"]
	blocking.tuning = blocking.tuning.duplicate()
	blocking.tuning.shed_power_chance = 1.0
	blocking.tuning.power_down_s = 0.5
	# The coded fall is the fallback for a model without the clip (#517).
	bv._move_clips_ready[PlayerVisual.KNOCKDOWN_FALL] = false
	bv._move_clips_ready[PlayerVisual.GET_UP] = false
	blocking._roll_shed_move(pair["blocker"], pair["defender"])
	assert_bool(blocking.is_downed(pair["blocker"])).is_true()
	for i in 30:
		bv._physics_process(FRAME)
	assert_float((bv._line_pose.basis * Vector3.UP).z).is_less(-0.9)
	blocking._tick_downed(1.0)
	assert_bool(blocking.is_downed(pair["blocker"])).is_false()
	for i in int(_tuning.knockdown_getup_s / FRAME) + 5:
		bv._physics_process(FRAME)
	assert_bool(bv.is_in_line_play()).is_false()


## Review of #409: the shed side is the defender's own side, so it flips with his facing.
func test_the_shed_side_follows_the_defenders_facing_not_world_x() -> void:
	var pair := _line_pair()
	var dv: PlayerVisual = pair["dv"]
	var defender: PlayerController = pair["defender"]
	var blocker: PlayerController = pair["blocker"]
	defender.global_position = Vector3(0.5, 0.0, 0.8)
	defender.global_rotation = Vector3.ZERO
	dv._on_shed_move(blocker, defender, Blocking.ShedMove.SWIM, false)
	var facing_forward: float = dv._shed_side
	defender.global_rotation = Vector3(0.0, PI, 0.0)
	dv._on_shed_move(blocker, defender, Blocking.ShedMove.SWIM, false)
	assert_float(dv._shed_side).is_equal(-facing_forward)

# --- Upfield pocket facing & bone-level ThrowMotion (#418) ---

func test_pocket_dropback_keeps_qb_facing_upfield() -> void:
	var bus: Node = auto_free((load("res://scripts/autoload/events.gd") as GDScript).new())
	var ball := auto_free((load("res://scenes/match/ball.tscn") as PackedScene).instantiate()) as Ball
	ball.events = bus
	ball.team = 0
	ball.human_team = 0
	ball.arena = load("res://data/arenas/capsule_7v7.tres")
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)
	var body := _player()
	body.is_qb = true
	body.ball = ball
	var catcher := BallCatcher.new()
	catcher.team = 0
	body.add_child(catcher)
	for dir: int in [1, -1]:
		ball.attack_dir = dir
		ball.line_of_scrimmage_z = 0.0
		body.global_position = Vector3(0.0, 0.0, -5.0 * float(dir))
		bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
		ball.give_to(catcher)
		bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
		assert_bool(ball.accepts_pass_input()).is_true()
		# Dropping back away from upfield should keep the QB facing upfield.
		body.move_command = Vector3(0.0, 0.0, -float(dir))
		# Facing eases toward its target (#498), so give it time to settle.
		for i in 40:
			body.physics_step(FRAME)
		var expected_yaw := 0.0 if dir == 1 else PI
		assert_float(absf(wrapf(body.rotation.y - expected_yaw, -PI, PI))).is_less(0.01)


func test_cpu_qb_faces_upfield_and_non_qb_carrier_faces_run_direction() -> void:
	var bus: Node = auto_free((load("res://scripts/autoload/events.gd") as GDScript).new())
	var ball := auto_free((load("res://scenes/match/ball.tscn") as PackedScene).instantiate()) as Ball
	ball.events = bus
	ball.team = 0
	ball.human_team = -1
	ball.arena = load("res://data/arenas/capsule_7v7.tres")
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)

	var qb := _player()
	qb.is_qb = true
	qb.ball = ball
	var qb_catcher := BallCatcher.new()
	qb_catcher.team = 0
	qb.add_child(qb_catcher)

	var rb := _player()
	rb.is_qb = false
	rb.ball = ball
	var rb_catcher := BallCatcher.new()
	rb_catcher.team = 0
	rb.add_child(rb_catcher)

	ball.attack_dir = 1
	ball.line_of_scrimmage_z = 0.0
	qb.global_position = Vector3(0.0, 0.0, -5.0)
	rb.global_position = Vector3(0.0, 0.0, -5.0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	ball.give_to(qb_catcher)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	# CPU QB dropping back behind LOS still faces upfield (+Z, yaw 0).
	qb.move_command = Vector3(0.0, 0.0, -1.0)
	for i in 20:
		qb.physics_step(FRAME)
	assert_float(absf(wrapf(qb.rotation.y - 0.0, -PI, PI))).is_less(0.01)

	# RB on a sweep behind LOS faces his run direction (-X, yaw -PI/2), not upfield.
	ball.give_to(rb_catcher)
	rb.move_command = Vector3(-1.0, 0.0, 0.0)
	for i in 20:
		rb.physics_step(FRAME)
	var expected_rb_yaw := atan2(-1.0, 0.0)
	assert_float(absf(wrapf(rb.rotation.y - expected_rb_yaw, -PI, PI))).is_less(0.05)


func test_human_qb_lateral_scramble_behind_los_faces_run_direction() -> void:
	var bus: Node = auto_free((load("res://scripts/autoload/events.gd") as GDScript).new())
	var ball := auto_free((load("res://scenes/match/ball.tscn") as PackedScene).instantiate()) as Ball
	ball.events = bus
	ball.team = 0
	ball.human_team = 0
	ball.arena = load("res://data/arenas/capsule_7v7.tres")
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)
	var body := _player()
	body.human_controlled = true
	body.is_qb = true
	body.ball = ball
	var catcher := BallCatcher.new()
	catcher.team = 0
	body.add_child(catcher)
	ball.attack_dir = 1
	ball.line_of_scrimmage_z = 0.0
	body.global_position = Vector3(0.0, 0.0, -5.0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	ball.give_to(catcher)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)

	# Running laterally (>45 deg from upfield) with turbo behind LOS releases the
	# pocket facing lock; without turbo he shuffles square (#704).
	Input.action_press(&"move_right")
	Input.action_press(&"turbo")
	for i in 20:
		body.physics_step(FRAME)
	Input.action_release(&"turbo")
	Input.action_release(&"move_right")
	var flat_vel := Vector3(body.velocity.x, 0.0, body.velocity.z)
	assert_float(flat_vel.length()).is_greater(PlayerController.FACING_MIN_MPS)
	var expected_yaw := atan2(flat_vel.x, flat_vel.z)
	assert_float(absf(wrapf(body.rotation.y - expected_yaw, -PI, PI))).is_less(0.05)


## A human QB dropping back, straight or diagonal, with or without turbo pressed,
## keeps facing upfield (#418). The turbo bar is not the button: a non-empty bar
## must not release the lock.
## #704: straight back without turbo keeps him square for the skip drop; turbo, or
## a pull back well off straight back, turns him to face his run.
func test_human_qb_dropback_faces_upfield_only_straight_back_without_turbo() -> void:
	var cases := [
		[[&"move_down"], false, true],
		[[&"move_down"], true, false],
		[[&"move_down", &"move_right"], false, false],
		[[&"move_down", &"move_right"], true, false],
	]
	for c: Array in cases:
		var bus: Node = auto_free((load("res://scripts/autoload/events.gd") as GDScript).new())
		var ball := auto_free((load("res://scenes/match/ball.tscn") as PackedScene).instantiate()) as Ball
		ball.events = bus
		ball.team = 0
		ball.human_team = 0
		ball.arena = load("res://data/arenas/capsule_7v7.tres")
		add_child(ball)
		ball.set_physics_process(false)
		ball.set_process(false)
		var body := _player()
		body.human_controlled = true
		body.is_qb = true
		body.ball = ball
		var catcher := BallCatcher.new()
		catcher.team = 0
		body.add_child(catcher)
		ball.attack_dir = 1
		ball.line_of_scrimmage_z = 0.0
		body.global_position = Vector3(0.0, 0.0, -5.0)
		bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
		ball.give_to(catcher)
		bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
		assert_float(body.get_turbo()).is_greater(0.0)
		for action: StringName in c[0]:
			Input.action_press(action)
		if c[1]:
			Input.action_press(&"turbo")
		for i in 25:
			body.physics_step(FRAME)
		for action: StringName in c[0]:
			Input.action_release(action)
		Input.action_release(&"turbo")
		assert_float(body.velocity.z).is_less(-PlayerController.FACING_MIN_MPS)
		if c[2]:
			assert_float(absf(wrapf(body.rotation.y, -PI, PI))).is_less(0.01)
		else:
			var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
			assert_float(absf(wrapf(body.rotation.y - atan2(flat.x, flat.z), -PI, PI))).is_less(0.05)


## Turbo pressed and running forward past the angle does turn him to face his run.
func test_human_qb_turbo_run_upfield_diagonal_faces_run_direction() -> void:
	var bus: Node = auto_free((load("res://scripts/autoload/events.gd") as GDScript).new())
	var ball := auto_free((load("res://scenes/match/ball.tscn") as PackedScene).instantiate()) as Ball
	ball.events = bus
	ball.team = 0
	ball.human_team = 0
	ball.arena = load("res://data/arenas/capsule_7v7.tres")
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)
	var body := _player()
	body.human_controlled = true
	body.is_qb = true
	body.ball = ball
	var catcher := BallCatcher.new()
	catcher.team = 0
	body.add_child(catcher)
	ball.attack_dir = 1
	ball.line_of_scrimmage_z = 0.0
	body.global_position = Vector3(0.0, 0.0, -5.0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	ball.give_to(catcher)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	Input.action_press(&"move_up")
	Input.action_press(&"move_right")
	Input.action_press(&"turbo")
	# Facing eases toward the run direction (#498), so give it time to settle.
	for i in 30:
		body.physics_step(FRAME)
	Input.action_release(&"move_up")
	Input.action_release(&"move_right")
	Input.action_release(&"turbo")
	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	assert_float(flat.length()).is_greater(PlayerController.FACING_MIN_MPS)
	assert_float(absf(wrapf(body.rotation.y - atan2(flat.x, flat.z), -PI, PI))).is_less(0.05)


## A QB holding the ball behind the line, live, attacking +Z (#654): [body, ball, bus].
func _pocket_qb(human: bool) -> Array:
	var bus: Node = auto_free((load("res://scripts/autoload/events.gd") as GDScript).new())
	var ball := auto_free((load("res://scenes/match/ball.tscn") as PackedScene).instantiate()) as Ball
	ball.events = bus
	ball.team = 0
	ball.human_team = 0 if human else -1
	ball.arena = load("res://data/arenas/capsule_7v7.tres")
	add_child(ball)
	ball.set_physics_process(false)
	ball.set_process(false)
	var body := _player()
	body.human_controlled = human
	body.is_qb = true
	body.ball = ball
	var catcher := BallCatcher.new()
	catcher.team = 0
	body.add_child(catcher)
	ball.attack_dir = 1
	ball.line_of_scrimmage_z = 0.0
	body.global_position = Vector3(0.0, 0.0, -5.0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	ball.give_to(catcher)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	return [body, ball, bus]


## Redraws the held ball until a change of grip has finished easing in
## (Ball.carry_grip_blend_s).
func _settle_grip(ball: Ball) -> void:
	for i in ceili(ball.tuning.carry_grip_blend_s * Engine.physics_ticks_per_second) + 2:
		ball._update_held_mesh()


## Steps the body and its model together, as a live frame does.
func _step_with_visual(body: PlayerController, frames: int) -> void:
	var visual := _visual(body)
	for i in frames:
		body.physics_step(FRAME)
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)


func _facing_error(body: PlayerController, yaw: float) -> float:
	return absf(wrapf(body.rotation.y - yaw, -PI, PI))


## #654: a human QB who took the stick (his drop is cancelled, so drop_progress is 1)
## and backs up in the pocket faces upfield and backpedals with the dropback clip,
## not the forward run clip (the moonwalk). Running upfield again goes back to the run.
func test_human_qb_backing_up_after_his_drop_backpedals_instead_of_moonwalking() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	body.drop_steps = 5
	body.drop_progress = 1.0
	assert_bool(visual.is_dropping_back()).is_false()
	Input.action_press(&"move_down")
	_step_with_visual(body, 30)
	Input.action_release(&"move_down")
	assert_float(body.velocity.z).is_less(-PlayerController.FACING_MIN_MPS)
	assert_float(_facing_error(body, 0.0)).is_less(0.01)
	assert_bool(visual.is_pocket_backpedaling()).is_true()
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_DROPBACK))
	assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
			.is_equal(String(PlayerVisual.QB_DROPBACK))

	Input.action_press(&"move_up")
	_step_with_visual(body, 40)
	Input.action_release(&"move_up")
	assert_float(body.velocity.z).is_greater(PlayerController.FACING_MIN_MPS)
	assert_bool(visual.is_pocket_backpedaling()).is_false()
	# #704: stepping up he runs with the ball kept up by his ear.
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_POCKET_MOVE))


## #654: a CPU QB rolling out sideways behind the line faces his run, like a human
## QB, instead of crab-walking while he faces upfield.
func test_cpu_qb_rolling_out_sideways_faces_his_run() -> void:
	var body := _pocket_qb(false)[0] as PlayerController
	body.move_command = Vector3(1.0, 0.0, 0.0)
	_step_with_visual(body, 40)
	assert_bool(body.is_pocket_locked()).is_true()
	assert_bool(body.is_pocket_scrambling()).is_true()
	assert_float(_facing_error(body, atan2(1.0, 0.0))).is_less(0.05)
	# #704: a scramble behind the line runs with the ball kept high.
	assert_str(String(_visual(body).active_move_clip())).is_equal(String(PlayerVisual.QB_POCKET_MOVE))


## #654: once scrambling sideways, a run that drifts a little back of square keeps
## facing the run (no 90-degree flip back upfield at the edge); only a clear pull
## back past the relock angle turns him upfield again, onto the backpedal.
func test_pocket_scramble_holds_through_a_slight_drift_back_and_relocks_on_a_clear_pull() -> void:
	var body := _pocket_qb(false)[0] as PlayerController
	body.move_command = Vector3(1.0, 0.0, 0.0)
	_step_with_visual(body, 40)
	assert_bool(body.is_pocket_scrambling()).is_true()

	body.move_command = Vector3(1.0, 0.0, -0.1).normalized()
	_step_with_visual(body, 40)
	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	assert_float(flat.normalized().dot(Vector3.BACK)).is_less(PlayerController.POCKET_BACKWARD_DOT)
	assert_bool(body.is_pocket_scrambling()).is_true()
	assert_float(_facing_error(body, atan2(flat.x, flat.z))).is_less(0.05)

	# #704: back inside the back window (straight back, leaned toward his right).
	body.move_command = Vector3(-0.15, 0.0, -1.0).normalized()
	_step_with_visual(body, 40)
	assert_bool(body.is_pocket_scrambling()).is_false()
	assert_float(_facing_error(body, 0.0)).is_less(0.01)
	assert_str(String(_visual(body).active_move_clip())).is_equal(String(PlayerVisual.QB_DROPBACK))


## #654: the scramble release never carries over to the next snap.
func test_pocket_scramble_is_cleared_when_the_play_ends() -> void:
	var body := _pocket_qb(false)[0] as PlayerController
	body.move_command = Vector3(1.0, 0.0, 0.0)
	_step_with_visual(body, 40)
	assert_bool(body.is_pocket_scrambling()).is_true()
	# The body listens on the match bus it was built with (the Events autoload here).
	body._on_match_phase_changed(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_bool(body.is_pocket_scrambling()).is_false()


## #654: the procedural drop footwork is a fallback only. While the authored
## qb_dropback clip plays, DropbackMotion does not pose the hips on top of it.
func test_dropback_footwork_does_not_pose_over_the_authored_clip() -> void:
	var body := _player()
	var visual := _visual(body)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var hips := skeleton.find_bone(DropbackMotion.HIPS_BONE)
	body.drop_steps = 7
	body.drop_progress = 0.25
	for i in 10:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_DROPBACK))
	assert_bool(visual.dropback_motion.is_active()).is_true()
	visual.animation_tree.advance(0.0)
	var with_footwork := skeleton.get_bone_pose_rotation(hips)
	visual.dropback_motion.step(0.0, false, 0, false, visual.drop)
	visual.animation_tree.advance(0.0)
	assert_float(with_footwork.angle_to(skeleton.get_bone_pose_rotation(hips))).is_less(0.001)


## #654: on a model without the dropback clip, a pocket backpedal after the drop
## falls back to the coded footwork, and the run clip holds still under it.
func test_pocket_backpedal_without_the_clip_uses_the_coded_footwork() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	visual._move_clips_ready[PlayerVisual.QB_DROPBACK] = false
	Input.action_press(&"move_down")
	_step_with_visual(body, 30)
	Input.action_release(&"move_down")
	assert_bool(visual.is_pocket_backpedaling()).is_true()
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual.dropback_motion.is_active()).is_true()
	assert_float(visual.blend_position).is_equal(0.0)


func test_backpedal_tuning_defaults_are_valid_and_bad_values_are_caught() -> void:
	assert_array(Array(QBDropTuning.new().validate())).is_empty()
	assert_array(Array(PlayerVisual.DEFAULT_DROP.validate())).is_empty()
	var bad := QBDropTuning.new()
	bad.backpedal_cos = 0.5
	bad.backpedal_clip_base_mps = 0.0
	bad.backpedal_max_scale = 0.5
	assert_int(bad.validate().size()).is_equal(3)


func test_throw_motion_tuning_data_is_valid_and_bad_values_are_caught() -> void:
	var t := ThrowMotion.DEFAULT_TUNING
	assert_array(t.validate()).is_empty()
	assert_float(t.follow_whip_share).is_greater(0.0)
	assert_array(_tuning.validate()).is_empty()
	assert_float(_tuning.throw_shoulder_offset_deg).is_greater(0.0)
	var bad := t.duplicate() as ThrowMotionTuning
	bad.cock = null
	bad.follow_whip_share = 0.0
	assert_int(bad.validate().size()).is_equal(2)
	var move := load("res://data/players/movement_tuning.tres") as MovementTuning
	assert_array(move.validate()).is_empty()
	var bad_move := move.duplicate() as MovementTuning
	bad_move.pocket_scramble_side_sin = 0.0
	assert_int(bad_move.validate().size()).is_equal(1)


func test_non_dominant_shoulder_points_at_target_and_squares_on_release() -> void:
	for left_handed: bool in [false, true]:
		for yaw_deg: float in [0.0, 35.0, -40.0]:
			var aim_yaw := deg_to_rad(yaw_deg)
			var target_dir := Vector3(sin(aim_yaw), 0.0, cos(aim_yaw))
			var plant := PlayerVisual.throw_pose(_tuning.throw_plant_share, INF, left_handed, _tuning, aim_yaw)
			var front_shoulder := plant.basis * (Vector3.LEFT if left_handed else Vector3.RIGHT)
			assert_float(front_shoulder.dot(target_dir)).is_greater(0.5)
			var plant_chest := plant.basis * Vector3.BACK
			var plant_yaw := atan2(plant_chest.x, plant_chest.z)
			assert_float(absf(wrapf(plant_yaw - aim_yaw, -PI, PI))).is_less_equal(deg_to_rad(36.0))
			var square := PlayerVisual.throw_pose(0.0, _tuning.throw_follow_s * 0.35, left_handed, _tuning, aim_yaw)
			var chest := square.basis * Vector3.BACK
			assert_float(Vector3(chest.x, 0.0, chest.z).normalized().dot(target_dir)).is_greater(0.9)


## A trick throw (Style held) is drawn in code (#388) when the model lacks the trick clips
## (#745); a plain throw plays the authored clips (#704, tested below).
func test_throw_motion_poses_bones_during_windup_and_release_and_clears_after() -> void:
	var body := _player()
	var ball := auto_free(Ball.new()) as Ball
	add_child(ball)
	body.ball = ball
	var visual := _visual(body)
	visual._move_clips_ready[PlayerVisual.QB_THROW_BEHIND_BACK] = false
	visual._move_clips_ready[PlayerVisual.QB_THROW_THROUGH_LEGS] = false
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	visual.apply(0.0, false, false)
	visual.animation_tree.advance(0.0)
	var spine_idx := skeleton.find_bone(&"Spine")
	var arm_idx := skeleton.find_bone(&"RightUpperArm")
	var idle_spine := skeleton.get_bone_pose_rotation(spine_idx)
	var idle_arm := skeleton.get_bone_pose_rotation(arm_idx)

	# Start windup and advance into cock-back.
	visual._physics_process(FRAME)
	ball.throw_started.emit(body, 0.38)
	ball.throw_aimed.emit(body, Vector3.FORWARD, true)
	assert_str(String(visual.active_throw_clip())).is_empty()
	for i in 18:
		visual._physics_process(FRAME)
	visual.animation_tree.advance(0.0)
	assert_bool(visual.throw_motion.is_active()).is_true()
	assert_float(idle_spine.angle_to(skeleton.get_bone_pose_rotation(spine_idx))).is_greater(0.05)
	assert_float(idle_arm.angle_to(skeleton.get_bone_pose_rotation(arm_idx))).is_greater(0.2)

	# Release & follow-through stays active and poses the arm, then clears after throw_follow_s.
	ball.throw_released.emit(body)
	visual._physics_process(FRAME)
	visual.animation_tree.advance(0.0)
	assert_bool(visual.throw_motion.is_active()).is_true()
	assert_float(idle_arm.angle_to(skeleton.get_bone_pose_rotation(arm_idx))).is_greater(0.1)

	for i in ceili(_tuning.throw_follow_s / FRAME) + 2:
		visual._physics_process(FRAME)
	visual.animation_tree.advance(0.0)
	assert_bool(visual.throw_motion.is_active()).is_false()
	assert_float(idle_spine.angle_to(skeleton.get_bone_pose_rotation(spine_idx))).is_less(0.01)
	assert_float(idle_arm.angle_to(skeleton.get_bone_pose_rotation(arm_idx))).is_less(0.01)


func test_throw_motion_mirrors_for_left_handed_and_distinct_trick_poses() -> void:
	var motion := ThrowMotion.new()
	motion.step(true, 1.0, INF, false, _tuning, PlayerVisual.Trick.NONE)
	var r_chest := motion._chest_deg
	var r_arm := motion._right_arm
	var r_off := motion._left_arm
	motion.step(true, 1.0, INF, true, _tuning, PlayerVisual.Trick.NONE)
	assert_float(motion._chest_deg.y).is_equal_approx(-r_chest.y, 0.001)
	assert_vector(motion._left_arm).is_equal_approx(Vector3(-r_arm.x, r_arm.y, r_arm.z), Vector3(0.001, 0.001, 0.001))
	assert_vector(motion._right_arm).is_equal_approx(Vector3(-r_off.x, r_off.y, r_off.z), Vector3(0.001, 0.001, 0.001))

	motion.step(true, 1.0, INF, false, _tuning, PlayerVisual.Trick.BEHIND_BACK)
	var btb_arm := motion._right_arm
	var btb_chest := motion._chest_deg
	motion.step(true, 1.0, INF, false, _tuning, PlayerVisual.Trick.THROUGH_LEGS)
	assert_float(btb_arm.distance_to(r_arm)).is_greater(0.5)
	assert_float(motion._right_arm.distance_to(r_arm)).is_greater(0.5)
	assert_float(motion._chest_deg.distance_to(btb_chest)).is_greater(10.0)


# --- Yeet Mode shadow / afterimage trail (issue #450) ---

func test_yeet_trail_tuning_validation() -> void:
	var bad_interval := _tuning.duplicate() as PlayerVisualTuning
	bad_interval.yeet_trail_interval_s = 0.0
	assert_array(Array(bad_interval.validate())).is_not_empty()
	var bad_life := _tuning.duplicate() as PlayerVisualTuning
	bad_life.yeet_trail_lifetime_s = 0.0
	assert_array(Array(bad_life.validate())).is_not_empty()
	var bad_speed := _tuning.duplicate() as PlayerVisualTuning
	bad_speed.yeet_trail_min_speed_mps = -1.0
	assert_array(Array(bad_speed.validate())).is_not_empty()
	var bad_max := _tuning.duplicate() as PlayerVisualTuning
	bad_max.yeet_trail_max_ghosts = 0
	assert_array(Array(bad_max.validate())).is_not_empty()
	var bad_alpha := _tuning.duplicate() as PlayerVisualTuning
	bad_alpha.yeet_trail_alpha = 1.5
	assert_array(Array(bad_alpha.validate())).is_not_empty()


func test_yeet_trail_spawns_behind_running_human_and_caps_at_max_ghosts() -> void:
	var body := _player()
	var visual := _visual(body)
	body.human_controlled = true
	body.yeet_active = true
	body.movement.velocity = Vector3(0.0, 0.0, 7.0)

	# Run long enough to exceed yeet_trail_max_ghosts spawns.
	var steps := ceili((_tuning.yeet_trail_interval_s * (_tuning.yeet_trail_max_ghosts + 4)) / FRAME)
	for i in steps:
		body.global_position += Vector3(0.0, 0.0, 7.0 * FRAME)
		visual._physics_process(FRAME)
		assert_int(visual.yeet_trail_ghost_count()).is_less_equal(_tuning.yeet_trail_max_ghosts)

	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	assert_int(visual.yeet_trail_ghost_count()).is_less_equal(_tuning.yeet_trail_max_ghosts)
	# Ghosts stay behind the runner in world space (top_level = true).
	var first_meshes: Array = visual.yeet_trail._ghosts[0]["meshes"]
	assert_array(first_meshes).is_not_empty()
	var first_ghost: MeshInstance3D = first_meshes[0]
	assert_bool(first_ghost.top_level).is_true()
	assert_float(first_ghost.global_position.z).is_less(body.global_position.z)


func test_yeet_trail_does_not_spawn_for_ai_non_yeet_or_stationary_players() -> void:
	var body := _player()
	var visual := _visual(body)

	# AI player in Yeet Mode while running -> no ghosts.
	body.human_controlled = false
	body.yeet_active = true
	body.movement.velocity = Vector3(0.0, 0.0, 7.0)
	for i in 20:
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)

	# Human player NOT in Yeet Mode while running -> no ghosts.
	body.human_controlled = true
	body.yeet_active = false
	for i in 20:
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)

	# Human player in Yeet Mode below min speed -> no ghosts.
	body.yeet_active = true
	body.movement.velocity = Vector3(0.0, 0.0, _tuning.yeet_trail_min_speed_mps * 0.5)
	for i in 20:
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)


func test_yeet_trail_fades_out_over_lifetime_and_clears_when_yeet_ends_or_whistle() -> void:
	var events_script := preload("res://scripts/autoload/events.gd")
	var bus: Node = events_script.new()
	var body := _player()
	body.events = bus
	var visual := _visual(body)
	body.human_controlled = true
	body.yeet_active = true
	body.movement.velocity = Vector3(0.0, 0.0, 7.0)

	# Spawn at least one ghost.
	for i in ceili((_tuning.yeet_trail_interval_s * 2.0) / FRAME):
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)

	# Stop moving and step partway through lifetime: alpha decreases, ghosts still exist.
	body.movement.velocity = Vector3.ZERO
	visual._physics_process(_tuning.yeet_trail_lifetime_s * 0.5)
	if visual.yeet_trail_ghost_count() > 0:
		var mat: StandardMaterial3D = visual.yeet_trail._ghosts[0]["material"]
		assert_float(mat.albedo_color.a).is_less(_tuning.yeet_trail_alpha)

	# Step past full lifetime: all ghosts fade out and free themselves.
	visual._physics_process(_tuning.yeet_trail_lifetime_s + 0.05)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)

	# Spawn again and verify yeet_active = false clears immediately.
	body.movement.velocity = Vector3(0.0, 0.0, 7.0)
	for i in ceili((_tuning.yeet_trail_interval_s * 2.0) / FRAME):
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	body.yeet_active = false
	visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)

	# Spawn again and verify WHISTLE phase clears ghosts immediately.
	body.yeet_active = true
	for i in ceili((_tuning.yeet_trail_interval_s * 2.0) / FRAME):
		visual._physics_process(FRAME)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)

	visual.yeet_trail._disconnect_bus()
	bus.free()


func test_plant_pose_drops_and_leans_into_the_cut() -> void:
	assert_bool(PlayerVisual.plant_pose(0.0, 1.0, _tuning.pivot_height_m).is_equal_approx(Transform3D.IDENTITY)).is_true()
	var left_plant := PlayerVisual.plant_pose(1.0, 1.0, _tuning.pivot_height_m)
	var right_plant := PlayerVisual.plant_pose(1.0, -1.0, _tuning.pivot_height_m)
	assert_float(left_plant.origin.y).is_less(0.0)
	assert_float((left_plant.basis * Vector3.UP).x * (right_plant.basis * Vector3.UP).x).is_less(0.0)


# --- Authored juke, spin, and QB dropback clips (issue #578) ---

func test_move_and_dropback_clips_load_and_retarget_to_skeleton() -> void:
	var visual := _visual(_player())
	var base := visual.animation_player.get_animation(PlayerVisual.IDLE)
	var expected_prefix := String(base.track_get_path(0)).get_slice(":", 0) + ":"
	for clip: StringName in [
			PlayerVisual.JUKE_LEFT,
			PlayerVisual.JUKE_RIGHT,
			PlayerVisual.SPIN_MOVE,
			PlayerVisual.QB_DROPBACK]:
		assert_bool(visual.animation_player.has_animation(clip)) \
				.override_failure_message("missing clip %s" % clip).is_true()
		var anim := visual.animation_player.get_animation(clip)
		assert_int(anim.get_track_count()).is_greater(0)
		for i in anim.get_track_count():
			assert_str(String(anim.track_get_path(i))).starts_with(expected_prefix)
		var expected_loop := Animation.LOOP_LINEAR if clip == PlayerVisual.QB_DROPBACK else Animation.LOOP_NONE
		assert_int(anim.loop_mode).is_equal(expected_loop)
	var root := visual.animation_tree.tree_root as AnimationNodeBlendTree
	var move_node := root.get_node(&"move") as AnimationNodeTransition
	assert_object(move_node).is_not_null()
	assert_float(move_node.xfade_time).is_between(0.08, 0.10)
	visual.animation_tree.advance(0.0)
	assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))).is_equal("locomotion")


func test_juke_left_and_right_clips_transition_and_return_to_locomotion() -> void:
	var body := _player()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var hips := skeleton.find_bone("Hips")
	visual.apply(0.0, false, false)
	visual.animation_tree.advance(0.1)
	var idle_hips := skeleton.get_bone_pose(hips)

	for side_pair: Array in [[-1, PlayerVisual.JUKE_LEFT], [1, PlayerVisual.JUKE_RIGHT]]:
		var side: int = side_pair[0]
		var expected_clip: StringName = side_pair[1]
		body.carrier_moves.reset()
		body.carrier_moves.start_juke(side, Vector3(0.0, 0.0, 6.0))
		body.carrier_moves.juke_variant = CarrierMoves.JukeVariant.SIDE_STEP
		body.juked.emit(side)
		for i in 8:
			visual._physics_process(FRAME)
			visual.animation_tree.advance(FRAME)
		assert_str(String(visual.active_move_clip())).is_equal(String(expected_clip))
		assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
				.is_equal(String(expected_clip))
		assert_bool(visual._is_carrier_procedural_suppressed()).is_true()
		var juke_hips := skeleton.get_bone_pose(hips)
		assert_bool(idle_hips.origin.is_equal_approx(juke_hips.origin)
				and idle_hips.basis.is_equal_approx(juke_hips.basis)).is_false()

		# End juke and verify clean return to locomotion without procedural pop.
		body.carrier_moves.reset()
		for i in 12:
			visual._physics_process(FRAME)
			visual.animation_tree.advance(FRAME)
		assert_str(String(visual.active_move_clip())).is_empty()
		assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
				.is_equal("locomotion")


func test_spin_move_clip_transitions_cancels_double_spin_and_returns_to_locomotion() -> void:
	var body := _player()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	body.carrier_moves.start_spin(Vector3(0.0, 0.0, 6.0))
	body.spun.emit()
	body.carrier_moves.step(Vector3(0.0, 0.0, 6.0), body.carrier_moves.tuning.spin_duration_s * 0.5)
	for i in 6:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.SPIN_MOVE))
	assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
			.is_equal(String(PlayerVisual.SPIN_MOVE))
	assert_bool(visual._is_carrier_procedural_suppressed()).is_true()
	# Visual counter-rotates against controller's spin_angle() so Hips 360 is not doubled.
	var expected_undo := wrapf(-body.carrier_moves.spin_angle(), -PI, PI)
	var visual_yaw := atan2(visual.transform.basis.z.x, visual.transform.basis.z.z)
	assert_float(absf(wrapf(visual_yaw - expected_undo, -PI, PI))).is_less(0.1)

	body.carrier_moves.reset()
	for i in 12:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
			.is_equal("locomotion")


func test_qb_dropback_clip_transitions_and_returns_to_locomotion() -> void:
	var body := _player()
	var visual := _visual(body)
	body.drop_steps = 5
	body.drop_progress = 0.25
	assert_bool(visual.is_dropping_back()).is_true()
	for i in 8:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_DROPBACK))
	assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
			.is_equal(String(PlayerVisual.QB_DROPBACK))

	# Completing the drop returns cleanly to locomotion.
	body.drop_progress = 1.0
	assert_bool(visual.is_dropping_back()).is_false()
	for i in 12:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
			.is_equal("locomotion")


func test_missing_move_and_dropback_clips_fall_back_to_procedural_poses() -> void:
	var body := _player()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	visual._move_clips_ready[PlayerVisual.JUKE_LEFT] = false
	visual._move_clips_ready[PlayerVisual.QB_DROPBACK] = false

	# Without juke_left clip, AnimationTree stays on locomotion and CarrierMotion poses bones.
	visual.apply(0.0, false, false)
	visual.animation_tree.advance(0.0)
	var spine := skeleton.find_bone(CarrierMotion.CHEST_BONE)
	var idle_spine := skeleton.get_bone_pose_rotation(spine)
	body.carrier_moves.start_juke(-1, Vector3(0.0, 0.0, 6.0))
	body.carrier_moves.juke_variant = CarrierMoves.JukeVariant.SIDE_STEP
	body.juked.emit(-1)
	for i in 8:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
			.is_equal("locomotion")
	assert_bool(visual._is_carrier_procedural_suppressed()).is_false()
	assert_float(idle_spine.angle_to(skeleton.get_bone_pose_rotation(spine))).is_greater(0.05)

	# Without qb_dropback clip, AnimationTree stays on locomotion and DropbackMotion poses hips.
	body.carrier_moves.reset()
	visual.carrier_motion.stop()
	for i in 20:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	var hips := skeleton.find_bone(DropbackMotion.HIPS_BONE)
	var idle_hips_rot := skeleton.get_bone_pose_rotation(hips)
	body.drop_steps = 7
	body.drop_progress = 0.25
	for i in 4:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_str(String(visual.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))) \
			.is_equal("locomotion")
	assert_float(idle_hips_rot.angle_to(skeleton.get_bone_pose_rotation(hips))).is_greater(0.05)


# --- QB throw clips and pocket slide (#704) ---------------------------------------

func test_throw_clip_for_picks_the_run_throw_the_bullet_or_the_lob() -> void:
	var d := PlayerVisual.DEFAULT_DROP
	var fast := d.throw_on_run_min_mps + 1.0
	var none := PlayerVisual.Trick.NONE
	assert_str(String(PlayerVisual.throw_clip_for(none, 0.0, true, false, false, d))) \
			.is_equal(String(PlayerVisual.QB_THROW_BULLET))
	assert_str(String(PlayerVisual.throw_clip_for(none, 0.0, true, true, false, d))) \
			.is_equal(String(PlayerVisual.QB_THROW_LOB))
	assert_str(String(PlayerVisual.throw_clip_for(none, fast, false, false, false, d))) \
			.is_equal(String(PlayerVisual.QB_THROW_ON_RUN))
	# Set in the pocket, a shuffle is not a run: he plants and throws.
	assert_str(String(PlayerVisual.throw_clip_for(none, fast, true, false, false, d))) \
			.is_equal(String(PlayerVisual.QB_THROW_BULLET))
	# The layer clip is mirrored at load for a left-hander (#760), so he throws on the run
	# with it too; the standing clips are mirrored for him like the other ball-hand clips.
	assert_str(String(PlayerVisual.throw_clip_for(none, fast, false, false, true, d))) \
			.is_equal(String(PlayerVisual.QB_THROW_ON_RUN))
	assert_str(String(PlayerVisual.throw_clip_for(none, 0.0, true, false, true, d))) \
			.is_equal(String(PlayerVisual.QB_THROW_BULLET))
	# A Style trick throw from a stop plays its own clip (#745), mirrored for a left-hander like the
	# bullet; on the run it stays in code (the clip plants its feet).
	assert_str(String(PlayerVisual.throw_clip_for(PlayerVisual.Trick.BEHIND_BACK, 0.0, true, false, false, d))) \
			.is_equal(String(PlayerVisual.QB_THROW_BEHIND_BACK))
	assert_str(String(PlayerVisual.throw_clip_for(PlayerVisual.Trick.THROUGH_LEGS, 0.0, true, true, true, d))) \
			.is_equal(String(PlayerVisual.QB_THROW_THROUGH_LEGS))
	assert_str(String(PlayerVisual.throw_clip_for(PlayerVisual.Trick.BEHIND_BACK, fast, false, false, false, d))) \
			.is_empty()


func test_throw_clip_time_reaches_the_release_frame_as_the_ball_leaves() -> void:
	var rel := 5.0 / 30.0
	for windup in [0.26, 0.38, 0.1]:
		assert_float(PlayerVisual.throw_clip_time(0.0, windup, INF, rel)).is_equal_approx(0.0, 0.0001)
		assert_float(PlayerVisual.throw_clip_time(windup, windup, INF, rel)).is_equal_approx(rel, 0.0001)
		var last := -1.0
		for i in 21:
			var t := PlayerVisual.throw_clip_time(windup * i / 20.0, windup, INF, rel)
			assert_float(t).is_greater_equal(last)
			last = t
	# The whip before the release plays at the clip's own speed.
	var w := 0.38
	var a := PlayerVisual.throw_clip_time(w - 0.05, w, INF, rel)
	var b := PlayerVisual.throw_clip_time(w - 0.02, w, INF, rel)
	assert_float(b - a).is_equal_approx(0.03, 0.0001)
	# After the release it plays on from the release frame.
	assert_float(PlayerVisual.throw_clip_time(INF, w, 0.1, rel)).is_equal_approx(rel + 0.1, 0.0001)


func test_a_plain_standing_throw_plays_the_bullet_clip_and_rests_the_coded_motion() -> void:
	var body := _player()
	var ball := auto_free(Ball.new()) as Ball
	add_child(ball)
	body.ball = ball
	var visual := _visual(body)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var arm_idx := skeleton.find_bone(&"RightUpperArm")
	visual._physics_process(FRAME)
	visual.animation_tree.advance(FRAME)
	var idle_arm := skeleton.get_bone_pose_rotation(arm_idx)
	ball.throw_started.emit(body, 0.26)
	ball.throw_aimed.emit(body, Vector3.FORWARD, false)
	assert_str(String(visual.active_throw_clip())).is_equal(String(PlayerVisual.QB_THROW_BULLET))
	for i in 6:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_THROW_BULLET))
	assert_bool(visual.throw_motion.is_active()).is_false()
	# The clip, not the code, has the arm cocked back.
	assert_float(idle_arm.angle_to(skeleton.get_bone_pose_rotation(arm_idx))).is_greater(0.3)
	ball.throw_released.emit(body)
	var after := visual.animation_player.get_animation(PlayerVisual.QB_THROW_BULLET).length \
			- float(PlayerVisual.THROW_CLIP_RELEASE_S[PlayerVisual.QB_THROW_BULLET])
	for i in ceili(after / FRAME) + 2:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_str(String(visual.active_throw_clip())).is_empty()
	assert_str(String(visual.active_move_clip())).is_not_equal(String(PlayerVisual.QB_THROW_BULLET))


func test_a_cancelled_throw_drops_its_clip() -> void:
	var body := _player()
	var ball := auto_free(Ball.new()) as Ball
	add_child(ball)
	body.ball = ball
	var visual := _visual(body)
	visual._physics_process(FRAME)
	ball.throw_started.emit(body, 0.26)
	ball.throw_aimed.emit(body, Vector3.FORWARD, false)
	ball.throw_cancelled.emit(body)
	assert_str(String(visual.active_throw_clip())).is_empty()


func test_a_throw_on_the_run_plays_the_upper_body_clip_over_the_legs() -> void:
	var body := _player()
	var ball := auto_free(Ball.new()) as Ball
	add_child(ball)
	body.ball = ball
	var visual := _visual(body)
	visual._physics_process(FRAME)
	body.movement.sync_velocity(Vector3(0.0, 0.0, PlayerVisual.DEFAULT_DROP.throw_on_run_min_mps + 2.0))
	ball.throw_started.emit(body, 0.38)
	ball.throw_aimed.emit(body, Vector3.FORWARD, false)
	assert_str(String(visual.active_throw_clip())).is_equal(String(PlayerVisual.QB_THROW_ON_RUN))
	assert_str(String(visual.upper_body.active_clip())).is_equal(String(PlayerVisual.QB_THROW_ON_RUN))
	assert_str(String(visual.active_move_clip())).is_not_equal(String(PlayerVisual.QB_THROW_BULLET))
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var arm_idx := skeleton.find_bone(&"RightUpperArm")
	var start_arm := skeleton.get_bone_pose_rotation(arm_idx)
	for i in 10:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)
	assert_bool(visual.throw_motion.is_active()).is_false()
	assert_float(start_arm.angle_to(skeleton.get_bone_pose_rotation(arm_idx))).is_greater(0.3)
	ball.throw_cancelled.emit(body)
	assert_str(String(visual.upper_body.active_clip())).is_empty()


func test_dropback_clip_scale_keeps_pace_between_its_floor_and_cap() -> void:
	var d := PlayerVisual.DEFAULT_DROP
	assert_float(PlayerVisual.dropback_clip_scale(0.0, d)).is_equal(d.backpedal_min_scale)
	assert_float(PlayerVisual.dropback_clip_scale(d.backpedal_clip_base_mps, d)).is_equal_approx(1.0, 0.0001)
	assert_float(PlayerVisual.dropback_clip_scale(100.0, d)).is_equal(d.backpedal_max_scale)


func test_shuffle_clip_for_picks_the_side_and_skips_forward_back_and_slow_runs() -> void:
	var d := PlayerVisual.DEFAULT_DROP
	# Facing +Z, his right is -X.
	assert_str(String(PlayerVisual.shuffle_clip_for(Vector3(-3.0, 0.0, 0.3), 0.0, d))) \
			.is_equal(String(PlayerVisual.QB_POCKET_SHUFFLE_RIGHT))
	assert_str(String(PlayerVisual.shuffle_clip_for(Vector3(3.0, 0.0, -0.5), 0.0, d))) \
			.is_equal(String(PlayerVisual.QB_POCKET_SHUFFLE_LEFT))
	# Facing -Z (turned around), the same world run is to his left.
	assert_str(String(PlayerVisual.shuffle_clip_for(Vector3(-3.0, 0.0, 0.0), PI, d))) \
			.is_equal(String(PlayerVisual.QB_POCKET_SHUFFLE_LEFT))
	assert_str(String(PlayerVisual.shuffle_clip_for(Vector3(0.5, 0.0, 3.0), 0.0, d))).is_empty()
	assert_str(String(PlayerVisual.shuffle_clip_for(Vector3(-0.3, 0.0, 0.0), 0.0, d))).is_empty()


func test_shuffle_clip_scale_keeps_pace_between_its_floor_and_cap() -> void:
	var d := PlayerVisual.DEFAULT_DROP
	assert_float(PlayerVisual.shuffle_clip_scale(0.0, d)).is_equal(d.shuffle_min_scale)
	assert_float(PlayerVisual.shuffle_clip_scale(d.shuffle_clip_base_mps, d)).is_equal_approx(1.0, 0.0001)
	assert_float(PlayerVisual.shuffle_clip_scale(100.0, d)).is_equal(d.shuffle_max_scale)


## #704: in the pocket he turns either way: moving left he faces left, moving
## right he faces right, without turbo, running with the ball kept up by his ear.
func test_human_qb_in_the_pocket_turns_to_face_left_and_right() -> void:
	for c: Array in [[&"move_left", 1.0], [&"move_right", -1.0]]:
		var body := _pocket_qb(true)[0] as PlayerController
		var visual := _visual(body)
		body.drop_steps = 5
		body.drop_progress = 1.0
		Input.action_press(c[0])
		_step_with_visual(body, 20)
		Input.action_release(c[0])
		assert_bool(body.is_pocket_scrambling()).is_true()
		assert_float(_facing_error(body, atan2(float(c[1]), 0.0))).is_less(0.05)
		assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_POCKET_MOVE))


## #704: running left or right in the pocket his chest stays upfield (the torso
## twist), and standing still he lets it go.
func test_a_scrambling_pocket_qb_keeps_his_chest_upfield() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	body.drop_steps = 5
	body.drop_progress = 1.0
	Input.action_press(&"move_left")
	_step_with_visual(body, 30)
	Input.action_release(&"move_left")
	assert_bool(visual.is_pocket_twist_on()).is_true()
	assert_float(visual.torso_twist.target_weight()).is_equal(1.0)
	_step_with_visual(body, 60)
	assert_bool(visual.is_pocket_twist_on()).is_false()
	assert_float(visual.torso_twist.target_weight()).is_equal(0.0)


## #704: with turbo, the same slide turns him to face his run and leaves the shuffle.
func test_human_qb_sliding_sideways_with_turbo_turns_and_runs() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	body.drop_steps = 5
	body.drop_progress = 1.0
	Input.action_press(&"move_left")
	Input.action_press(&"turbo")
	_step_with_visual(body, 30)
	Input.action_release(&"turbo")
	Input.action_release(&"move_left")
	assert_bool(body.is_pocket_scrambling()).is_true()
	var clip := visual.active_move_clip()
	assert_bool(clip == PlayerVisual.QB_POCKET_SHUFFLE_LEFT or clip == PlayerVisual.QB_POCKET_SHUFFLE_RIGHT).is_false()
	# #704: turbo is a real run; without it he moves tall (QB_POCKET_MOVE).
	assert_str(String(clip)).is_equal(String(PlayerVisual.QB_SCRAMBLE_RUN))


## #704: without turbo he works the pocket at pocket_move_speed_share of his speed.
func test_a_pocket_qb_moves_at_the_pocket_share_without_turbo() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	body.drop_steps = 5
	body.drop_progress = 1.0
	Input.action_press(&"move_right")
	_step_with_visual(body, 60)
	var walk := body.get_speed()
	Input.action_press(&"turbo")
	_step_with_visual(body, 60)
	var run := body.get_speed()
	Input.action_release(&"turbo")
	Input.action_release(&"move_right")
	assert_float(walk).is_greater(PlayerController.FACING_MIN_MPS)
	assert_float(walk).is_less(run * 0.75)


func test_the_stance_yaw_stays_out_while_the_dropback_clip_plays() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	body.drop_steps = 5
	body.drop_progress = 1.0
	body.pocket_set = true
	Input.action_press(&"move_down")
	_step_with_visual(body, 30)
	Input.action_release(&"move_down")
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_DROPBACK))
	assert_float(visual._stance_yaw).is_equal_approx(0.0, 0.0001)


func test_throw_clip_tuning_bad_values_are_caught() -> void:
	var bad := QBDropTuning.new()
	bad.backpedal_min_scale = 0.0
	bad.shuffle_sin = 2.0
	bad.shuffle_clip_base_mps = 0.0
	bad.throw_on_run_min_mps = -1.0
	bad.shuffle_max_scale = 0.5
	assert_int(bad.validate().size()).is_equal(5)


## #730: the drop ends with the plant into the set stance, then the set bounce.
func test_the_drop_ends_in_the_plant_then_the_pocket_set() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	body.drop_steps = 3
	body.drop_progress = 0.5
	_step_with_visual(body, 6)
	body.drop_progress = 1.0
	_step_with_visual(body, 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_DROP_SET))
	_step_with_visual(body, 30)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_POCKET_SET))


## #704: standing in the pocket he bounces in the set stance the throws start from.
func test_a_qb_standing_in_the_pocket_plays_the_set_bounce() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	body.drop_steps = 5
	body.drop_progress = 1.0
	_step_with_visual(body, 10)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_POCKET_SET))
	assert_float(visual._stance_yaw).is_equal_approx(0.0, 0.0001)


## #704: before the snap a QB holding the ball stands in his pre-snap stance, not
## in the pocket set with the ball up by his ear.
func test_a_qb_holding_the_ball_before_the_snap_is_not_in_the_pocket_set() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	visual.set_pre_snap(true, &"QB")
	_step_with_visual(body, 60)
	assert_str(String(visual.active_move_clip())).is_empty()


## Tim's playtest (#704): the pre-snap stances bend the knees without sinking the
## feet into the turf; each ankle stays about as high as when he stands.
func test_pre_snap_stances_keep_the_feet_on_the_ground() -> void:
	var body := _pocket_qb(true)[0] as PlayerController
	var visual := _visual(body)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	for role: StringName in [&"QB", &"WR"]:
		visual.set_pre_snap(true, role)
		_step_with_visual(body, 60)
		for bone: String in ["LeftFoot", "RightFoot"]:
			var ankle := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
			assert_float(ankle.y - body.global_position.y).is_between(0.08, 0.16)


## #704: a scramble survives a short stop, so the facing does not flip upfield and back.
func test_a_short_stop_keeps_the_scramble_and_a_long_one_ends_it() -> void:
	var body := _pocket_qb(false)[0] as PlayerController
	body.move_command = Vector3(1.0, 0.0, 0.0)
	_step_with_visual(body, 40)
	assert_bool(body.is_pocket_scrambling()).is_true()
	body.move_command = Vector3.ZERO
	var frames := 0
	while body.get_speed() >= PlayerController.FACING_MIN_MPS and frames < 120:
		_step_with_visual(body, 1)
		frames += 1
	_step_with_visual(body, 6)
	assert_bool(body.is_pocket_scrambling()).is_true()
	_step_with_visual(body, ceili(body.tuning.pocket_scramble_hold_s / FRAME) + 2)
	assert_bool(body.is_pocket_scrambling()).is_false()


## #704: throwing on the run across the pocket, his legs keep their pocket run,
## his hips turn only a little toward the target and his chest twists the rest.
func test_a_throw_on_the_run_keeps_the_legs_running_and_twists_the_chest() -> void:
	var setup := _pocket_qb(true)
	var body := setup[0] as PlayerController
	var ball := setup[1] as Ball
	body.drop_steps = 5
	body.drop_progress = 1.0
	Input.action_press(&"move_right")
	_step_with_visual(body, 60)
	var visual := _visual(body)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_POCKET_MOVE))
	ball.throw_started.emit(body, 0.38)
	ball.throw_aimed.emit(body, Vector3(0.0, 0.0, 1.0), false)
	assert_str(String(visual.active_throw_clip())).is_equal(String(PlayerVisual.QB_THROW_ON_RUN))
	_step_with_visual(body, 12)
	Input.action_release(&"move_right")
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_POCKET_MOVE))
	assert_bool(visual.is_pocket_twist_on()).is_true()
	# Facing his run (90 degrees off upfield) the hips turn at most the cap.
	var max_turn := deg_to_rad(PlayerVisual.DEFAULT_DROP.throw_on_run_body_turn_deg)
	var body_fwd := body.global_basis.z
	var hips_fwd := visual.global_basis.z
	assert_float(body_fwd.signed_angle_to(hips_fwd, Vector3.UP)).is_between(-max_turn - 0.05, max_turn + 0.05)
	ball.throw_cancelled.emit(body)


func test_a_throw_on_the_run_plants_and_slows_him_for_a_beat() -> void:
	var setup := _pocket_qb(true)
	var body := setup[0] as PlayerController
	var ball := setup[1] as Ball
	body.drop_steps = 5
	body.drop_progress = 1.0
	Input.action_press(&"move_right")
	Input.action_press(&"turbo")
	_step_with_visual(body, 60)
	var visual := _visual(body)
	var run_mps := body.get_speed()
	assert_float(run_mps).is_greater(PlayerVisual.DEFAULT_DROP.throw_on_run_min_mps)
	# A throw in its windup: the ball is still in his hand.
	ball._windup_req = {"kind": Ball.Throw.WALL}
	ball._windup_left_s = 0.38
	assert_bool(body.is_throw_planting()).is_true()
	ball.throw_started.emit(body, 0.38)
	ball.throw_aimed.emit(body, Vector3(0.0, 0.0, 1.0), false)
	assert_str(String(visual.active_throw_clip())).is_equal(String(PlayerVisual.QB_THROW_ON_RUN))
	_step_with_visual(body, 10)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_THROW_PLANT))
	assert_str(String(visual.upper_body.active_clip())).is_equal(String(PlayerVisual.QB_THROW_ON_RUN))
	assert_float(body.get_speed()).is_less(run_mps * 0.6)
	# The plant asks for its feet to be held to the turf, and the ball is in his palms.
	assert_bool(visual.wants_foot_lock()).is_true()
	assert_bool(visual.is_ball_in_palms()).is_true()
	# The windup over, he keeps the plant's pace a moment, then runs again.
	ball._windup_req = {}
	ball._windup_left_s = 0.0
	ball.throw_cancelled.emit(body)
	_step_with_visual(body, 40)
	Input.action_release(&"move_right")
	Input.action_release(&"turbo")
	assert_float(body.get_speed()).is_greater(run_mps * 0.9)
	assert_str(String(visual.active_move_clip())).is_not_equal(String(PlayerVisual.QB_THROW_PLANT))
	assert_bool(visual.wants_foot_lock()).is_false()


func test_a_scrambling_qb_carries_the_ball_tucked_along_his_forearm() -> void:
	var setup := _pocket_qb(true)
	var body := setup[0] as PlayerController
	var ball := setup[1] as Ball
	body.drop_steps = 5
	body.drop_progress = 1.0
	Input.action_press(&"move_right")
	Input.action_press(&"turbo")
	_step_with_visual(body, 60)
	Input.action_release(&"move_right")
	Input.action_release(&"turbo")
	var visual := _visual(body)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_SCRAMBLE_RUN))
	assert_bool(visual.is_ball_tucked()).is_true()
	_settle_grip(ball)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"RightHand")).origin
	var elbow := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"RightLowerArm")).origin
	var mesh := ball.get_node("Mesh") as Node3D
	var along := (wrist - elbow).normalized()
	# The ball lies along the forearm, its nose toward the hand (#740) and its middle
	# behind the wrist, a ball's radius off the arm.
	assert_float(mesh.global_basis.z.normalized().dot(along)).is_greater(0.99)
	assert_float((mesh.global_position - wrist).dot(along)).is_less(0.0)
	assert_float(mesh.global_position.distance_to(wrist)).is_less(0.18)
	# The nose is in the palm: the hand's middle is on the ball, so the fingers take hold.
	var tuning := ball.tuning
	var hand := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"RightHand"))).orthonormalized()
	var palm := hand.origin + hand.basis.y * tuning.grip_palm_centre_m
	assert_float(BallGrip.depth_at(mesh.global_transform.orthonormalized().affine_inverse() * palm, tuning.ball_radius_m,
			tuning.ball_half_length_m, 0.0)).is_between(0.9, 1.6)


## #704, Tim's playtest note: in the pocket the ball is held in both hands at the
## chest, not balanced on one. The game draws it against the throwing hand's palm
## and the clip brings the off hand's palm onto the other side of it.
func test_a_pocket_qb_holds_the_ball_between_both_palms() -> void:
	var setup := _pocket_qb(true)
	var body := setup[0] as PlayerController
	var ball := setup[1] as Ball
	body.drop_steps = 5
	body.drop_progress = 1.0
	_step_with_visual(body, 40)
	var visual := _visual(body)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.QB_POCKET_SET))
	assert_bool(visual.is_ball_tucked()).is_false()
	assert_bool(visual.is_ball_in_palms()).is_true()
	_settle_grip(ball)
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var right := (skeleton.global_transform
			* skeleton.get_bone_global_pose(skeleton.find_bone(&"RightHand"))).orthonormalized()
	var left := (skeleton.global_transform
			* skeleton.get_bone_global_pose(skeleton.find_bone(&"LeftHand"))).orthonormalized()
	var mesh := ball.get_node("Mesh") as Node3D
	var t := ball.tuning
	# Against the right palm: out of the palm (the hand bone's -X), not through the hand.
	var from_wrist := mesh.global_position - right.origin
	assert_float(from_wrist.dot(-right.basis.x)).is_equal_approx(t.carry_palm_out_m, 0.003)
	assert_float(from_wrist.dot(right.basis.y)).is_equal_approx(t.carry_palm_along_m, 0.003)
	# Its nose lies along the fingers, turned carry_hold_twist_deg across the palm.
	var nose := mesh.global_basis.z.normalized()
	assert_float(absf(nose.dot(right.basis.x))).is_less(0.02)
	assert_float(rad_to_deg(nose.angle_to(right.basis.y))).is_equal_approx(t.carry_hold_twist_deg, 1.0)
	# The left palm (the hand bone's +X) is on the ball too, about a ball's radius from its middle.
	var left_palm := left.origin + left.basis.y * t.carry_palm_along_m
	assert_float(left_palm.distance_to(mesh.global_position)).is_between(0.07, 0.15)
	assert_float((mesh.global_position - left_palm).normalized().dot(left.basis.x)).is_greater(0.8)
	# At the chest, below the chin and above the belt: not up by the ear, not at the hip.
	var chest := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"UpperChest")).origin
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Head")).origin
	assert_float(mesh.global_position.y).is_between(chest.y - 0.1, head.y)
	assert_float(Vector2(mesh.global_position.x - chest.x, mesh.global_position.z - chest.z).length()).is_less(0.4)


## A runner who is not a QB in the pocket keeps the ball in his hand as before.
func test_a_plain_carrier_does_not_use_the_palm_hold() -> void:
	var body := _player()
	_step_with_visual(body, 5)
	assert_bool(_visual(body).is_ball_in_palms()).is_false()


func test_no_throw_plant_at_a_full_share() -> void:
	var setup := _pocket_qb(true)
	var body := setup[0] as PlayerController
	var ball := setup[1] as Ball
	body.tuning = body.tuning.duplicate()
	body.tuning.throw_plant_speed_share = 1.0
	ball._windup_req = {"kind": Ball.Throw.WALL}
	assert_bool(body.is_throw_planting()).is_false()
	ball._windup_req = {}


func test_a_clipped_throw_turn_holds_to_its_cap() -> void:
	var cap := deg_to_rad(25.0)
	var turned := PlayerVisual.throw_pose(_tuning.throw_plant_share, INF, false, _tuning, PI / 2.0,
			PlayerVisual.Trick.NONE, 0.0, true, cap)
	assert_float(absf(turned.basis.get_euler().y)).is_equal_approx(cap, 0.01)
	var free := PlayerVisual.throw_pose(_tuning.throw_plant_share, INF, false, _tuning, PI / 2.0,
			PlayerVisual.Trick.NONE, 0.0, true)
	assert_float(absf(free.basis.get_euler().y)).is_equal_approx(PI / 2.0, 0.01)


## #704: just after a pass from the pocket he keeps his pocket pace a moment.
func test_a_pocket_qb_keeps_his_pace_just_after_the_throw() -> void:
	var setup := _pocket_qb(true)
	var body := setup[0] as PlayerController
	var ball := setup[1] as Ball
	body.drop_steps = 5
	body.drop_progress = 1.0
	Input.action_press(&"move_right")
	_step_with_visual(body, 60)
	var pocket_pace := body.get_speed()
	ball.state = Ball.State.IN_FLIGHT
	_step_with_visual(body, 12)
	var just_after := body.get_speed()
	_step_with_visual(body, 60)
	var later := body.get_speed()
	Input.action_release(&"move_right")
	assert_float(just_after).is_less(pocket_pace + 0.1)
	assert_float(later).is_greater(pocket_pace * 1.5)
