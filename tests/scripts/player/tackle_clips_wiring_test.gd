# The batch-2 tackle clips wired into the game (issue #634): the paired big hit through
# TackleMotion, the dive and whiff landing from the controller's lunge, and the stumble
# the carrier keeps his feet through. Procedural poses are the fallback without the clips.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := TackleMotion.Phase
const FRAME := 1.0 / 60.0

var _tuning: TackleMotionTuning = preload("res://data/players/tackle_motion_tuning.tres")
var _tackle: Tackle
var _carrier: PlayerController
var _tackler: PlayerController
var _cv: PlayerVisual
var _tv: PlayerVisual


func before_test() -> void:
	var bus: Node = auto_free(EventsScript.new())
	_tackle = auto_free(Tackle.new()) as Tackle
	_tackle.events = bus
	add_child(_tackle)
	_carrier = _player()
	_tackler = _player()
	_carrier.tackle = _tackle
	_tackler.tackle = _tackle
	_cv = _carrier.get_node("Visual") as PlayerVisual
	_tv = _tackler.get_node("Visual") as PlayerVisual
	await await_idle_frame()
	_step(FRAME)


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.carrier_moves_need_ball = false
	add_child(body)
	body.set_physics_process(false)
	return body


func _step(seconds: float) -> void:
	for i in maxi(1, ceili(seconds / FRAME)):
		for v: PlayerVisual in [_cv, _tv]:
			v._physics_process(FRAME)
			v.animation_tree.advance(FRAME)


func _tackle_state(v: PlayerVisual) -> String:
	return String(v.animation_tree.get("parameters/tackle/current_state"))


func _move_state(v: PlayerVisual) -> String:
	return String(v.animation_tree.get(PlayerVisual.MOVE_CURRENT_STATE_PARAM))


func _big_hit() -> void:
	_tackle.tackle_attempted.emit(_carrier, _tackler, Tackle.Attempt.BIG_HIT)
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.BIG_HIT)


func test_tuning_is_valid_and_the_new_numbers_are_checked() -> void:
	assert_array(_tuning.validate()).is_empty()
	for key: String in ["big_hit_clip_s", "carrier_getup_delay_s", "carrier_getup_s"]:
		var bad := _tuning.duplicate(true) as TackleMotionTuning
		bad.set(key, 0.0)
		assert_array(bad.validate()).is_not_empty()


func test_the_new_clips_are_in_the_tree_and_retargeted() -> void:
	var prefix := String(_cv.animation_player.get_animation(PlayerVisual.IDLE).track_get_path(0)) \
			.get_slice(":", 0) + ":"
	for clip: StringName in [PlayerVisual.TACKLE_BIG_HIT_DEFENDER, PlayerVisual.TACKLE_BIG_HIT_CARRIER,
			PlayerVisual.TACKLE_DIVE_AIR, PlayerVisual.TACKLE_WHIFF_LAND, PlayerVisual.BROKEN_TACKLE_STUMBLE]:
		assert_bool(_cv.animation_player.has_animation(clip)).override_failure_message(String(clip)).is_true()
		var anim := _cv.animation_player.get_animation(clip)
		for i in anim.get_track_count():
			assert_str(String(anim.track_get_path(i))).starts_with(prefix)
	assert_int(_cv.animation_player.get_animation(PlayerVisual.TACKLE_DIVE_AIR).loop_mode) \
			.is_equal(Animation.LOOP_LINEAR)
	assert_bool(_cv.tackle_motion.big_hit_clips).is_true()


func test_a_big_hit_starts_both_clips_on_the_same_tick() -> void:
	_big_hit()
	var cm := _cv.tackle_motion
	var tm := _tv.tackle_motion
	assert_str(String(tm.active_clip())).is_equal(String(TackleMotion.CLIP_BIG_HIT_DEFENDER))
	assert_str(String(cm.active_clip())).is_equal(String(TackleMotion.CLIP_BIG_HIT_CARRIER))
	_step(0.1)
	assert_str(_tackle_state(_tv)).is_equal(String(TackleMotion.CLIP_BIG_HIT_DEFENDER))
	assert_str(_tackle_state(_cv)).is_equal(String(TackleMotion.CLIP_BIG_HIT_CARRIER))
	# The clips carry the body: no procedural pose over them.
	assert_bool(cm.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_true()
	assert_bool(tm.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_the_tackler_stays_on_his_feet_and_the_carrier_lies_then_gets_up() -> void:
	_big_hit()
	var cm := _cv.tackle_motion
	var tm := _tv.tackle_motion
	_step(_tuning.big_hit_clip_s + FRAME * 3.0)
	# The defender's clip is over and he is back to locomotion, with no procedural slide.
	assert_bool(tm.is_grounded_or_falling()).is_false()
	assert_str(String(tm.active_clip())).is_empty()
	assert_bool(tm.body_transform(0.9).is_equal_approx(Transform3D.IDENTITY)).is_true()
	_step(_tuning.blend_out_s + _tuning.recover_s + 0.2)
	assert_int(tm.phase).is_equal(Phase.NONE)
	# The carrier holds the last pose of his clip (on his back).
	assert_int(cm.phase).is_equal(Phase.DOWNED)
	assert_str(_tackle_state(_cv)).is_equal(String(TackleMotion.CLIP_BIG_HIT_CARRIER))
	# After the delay he gets up with the get_up clip, then stands.
	for i in int(_tuning.carrier_getup_delay_s / FRAME) + 5:
		if cm.phase == Phase.GETUP:
			break
		_step(FRAME)
	assert_int(cm.phase).is_equal(Phase.GETUP)
	_step(0.1)
	assert_str(String(_cv.active_move_clip())).is_equal(String(PlayerVisual.GET_UP))
	assert_str(_move_state(_cv)).is_equal(String(PlayerVisual.GET_UP))
	_step(_tuning.carrier_getup_s + 0.3)
	assert_int(cm.phase).is_equal(Phase.NONE)
	assert_str(String(_cv.active_move_clip())).is_empty()
	assert_str(_tackle_state(_cv)).is_equal("locomotion")


func test_a_reset_puts_a_downed_carrier_back_on_his_feet() -> void:
	_big_hit()
	_step(_tuning.big_hit_clip_s + 0.1)
	_cv.reset_tackle_motion()
	_step(0.2)
	assert_int(_cv.tackle_motion.phase).is_equal(Phase.NONE)
	assert_str(_tackle_state(_cv)).is_equal("locomotion")


func test_a_model_without_the_big_hit_clips_keeps_the_procedural_fall() -> void:
	for v: PlayerVisual in [_cv, _tv]:
		v._move_clips_ready[PlayerVisual.TACKLE_BIG_HIT_CARRIER] = false
	_step(FRAME)
	_big_hit()
	assert_str(String(_tv.tackle_motion.active_clip())).is_empty()
	assert_str(String(_cv.tackle_motion.active_clip())).is_empty()
	_step(_tuning.carrier_big_hit_fall_s + _tuning.tackler_big_hit_fall_s + 0.25)
	assert_int(_cv.tackle_motion.phase).is_equal(Phase.DOWNED)
	assert_int(_tv.tackle_motion.phase).is_equal(Phase.DOWNED)
	# Still down long after the get-up delay: only the clip path gets up.
	_step(_tuning.carrier_getup_delay_s + 0.5)
	assert_int(_cv.tackle_motion.phase).is_equal(Phase.DOWNED)


func _start_dive_lunge() -> void:
	_tackler.tackle = _tackle
	assert_bool(_tackler.start_tackle_lunge(Vector3(0, 0, 1), _carrier, _tackle, null,
			Tackle.Attempt.DIVE)).is_true()


func test_a_dive_lunge_plays_the_air_loop_then_the_whiff_landing() -> void:
	_tackle.tuning = _tackle.tuning if _tackle.tuning != null else load("res://data/rules/tackle_tuning.tres")
	_start_dive_lunge()
	_tackler.lunge_phase = PlayerController.LungePhase.ACTIVE
	_tv.play_action(PlayerVisual.Action.DIVE_TACKLE)
	_step(0.1)
	assert_str(String(_tv.active_move_clip())).is_equal(String(PlayerVisual.TACKLE_DIVE_AIR))
	assert_str(_move_state(_tv)).is_equal(String(PlayerVisual.TACKLE_DIVE_AIR))
	# The clip carries its own lean and height: the coded dive pitch and drop are off.
	assert_bool(_tv._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	_tackler.lunge_phase = PlayerController.LungePhase.RECOVER
	_step(0.1)
	assert_str(String(_tv.active_move_clip())).is_equal(String(PlayerVisual.TACKLE_WHIFF_LAND))
	# Fitted to the lunge's whiff recovery.
	var scale := _tv.animation_tree.get("parameters/tackle_whiff_land_scale/scale") as float
	var recover_s := _tackle.tuning.lunge_whiff_recover_s
	assert_float(_tv.animation_player.get_animation(PlayerVisual.TACKLE_WHIFF_LAND).length / scale) \
			.is_equal_approx(recover_s, 0.01)
	_tackler.lunge_phase = PlayerController.LungePhase.NONE
	_step(0.3)
	assert_str(String(_tv.active_move_clip())).is_empty()
	assert_str(_move_state(_tv)).is_equal("locomotion")


func test_a_wrap_lunge_and_a_missing_dive_clip_use_the_procedural_pose() -> void:
	_tackle.tuning = _tackle.tuning if _tackle.tuning != null else load("res://data/rules/tackle_tuning.tres")
	_tackler.lunge_phase = PlayerController.LungePhase.ACTIVE
	_tackler._lunge_attempt = Tackle.Attempt.WRAP
	_tv._move_clips_ready[TacklingClips.TACKLE_LUNGE_WRAP] = false
	_step(0.1)
	assert_str(String(_tv.active_move_clip())).is_empty()
	_tackler._lunge_attempt = Tackle.Attempt.DIVE
	_tv._move_clips_ready[PlayerVisual.TACKLE_DIVE_AIR] = false
	_tv.play_action(PlayerVisual.Action.DIVE_TACKLE)
	_step(0.1)
	assert_str(String(_tv.active_move_clip())).is_empty()
	assert_bool(_tv._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_a_stumble_plays_the_clip_instead_of_the_coded_recoil() -> void:
	_tackle.tuning = _tackle.tuning if _tackle.tuning != null else load("res://data/rules/tackle_tuning.tres")
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.STUMBLE)
	_step(0.1)
	assert_str(String(_cv.active_move_clip())).is_equal(String(PlayerVisual.BROKEN_TACKLE_STUMBLE))
	assert_str(_move_state(_cv)).is_equal(String(PlayerVisual.BROKEN_TACKLE_STUMBLE))
	assert_int(_cv.current_action()).is_equal(PlayerVisual.Action.NONE)
	var scale := _cv.animation_tree.get("parameters/broken_tackle_stumble_scale/scale") as float
	assert_float(_cv.animation_player.get_animation(PlayerVisual.BROKEN_TACKLE_STUMBLE).length / scale) \
			.is_equal_approx(_tackle.tuning.stumble_recover_s, 0.02)
	_step(0.6)
	assert_str(String(_cv.active_move_clip())).is_empty()
	assert_str(_move_state(_cv)).is_equal("locomotion")


func test_a_stumble_without_the_clip_keeps_the_coded_recoil() -> void:
	_cv._move_clips_ready[PlayerVisual.BROKEN_TACKLE_STUMBLE] = false
	_tackle.tackle_resolved.emit(_carrier, _tackler, Tackle.Outcome.STUMBLE)
	_step(0.05)
	assert_str(String(_cv.active_move_clip())).is_empty()
	assert_int(_cv.current_action()).is_equal(PlayerVisual.Action.HIT_REACT)
