# Tests for bone-level tackle wrap, dive, big-hit, carrier struggle/takedown,
# and grounded hold animations (issue #421).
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


func test_tuning_is_valid_and_catches_mistakes() -> void:
	assert_array(_tuning.validate()).is_empty()
	for bad: Array in [
			["blend_in_s", 0.0],
			["carrier_struggle_s", 0.0],
			["carrier_struggle_churn_hz", -1.0],
			["carrier_struggle_leg_amp", 1.5],
			["carrier_struggle_push_m", -0.2],
			["tackler_wrap_engage", null],
			["carrier_big_hit_down", null]]:
		var t := _tuning.duplicate() as TackleMotionTuning
		t.set(bad[0], bad[1])
		assert_array(t.validate()).override_failure_message("%s was accepted" % bad[0]).is_not_empty()


func test_wrap_tackle_poses_tackler_and_carrier_through_struggle_to_downed() -> void:
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.WRAP)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)

	var cm := _carrier_vis.tackle_motion
	var tm := _tackler_vis.tackle_motion
	assert_int(cm.role).is_equal(Role.CARRIER)
	assert_int(cm.phase).is_equal(Phase.STRUGGLE)
	assert_int(tm.role).is_equal(Role.TACKLER)
	assert_int(tm.style).is_equal(Style.WRAP)
	assert_int(tm.phase).is_equal(Phase.STRUGGLE)

	# During wrap engage/struggle: tackler arms reach forward and forearms clamp inward.
	_step_both(_tuning.blend_in_s * 1.5)
	assert_float(tm.current[Channel.LEFT_ARM].z).is_greater(0.6)
	assert_float(tm.current[Channel.RIGHT_ARM].z).is_greater(0.6)
	assert_float(tm.current[Channel.LEFT_FOREARM].x).is_less(-0.3)
	assert_float(tm.current[Channel.RIGHT_FOREARM].x).is_greater(0.3)

	# Carrier pumps legs during struggle (thigh forward/back oscillates over half a cycle).
	var thigh_a := cm.current[Channel.LEFT_THIGH].z
	_step_both(0.5 / _tuning.carrier_struggle_churn_hz)
	var thigh_b := cm.current[Channel.LEFT_THIGH].z
	assert_float(absf(thigh_a - thigh_b)).is_greater(0.15)
	assert_float(cm.current[Channel.SHIFT].z).is_greater(0.05)

	# Advance past struggle into TAKEDOWN, then into DOWNED.
	_step_both(_tuning.carrier_struggle_s)
	assert_int(cm.phase).is_equal(Phase.TAKEDOWN)
	assert_int(tm.phase).is_equal(Phase.TAKEDOWN)

	_step_both(_tuning.carrier_wrap_takedown_s + 0.25)
	assert_int(cm.phase).is_equal(Phase.DOWNED)
	assert_int(tm.phase).is_equal(Phase.DOWNED)
	assert_float(cm.current[Channel.BODY].x).is_greater(70.0)
	assert_float(cm.current[Channel.SHIFT].y).is_less(-0.45)
	assert_float(tm.current[Channel.BODY].x).is_greater(70.0)
	assert_float(tm.current[Channel.SHIFT].y).is_less(-0.45)

	# Both players stay visibly down for the full ground-hold window.
	_step_both(1.8)
	assert_int(cm.phase).is_equal(Phase.DOWNED)
	assert_int(tm.phase).is_equal(Phase.DOWNED)


func test_dive_tackle_extends_head_first_with_outstretched_arms_and_lands_flat() -> void:
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.DIVE)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)

	var tm := _tackler_vis.tackle_motion
	var cm := _carrier_vis.tackle_motion
	assert_int(tm.style).is_equal(Style.DIVE)
	assert_int(tm.phase).is_equal(Phase.TAKEDOWN)
	assert_int(cm.phase).is_equal(Phase.STRUGGLE)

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
	_step_both(_tuning.carrier_struggle_s + _tuning.carrier_wrap_takedown_s + 0.25)
	assert_int(tm.phase).is_equal(Phase.DOWNED)
	assert_int(cm.phase).is_equal(Phase.DOWNED)
	assert_float(tm.current[Channel.BODY].x).is_greater(75.0)
	assert_float(tm.current[Channel.SHIFT].y).is_less(-0.5)


func test_big_hit_skips_struggle_and_knocks_carrier_straight_back_flat() -> void:
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.BIG_HIT)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.BIG_HIT)

	var cm := _carrier_vis.tackle_motion
	var tm := _tackler_vis.tackle_motion
	# Carrier skips struggle completely and drops straight back onto the turf.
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
	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.STRUGGLE)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.STRUGGLE)
	_step_both(_tuning.carrier_struggle_s + _tuning.carrier_wrap_takedown_s + 0.25)
	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.DOWNED)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.DOWNED)


func test_posed_bones_do_not_build_up_across_frames() -> void:
	var skeleton := _tackler_vis.find_child("Skeleton3D", true, false) as Skeleton3D
	_tackler_vis.apply(0.0, false, false)
	_tackler_vis.animation_tree.advance(0.0)
	var chest := skeleton.find_bone(CarrierMotion.CHEST_BONE)
	var idle_rot := skeleton.get_bone_pose_rotation(chest)

	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.WRAP)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.WRAP)
	_step_both(_tuning.blend_in_s * 2.0)
	_tackler_vis.animation_tree.advance(0.0)
	var posed_rot := skeleton.get_bone_pose_rotation(chest)
	assert_float(idle_rot.angle_to(posed_rot)).is_greater(0.05)

	for i in 20:
		_tackler_vis.animation_tree.advance(0.0)
	assert_float(posed_rot.angle_to(skeleton.get_bone_pose_rotation(chest))).is_equal_approx(0.0, 0.01)


func test_reset_and_pre_snap_phase_restore_standing_cleanly() -> void:
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.BIG_HIT)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.BIG_HIT)
	_step_both(_tuning.carrier_big_hit_fall_s + 0.3)
	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.DOWNED)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.DOWNED)

	# Direct visual reset (used by Match._line_up on PLAY_CALL preview & PRE_SNAP).
	_carrier_vis.reset_tackle_motion()
	assert_int(_carrier_vis.tackle_motion.phase).is_equal(Phase.NONE)
	assert_bool(_carrier_vis.tackle_motion.is_active()).is_false()
	assert_bool(_carrier_vis.tackle_motion.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_true()

	# PRE_SNAP phase signal also resets automatically.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	assert_int(_tackler_vis.tackle_motion.phase).is_equal(Phase.NONE)
	assert_bool(_tackler_vis.tackle_motion.is_active()).is_false()


func _arm_extension(skeleton: Skeleton3D, side: String) -> float:
	var at := func(bone: String) -> Vector3:
		return skeleton.get_bone_global_pose(skeleton.find_bone(side + bone)).origin
	var shoulder: Vector3 = at.call("UpperArm")
	var elbow: Vector3 = at.call("LowerArm")
	var hand: Vector3 = at.call("Hand")
	return shoulder.distance_to(hand) / (shoulder.distance_to(elbow) + elbow.distance_to(hand))
