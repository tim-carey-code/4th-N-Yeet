# Checks for the pre-snap stances on the player visual (issue #525): the stance clip
# is in the library, the right roles take the right stance, a moving body breaks it,
# and a missing clip leaves the body standing.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const DT := 1.0 / 60.0


func _visual() -> PlayerVisual:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	return body.get_node("Visual") as PlayerVisual


## A QB under center: the game's QB waits in the shotgun since #739.
func _under_center() -> PlayerVisual:
	var v := _visual()
	v.stance_tuning = v.stance_tuning.duplicate() as StanceTuning
	v.stance_tuning.role_stances = v.stance_tuning.role_stances.duplicate()
	v.stance_tuning.role_stances["QB"] = StanceTuning.QB_SET
	return v


func _run(v: PlayerVisual, seconds: float) -> void:
	for i in roundi(seconds / DT):
		v._physics_process(DT)


func test_the_three_point_clip_is_in_the_library_pointing_at_this_skeleton() -> void:
	var v := _visual()
	assert_bool(v.animation_player.has_animation(PlayerVisual.STANCE_THREE_POINT)).is_true()
	var anim := v.animation_player.get_animation(PlayerVisual.STANCE_THREE_POINT)
	assert_int(anim.loop_mode).is_equal(Animation.LOOP_LINEAR)
	for i in anim.get_track_count():
		assert_str(String(anim.track_get_path(i))).starts_with("Armature/Skeleton3D:")
	var base := v.animation_player.get_animation(PlayerVisual.IDLE)
	assert_str(String(anim.track_get_path(0)).get_slice(":", 0)).is_equal(String(base.track_get_path(0)).get_slice(":", 0))


func test_a_lineman_takes_the_three_point_clip_and_leaves_it_on_the_snap() -> void:
	var v := _visual()
	v.set_pre_snap(true, &"G")
	_run(v, 0.5)
	assert_str(String(v.stance_kind())).is_equal("three_point")
	assert_bool(v.is_stance_clip_on()).is_true()
	assert_str(String(v.animation_tree.get(PlayerVisual.STANCE_TRANSITION_PARAM))).is_equal("three_point")
	v.set_pre_snap(false)
	_run(v, 0.5)
	assert_bool(v.is_stance_clip_on()).is_false()
	assert_str(String(v.stance_kind())).is_empty()
	assert_str(String(v.animation_tree.get(PlayerVisual.STANCE_TRANSITION_PARAM))).is_equal("none")


func test_the_qb_is_set_and_dropped_and_a_receiver_crouches_less() -> void:
	var qb := _under_center()
	qb.set_pre_snap(true, &"QB")
	_run(qb, 0.6)
	assert_str(String(qb.stance_kind())).is_equal("qb_set")
	assert_bool(qb.is_stance_clip_on()).is_true()
	assert_str(String(qb.animation_tree.get(PlayerVisual.STANCE_TRANSITION_PARAM))).is_equal("qb_set")
	# The clip carries the crouch, so the coded drop stays out.
	assert_float(qb._stance_drop_pose.origin.y).is_equal(0.0)
	var wr := _visual()
	wr.set_pre_snap(true, &"WR2")
	_run(wr, 0.6)
	assert_str(String(wr.stance_kind())).is_equal("two_point")
	assert_str(String(wr.animation_tree.get(PlayerVisual.STANCE_TRANSITION_PARAM))).is_equal("two_point")


func test_without_the_clips_the_crouches_are_posed_in_code() -> void:
	var qb := _under_center()
	qb._stance_clips_ready = {}
	qb.set_pre_snap(true, &"QB")
	_run(qb, 0.6)
	assert_bool(qb.is_stance_clip_on()).is_false()
	var qb_drop := -qb._stance_drop_pose.origin.y
	assert_float(qb_drop).is_equal_approx(qb.stance_tuning.qb_drop_m, 0.001)
	var wr := _visual()
	wr._stance_clips_ready = {}
	wr.set_pre_snap(true, &"WR2")
	_run(wr, 0.6)
	assert_float(-wr._stance_drop_pose.origin.y).is_less(qb_drop)


func test_an_unknown_role_stays_standing() -> void:
	var v := _visual()
	v.set_pre_snap(true, &"XYZ")
	_run(v, 0.5)
	assert_str(String(v.stance_kind())).is_empty()
	assert_float(v._stance_drop_pose.origin.y).is_equal(0.0)


func test_no_stance_outside_the_pre_snap_phase() -> void:
	var v := _visual()
	v.stance_role = &"C"
	_run(v, 0.5)
	assert_str(String(v.stance_kind())).is_empty()


func test_a_body_in_motion_breaks_the_stance_and_goes_back_when_set() -> void:
	var v := _visual()
	v.set_pre_snap(true, &"WR1")
	_run(v, 0.5)
	assert_str(String(v.stance_kind())).is_equal("two_point")
	v.controller.movement.velocity = Vector3(0.0, 0.0, v.stance_tuning.break_speed_mps + 2.0)
	_run(v, 0.5)
	assert_str(String(v.stance_kind())).is_empty()
	v.controller.movement.velocity = Vector3.ZERO
	_run(v, 0.6)
	assert_str(String(v.stance_kind())).is_equal("two_point")


func test_a_model_without_the_clip_stays_standing() -> void:
	var v := _visual()
	v._stance_clips_ready = {}
	v.set_pre_snap(true, &"C")
	_run(v, 0.5)
	assert_str(String(v.stance_kind())).is_empty()
	assert_bool(v.is_stance_clip_on()).is_false()
	v.set_pre_snap(false)
	v.set_pre_snap(true, &"QB")
	_run(v, 0.5)
	assert_str(String(v.stance_kind())).is_empty()


func test_a_role_change_between_plays_picks_the_new_stance() -> void:
	var v := _visual()
	v.set_pre_snap(true, &"G")
	_run(v, 0.5)
	assert_str(String(v.stance_kind())).is_equal("three_point")
	v.set_pre_snap(false)
	_run(v, 0.5)
	v.set_pre_snap(true, &"WR1")
	_run(v, 0.6)
	assert_str(String(v.stance_kind())).is_equal("two_point")
	assert_str(String(v.animation_tree.get(PlayerVisual.STANCE_TRANSITION_PARAM))).is_equal("two_point")


## Snaps the ball and pushes the body off along `direction`, then steps the visual.
func _snap_and_go(v: PlayerVisual, direction: Vector3) -> void:
	v.set_pre_snap(false)
	var body := v.controller
	for i in 4:
		body.movement.step(direction, false, DT)
		body.velocity = body.movement.velocity
		v._physics_process(DT)
		v.animation_tree.advance(DT)


func test_running_out_of_a_stance_plays_its_start_clip() -> void:
	for pair: Array in [[&"G", PlayerVisual.STANCE_START_THREE_POINT],
			[&"WR1", PlayerVisual.STANCE_START_TWO_POINT]]:
		var v := _visual()
		v.controller.set_physics_process(false)
		v.set_pre_snap(true, pair[0])
		_run(v, 0.5)
		_snap_and_go(v, Vector3(0.0, 0.0, 1.0))
		assert_str(String(v.active_move_clip())).is_equal(String(pair[1]))
		assert_bool(v.is_stance_clip_on()).is_false()


func test_backing_out_of_a_stance_takes_the_ordinary_run_start() -> void:
	var v := _visual()
	v.controller.set_physics_process(false)
	v.set_pre_snap(true, &"CB")
	_run(v, 0.5)
	_snap_and_go(v, Vector3(0.0, 0.0, -1.0))
	assert_str(String(v.active_move_clip())).is_not_equal(String(PlayerVisual.STANCE_START_TWO_POINT))


func test_the_every_snap_clips_are_in_the_library() -> void:
	var v := _visual()
	for clip: StringName in [PlayerVisual.STANCE_THREE_POINT, PlayerVisual.STANCE_TWO_POINT,
			PlayerVisual.STANCE_UNDER_CENTER, PlayerVisual.STANCE_START_THREE_POINT,
			PlayerVisual.STANCE_START_TWO_POINT, PlayerVisual.QB_DROP_SET]:
		assert_bool(v.animation_player.has_animation(clip)).override_failure_message(String(clip)).is_true()


func test_a_late_start_is_still_down_in_the_stance() -> void:
	var v := _visual()
	v.controller.set_physics_process(false)
	v.set_pre_snap(true, &"G")
	_run(v, 0.5)
	v.set_pre_snap(false)
	_run(v, 0.1)
	assert_bool(v.is_stance_clip_on()).is_true()
	_snap_and_go(v, Vector3(0.0, 0.0, 1.0))
	assert_str(String(v.active_move_clip())).is_equal(String(PlayerVisual.STANCE_START_THREE_POINT))
	assert_bool(v.wants_foot_lock()).is_true()


func test_a_body_that_never_starts_rises_after_the_window() -> void:
	var v := _visual()
	v.controller.set_physics_process(false)
	v.set_pre_snap(true, &"G")
	_run(v, 0.5)
	v.set_pre_snap(false)
	_run(v, PlayerVisual.STANCE_START_WINDOW_S + 0.1)
	assert_bool(v.is_stance_clip_on()).is_false()
