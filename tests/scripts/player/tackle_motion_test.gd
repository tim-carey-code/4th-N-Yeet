# Tests for tackle animations (issue #421): #508 Blender wrap clips on
# AnimationTree/AnimationPlayer, procedural Dive/Big-Hit fallback, and clean
# reset to locomotion.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const Channel := CarrierPose.Channel
const Phase := TackleMotion.Phase
const Role := TackleMotion.Role
const Style := TackleMotion.Style
const FRAME := 1.0 / 60.0

var _tuning: TackleMotionTuning = preload("res://data/players/tackle_motion_tuning.tres")
var _bus: Node
var _tackle: Tackle
var _carrier: PlayerController
var _tackler: PlayerController
var _carrier_vis: PlayerVisual
var _tackler_vis: PlayerVisual


func before_test() -> void:
	_bus = auto_free(EventsScript.new())
	_tackle = auto_free(Tackle.new()) as Tackle
	_tackle.events = _bus
	add_child(_tackle)
	_carrier = _player()
	_tackler = _player()
	_carrier.tackle = _tackle
	_tackler.tackle = _tackle
	_carrier_vis = _carrier.get_node("Visual") as PlayerVisual
	_tackler_vis = _tackler.get_node("Visual") as PlayerVisual
	await await_idle_frame()
	# One physics tick so both PlayerVisuals & TackleMotions connect to _tackle.
	_step_both(FRAME)


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.carrier_moves_need_ball = false
	add_child(body)
	body.set_physics_process(false)
	return body


func _step_both(seconds: float) -> void:
	for i in maxi(1, ceili(seconds / FRAME)):
		_carrier_vis._physics_process(FRAME)
		_tackler_vis._physics_process(FRAME)
		_carrier_vis.animation_tree.advance(FRAME)
		_tackler_vis.animation_tree.advance(FRAME)


func test_tuning_is_valid_and_catches_mistakes() -> void:
	assert_array(_tuning.validate()).is_empty()
	for bad: Array in [
			["blend_in_s", 0.0],
			["wrap_clip_s", 0.0],
			["tackler_dive_engage", null],
			["carrier_big_hit_down", null],
			["tackle_anchor_lerp_s", -0.01],
			["tackle_anchor_distance_m", -0.1],
			["tackle_slide_decel_mps2", -1.0]]:
		var t := _tuning.duplicate() as TackleMotionTuning
		t.set(bad[0], bad[1])
		assert_array(t.validate()).override_failure_message("%s was accepted" % bad[0]).is_not_empty()


func test_wrap_tackle_plays_blender_clips_and_holds_grounded_pose() -> void:
	assert_bool(_tackler_vis.animation_player.has_animation(PlayerVisual.TACKLE_WRAP_DEFENDER)).is_true()
	assert_bool(_carrier_vis.animation_player.has_animation(PlayerVisual.TACKLE_WRAP_CARRIER)).is_true()

	var tackler_skel := _tackler_vis.find_child("Skeleton3D", true, false) as Skeleton3D
	var carrier_skel := _carrier_vis.find_child("Skeleton3D", true, false) as Skeleton3D
	var t_hips := tackler_skel.find_bone("Hips")
	var c_hips := carrier_skel.find_bone("Hips")
	var t_idle_hips := tackler_skel.get_bone_pose_position(t_hips)
	var c_idle_hips := carrier_skel.get_bone_pose_position(c_hips)

	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.WRAP)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)
	_step_both(FRAME)

	var cm := _carrier_vis.tackle_motion
	var tm := _tackler_vis.tackle_motion
	assert_int(cm.role).is_equal(Role.CARRIER)
	assert_int(cm.style).is_equal(Style.WRAP)
	assert_int(cm.phase).is_equal(Phase.TAKEDOWN)
	assert_str(String(cm.active_clip())).is_equal("tackle_wrap_carrier")
	assert_int(tm.role).is_equal(Role.TACKLER)
	assert_int(tm.style).is_equal(Style.WRAP)
	assert_int(tm.phase).is_equal(Phase.TAKEDOWN)
	assert_str(String(tm.active_clip())).is_equal("tackle_wrap_defender")

	# AnimationTree switched to the #508 clips; procedural body_transform stays IDENTITY.
	assert_str(String(_tackler_vis.animation_tree.get("parameters/tackle/current_state"))) \
			.is_equal("tackle_wrap_defender")
	assert_str(String(_carrier_vis.animation_tree.get("parameters/tackle/current_state"))) \
			.is_equal("tackle_wrap_carrier")
	assert_bool(tm.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_true()
	assert_bool(cm.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_true()

	# Advance past clip length into DOWNED: both hold the grounded turf pose.
	_step_both(_tuning.wrap_clip_s + 0.1)
	assert_int(cm.phase).is_equal(Phase.DOWNED)
	assert_int(tm.phase).is_equal(Phase.DOWNED)
	assert_float(tackler_skel.get_bone_pose_position(t_hips).distance_to(t_idle_hips)).is_greater(0.3)
	assert_float(carrier_skel.get_bone_pose_position(c_hips).distance_to(c_idle_hips)).is_greater(0.3)

	# Both players stay visibly down for the full 1.8 s ground-hold window.
	_step_both(1.8)
	assert_int(cm.phase).is_equal(Phase.DOWNED)
	assert_int(tm.phase).is_equal(Phase.DOWNED)
	assert_str(String(_tackler_vis.animation_tree.get("parameters/tackle/current_state"))) \
			.is_equal("tackle_wrap_defender")
	assert_str(String(_carrier_vis.animation_tree.get("parameters/tackle/current_state"))) \
			.is_equal("tackle_wrap_carrier")


func test_dive_tackle_extends_head_first_with_outstretched_arms_and_lands_flat() -> void:
	# The procedural dive-down is the fallback for a model without tackle_whiff_land.
	_tackler_vis._move_clips_ready[PlayerVisual.TACKLE_WHIFF_LAND] = false
	_step_both(FRAME)
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.DIVE)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)

	var tm := _tackler_vis.tackle_motion
	var cm := _carrier_vis.tackle_motion
	assert_int(tm.style).is_equal(Style.DIVE)
	assert_int(tm.phase).is_equal(Phase.TAKEDOWN)
	assert_str(String(tm.active_clip())).is_equal("")
	assert_int(cm.phase).is_equal(Phase.TAKEDOWN)
	assert_str(String(cm.active_clip())).is_equal("tackle_wrap_carrier")

	# Head-first horizontal extension with both arms outstretched forward.
	_step_both(_tuning.blend_in_s * 1.2)
	assert_float(tm.current[Channel.BODY].x).is_greater(60.0)
	assert_float(tm.current[Channel.LEFT_ARM].z).is_greater(0.8)
	assert_float(tm.current[Channel.RIGHT_ARM].z).is_greater(0.8)

	var skeleton := _tackler_vis.find_child("Skeleton3D", true, false) as Skeleton3D
	_tackler_vis.animation_tree.advance(FRAME)
	assert_float(_arm_extension(skeleton, "Left")).is_greater(0.92)
	assert_float(_arm_extension(skeleton, "Right")).is_greater(0.92)

	# Finishes flat on the turf for both tackler and carrier.
	_step_both(_tuning.wrap_clip_s + 0.1)
	assert_int(tm.phase).is_equal(Phase.DOWNED)
	assert_int(cm.phase).is_equal(Phase.DOWNED)
	assert_float(tm.current[Channel.BODY].x).is_greater(75.0)
	assert_float(tm.current[Channel.SHIFT].y).is_less(-0.5)


func test_a_dive_that_connects_lands_on_the_turf_in_the_landing_clip() -> void:
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.DIVE)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)
	var tm := _tackler_vis.tackle_motion
	assert_bool(tm.dive_lands_on_clip()).is_true()
	_step_both(FRAME * 2)
	assert_str(String(_tackler_vis.active_move_clip())).is_equal("tackle_whiff_land")
	# No procedural pose on top: it hung him at hip height on the carrier.
	assert_bool(tm.body_transform(1.0).is_equal_approx(Transform3D.IDENTITY)).is_true()
	# He stays down in it, held where the slide stops.
	_step_both(_tuning.wrap_clip_s + 0.5)
	assert_int(tm.phase).is_equal(Phase.DOWNED)
	assert_str(String(_tackler_vis.active_move_clip())).is_equal("tackle_whiff_land")
	assert_float(_tackler_vis._clip_scale(PlayerVisual.TACKLE_WHIFF_LAND)).is_equal(0.0)
	# A new play stands him up.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.WHISTLE, false)
	assert_bool(tm.dive_lands_on_clip()).is_false()


func test_big_hit_skips_struggle_and_knocks_carrier_straight_back_flat() -> void:
	# The procedural big hit is the fallback for a model without the #634 clips.
	for vis: PlayerVisual in [_carrier_vis, _tackler_vis]:
		vis._move_clips_ready[PlayerVisual.TACKLE_BIG_HIT_DEFENDER] = false
	_step_both(FRAME)
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.BIG_HIT)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.BIG_HIT)

	var cm := _carrier_vis.tackle_motion
	var tm := _tackler_vis.tackle_motion
	assert_int(cm.style).is_equal(Style.BIG_HIT)
	assert_int(cm.phase).is_equal(Phase.TAKEDOWN)
	assert_int(tm.style).is_equal(Style.BIG_HIT)
	assert_int(tm.phase).is_equal(Phase.TAKEDOWN)

	_step_both(_tuning.blend_in_s * 1.2)
	# Carrier pitches sharply backward while tackler drives lowered shoulder forward.
	assert_float(cm.current[Channel.BODY].x).is_less(-30.0)
	assert_float(tm.current[Channel.BODY].x).is_greater(35.0)
	assert_float(absf(tm.current[Channel.CHEST].y)).is_greater(10.0)

	_step_both(_tuning.carrier_big_hit_fall_s + _tuning.tackler_big_hit_fall_s + 0.25)
	assert_int(cm.phase).is_equal(Phase.DOWNED)
	assert_int(tm.phase).is_equal(Phase.DOWNED)
	assert_float(cm.current[Channel.BODY].x).is_less(-70.0)
	assert_float(cm.current[Channel.SHIFT].y).is_less(-0.45)
	assert_float(cm.current[Channel.SHIFT].z).is_less(-0.2)
	assert_float(tm.current[Channel.BODY].x).is_greater(70.0)


func test_broken_tackle_recovers_tackler_and_keeps_carrier_upright() -> void:
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.WRAP)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.BROKEN_TACKLE)

	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.NONE)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.RECOVER)

	_step_both(_tuning.recover_s + _tuning.blend_out_s + 0.1)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.NONE)
	assert_bool(_tackler_vis.tackle_motion.is_active()).is_false()
	assert_bool(_tackler_vis.tackle_motion.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_wall_pinned_brings_both_carrier_and_defender_down() -> void:
	_tackle.wall_pinned.emit(_carrier, _tackler)
	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.TAKEDOWN)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.TAKEDOWN)
	assert_str(String(_carrier_vis.tackle_motion.active_clip())).is_equal("tackle_wrap_carrier")
	assert_str(String(_tackler_vis.tackle_motion.active_clip())).is_equal("tackle_wrap_defender")
	_step_both(_tuning.wrap_clip_s + 0.1)
	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.DOWNED)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.DOWNED)


func test_posed_bones_do_not_build_up_across_frames() -> void:
	var skeleton := _tackler_vis.find_child("Skeleton3D", true, false) as Skeleton3D
	_tackler_vis.apply(0.0, false, false)
	_tackler_vis.animation_tree.advance(0.0)
	var chest := skeleton.find_bone(CarrierMotion.CHEST_BONE)
	var idle_rot := skeleton.get_bone_pose_rotation(chest)

	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.BIG_HIT)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.BIG_HIT)
	_step_both(_tuning.blend_in_s * 2.0)
	_tackler_vis.animation_tree.advance(0.0)
	var posed_rot := skeleton.get_bone_pose_rotation(chest)
	assert_float(idle_rot.angle_to(posed_rot)).is_greater(0.05)

	for i in 20:
		_tackler_vis.animation_tree.advance(0.0)
	assert_float(posed_rot.angle_to(skeleton.get_bone_pose_rotation(chest))).is_equal_approx(0.0, 0.01)


func test_reset_and_pre_snap_phase_restore_standing_cleanly() -> void:
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.WRAP)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)
	_step_both(_tuning.wrap_clip_s + 0.1)
	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.DOWNED)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.DOWNED)

	# Direct visual reset (used by Match._line_up on PLAY_CALL preview & PRE_SNAP).
	_carrier_vis.reset_tackle_motion()
	_carrier_vis.animation_tree.advance(0.1)
	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.NONE)
	assert_bool(_carrier_vis.tackle_motion.is_active()).is_false()
	assert_str(String(_carrier_vis.animation_tree.get("parameters/tackle/current_state"))) \
			.is_equal("locomotion")

	# PRE_SNAP phase signal also resets automatically.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_tackler_vis._physics_process(FRAME)
	_tackler_vis.animation_tree.advance(0.1)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.NONE)
	assert_bool(_tackler_vis.tackle_motion.is_active()).is_false()
	assert_str(String(_tackler_vis.animation_tree.get("parameters/tackle/current_state"))) \
			.is_equal("locomotion")


func test_wrap_tackle_starts_paired_slide_with_combined_momentum_and_anchor_lerp() -> void:
	_carrier.global_position = Vector3(0.0, 0.0, 0.0)
	_carrier.velocity = Vector3(0.0, 0.0, 8.0)
	_tackler.global_position = Vector3(0.0, 0.0, 1.5)
	_tackler.rotation.y = PI # facing -Z toward carrier
	_tackler.velocity = Vector3(0.0, 0.0, -4.0)

	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.WRAP)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)

	assert_bool(_carrier.is_tackle_sliding()).is_true()
	assert_bool(_tackler.is_tackle_sliding()).is_true()
	# Equal default mass (95 kg): combined momentum velocity is (8 - 4) / 2 = +2.0 m/s in Z.
	assert_float(_carrier.velocity.z).is_equal_approx(2.0, 0.01)
	assert_float(_tackler.velocity.z).is_equal_approx(2.0, 0.01)

	# Steering is disabled during the paired slide; tackler lerps to carrier's front anchor (+0.75 m Z).
	_carrier.move_command = Vector3(1.0, 0.0, 0.0)
	_tackler.move_command = Vector3(-1.0, 0.0, 0.0)
	for i in ceili(_tuning.tackle_anchor_lerp_s / FRAME) + 1:
		_carrier.physics_step(FRAME)
		_tackler.physics_step(FRAME)
	assert_float(_carrier.velocity.x).is_equal_approx(0.0, 0.001)
	assert_float(_tackler.velocity.x).is_equal_approx(0.0, 0.001)
	assert_float(_carrier.global_position.z).is_greater(0.0)
	assert_float(_tackler.global_position.z).is_equal_approx(
			_carrier.global_position.z + _tuning.tackle_anchor_distance_m, 0.02)

	# Slide decelerates to rest.
	for i in 20:
		_carrier.physics_step(FRAME)
		_tackler.physics_step(FRAME)
	assert_float(Vector2(_carrier.velocity.x, _carrier.velocity.z).length()).is_equal_approx(0.0, 0.001)
	assert_float(Vector2(_tackler.velocity.x, _tackler.velocity.z).length()).is_equal_approx(0.0, 0.001)

	# PRE_SNAP clears the paired slide.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_carrier._on_match_phase_changed(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_tackler._on_match_phase_changed(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	assert_bool(_carrier.is_tackle_sliding()).is_false()
	assert_bool(_tackler.is_tackle_sliding()).is_false()


func test_play_call_clears_tackle_slide_so_formation_preview_does_not_drag_tackler() -> void:
	_carrier.global_position = Vector3(-5.0, 0.0, 5.0)
	_carrier.velocity = Vector3(0.0, 0.0, 6.0)
	_tackler.global_position = Vector3(-5.0, 0.0, 6.0)
	_tackler.rotation.y = PI
	_tackler.velocity = Vector3(0.0, 0.0, -2.0)

	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.WRAP)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)
	assert_bool(_carrier.is_tackle_sliding()).is_true()
	assert_bool(_tackler.is_tackle_sliding()).is_true()

	# WHISTLE preserves the slide.
	_carrier._on_match_phase_changed(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	_tackler._on_match_phase_changed(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_bool(_carrier.is_tackle_sliding()).is_true()
	assert_bool(_tackler.is_tackle_sliding()).is_true()

	# PLAY_CALL clears the slide so Match._preview_formations can line players up without re-anchoring.
	_carrier._on_match_phase_changed(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	_tackler._on_match_phase_changed(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	assert_bool(_carrier.is_tackle_sliding()).is_false()
	assert_bool(_tackler.is_tackle_sliding()).is_false()

	var preview_pos := Vector3(10.0, 0.0, -10.0)
	_tackler.global_position = preview_pos
	_tackler.velocity = Vector3.ZERO
	_tackler.movement.sync_velocity(Vector3.ZERO)
	_tackler.move_command = Vector3.ZERO
	for i in 10:
		_carrier.physics_step(FRAME)
		_tackler.physics_step(FRAME)
	var flat_pos := Vector2(_tackler.global_position.x, _tackler.global_position.z)
	assert_vector(flat_pos).is_equal_approx(Vector2(preview_pos.x, preview_pos.z), Vector2(0.001, 0.001))


func _arm_extension(skeleton: Skeleton3D, side: String) -> float:
	var at := func(bone: String) -> Vector3:
		return skeleton.get_bone_global_pose(skeleton.find_bone(side + bone)).origin
	var shoulder: Vector3 = at.call("UpperArm")
	var elbow: Vector3 = at.call("LowerArm")
	var hand: Vector3 = at.call("Hand")
	return shoulder.distance_to(hand) / (shoulder.distance_to(elbow) + elbow.distance_to(hand))
