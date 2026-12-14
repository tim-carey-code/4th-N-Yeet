# The batch-5 style clips wired into PlayerVisual (issue #745): the three style runs, the
# two trick throws, the style hurdle, the style stiff arm and the jarred fumble. Each is
# checked for its trigger, its fitted speed or seek, its mirroring for a left-hander and
# the coded pose that stays as the fallback when the clip is taken out of the library.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const FRAME := 1.0 / 60.0
const STYLE_CLIPS: Array[StringName] = [PlayerVisual.STYLE_RUN_THROUGH_LEGS, PlayerVisual.STYLE_RUN_BACKWARDS,
		PlayerVisual.STYLE_RUN_DANCE, PlayerVisual.QB_THROW_BEHIND_BACK, PlayerVisual.QB_THROW_THROUGH_LEGS,
		PlayerVisual.FUMBLE_JARRED]
## Aims in the body's own axes (facing +Z, his left is +X): a right-hander throws through
## his legs toward the left and behind his back toward the right (trick_for).
const AIM_THROUGH_LEGS := Vector3(-1.0, 0.0, 0.2)
const AIM_BEHIND_BACK := Vector3(1.0, 0.0, 0.2)

var _tackle: Tackle


func before_test() -> void:
	var bus: Node = auto_free(EventsScript.new())
	_tackle = auto_free(Tackle.new()) as Tackle
	_tackle.events = bus
	_tackle.tuning = load("res://data/rules/tackle_tuning.tres")
	add_child(_tackle)


func after_test() -> void:
	PlayerVisual._move_clip_cache.clear()
	UpperBodyLayer._clip_cache.clear()


func _player(left_handed := false, roster_index := -1) -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.carrier_moves_need_ball = false
	body.roster_index = roster_index
	if left_handed:
		var data := PlayerData.new()
		data.dominant_hand = PlayerData.Hand.LEFT
		body.player_data = data
	body.tackle = _tackle
	add_child(body)
	body.set_physics_process(false)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _step(v: PlayerVisual, seconds: float) -> void:
	for i in maxi(1, ceili(seconds / FRAME)):
		v._physics_process(FRAME)
		v.animation_tree.advance(FRAME)


func _on(v: PlayerVisual) -> String:
	return String(v.active_move_clip())


func _scale(v: PlayerVisual, clip: StringName) -> float:
	return v.animation_tree.get("parameters/%s_scale/scale" % clip) as float


## Takes a clip out of the player's library, as if its file were missing.
func _uninstall(v: PlayerVisual, clip: StringName) -> void:
	var lib := v.animation_player.get_animation_library(&"")
	if lib.has_animation(clip):
		lib.remove_animation(clip)
	v._move_clips_ready.erase(clip)


func _length(v: PlayerVisual, clip: StringName) -> float:
	return v.animation_player.get_animation(clip).length


# --- the files ---------------------------------------------------------------

func test_the_style_clips_load_with_the_authored_lengths_and_loops() -> void:
	var v := _visual(_player())
	for clip: StringName in STYLE_CLIPS:
		assert_bool(v._has_move_clip(clip)).override_failure_message(String(clip)).is_true()
	assert_bool(v.animation_player.has_animation(PlayerVisual.STYLE_STIFF_ARM)).is_true()
	for clip: StringName in PlayerVisual.STYLE_RUN_CLIPS:
		assert_float(_length(v, clip)).is_equal_approx(22.0 / 30.0, 0.001)
		assert_int(v.animation_player.get_animation(clip).loop_mode).is_equal(Animation.LOOP_LINEAR)
	assert_float(_length(v, PlayerVisual.QB_THROW_BEHIND_BACK)).is_equal_approx(17.0 / 30.0, 0.001)
	assert_float(_length(v, PlayerVisual.QB_THROW_THROUGH_LEGS)).is_equal_approx(20.0 / 30.0, 0.001)
	assert_float(_length(v, PlayerVisual.FUMBLE_JARRED)).is_equal_approx(0.5, 0.001)
	assert_float(v.animation_player.get_animation(PlayerVisual.STYLE_STIFF_ARM).length) \
			.is_equal_approx(v.animation_player.get_animation(&"stiff_arm").length, 0.001)
	# Retargeted onto this model's skeleton.
	var prefix := String(v.animation_player.get_animation(PlayerVisual.IDLE).track_get_path(0)).get_slice(":", 0) + ":"
	for clip: StringName in STYLE_CLIPS:
		var anim := v.animation_player.get_animation(clip)
		for i in anim.get_track_count():
			assert_str(String(anim.track_get_path(i))).starts_with(prefix)


func test_the_release_frames_are_the_authored_marks() -> void:
	assert_float(PlayerVisual.THROW_CLIP_RELEASE_S[PlayerVisual.QB_THROW_BEHIND_BACK]).is_equal_approx(10.0 / 30.0, 0.0001)
	assert_float(PlayerVisual.THROW_CLIP_RELEASE_S[PlayerVisual.QB_THROW_THROUGH_LEGS]).is_equal_approx(9.0 / 30.0, 0.0001)


func test_a_left_handers_ball_hand_clips_are_mirrored_copies() -> void:
	var right := _visual(_player())
	var left := _visual(_player(true))
	for clip: StringName in STYLE_CLIPS:
		assert_bool(PlayerVisual.MOVE_CLIPS[clip].get("ball_hand", false)).override_failure_message(String(clip)).is_true()
		var a := right.animation_player.get_animation(clip)
		var b := left.animation_player.get_animation(clip)
		# A mirrored clip swaps left and right bones: some track's bone is on the other side.
		var differs := false
		for i in mini(a.get_track_count(), b.get_track_count()):
			if String(a.track_get_path(i)) != String(b.track_get_path(i)):
				differs = true
				break
		if not differs:
			for i in a.get_track_count():
				var bone := String(a.track_get_path(i)).get_slice(":", 1)
				if (bone.begins_with("Left") or bone.begins_with("Right")) and b.find_track(a.track_get_path(i), a.track_get_type(i)) >= 0:
					differs = true
					break
		assert_bool(differs).override_failure_message(String(clip)).is_true()
	assert_bool(UpperBodyLayer.CLIPS[PlayerVisual.STYLE_STIFF_ARM].get("ball_hand", false)).is_true()


# --- style runs --------------------------------------------------------------

## The roster index whose pick from style_run_order is this FlairPose.StyleRun.
func _roster_for(v: PlayerVisual, kind: int) -> int:
	return v.flair.style_run_order.find(kind)


func _style_runner(kind: int, left_handed := false) -> PlayerVisual:
	var probe := _visual(_player())
	var body := _player(left_handed, _roster_for(probe, kind))
	var v := _visual(body)
	body._style_run = true
	return v


func test_each_style_run_plays_its_own_clip_in_place_of_the_coded_pose() -> void:
	for kind in FlairPose.StyleRun.size():
		var v := _style_runner(kind)
		_step(v, 0.4)
		var clip := PlayerVisual.STYLE_RUN_CLIPS[kind]
		assert_str(_on(v)).override_failure_message("kind %d" % kind).is_equal(String(clip))
		assert_str(String(v.style_run_clip())).is_equal(String(clip))
		# The coded fold, half-turn and sway are off while the clip draws them.
		assert_bool(v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).override_failure_message("kind %d" % kind).is_true()
		assert_float(v._style_run_blend).is_equal(1.0)


func test_the_coded_style_run_pose_is_the_fallback_without_the_clip() -> void:
	for kind in FlairPose.StyleRun.size():
		var v := _style_runner(kind)
		_uninstall(v, PlayerVisual.STYLE_RUN_CLIPS[kind])
		_step(v, 0.4)
		assert_str(_on(v)).is_empty()
		assert_bool(v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).override_failure_message("kind %d" % kind).is_false()


func test_the_style_run_clip_ends_with_the_run_and_blends_over_the_flair_blend_time() -> void:
	var v := _style_runner(FlairPose.StyleRun.DANCE)
	_step(v, 0.1)
	assert_str(_on(v)).is_equal(String(PlayerVisual.STYLE_RUN_DANCE))
	assert_float(v._move_node.xfade_time).is_equal_approx(v.flair.style_run_blend_s, 0.0001)
	v.controller._style_run = false
	_step(v, 0.1)
	assert_str(_on(v)).is_empty()
	# Out of the clip it is the same blend; a juke or a hurdle keeps the usual short one.
	assert_float(v._move_node.xfade_time).is_equal_approx(v.flair.style_run_blend_s, 0.0001)
	var w := _visual(_player())
	w.controller.carrier_moves.start_hurdle(false)
	w.controller.hurdled.emit()
	_step(w, 0.1)
	assert_float(w._move_node.xfade_time).is_equal_approx(PlayerVisual.MOVE_XFADE_S, 0.0001)


func test_a_celebration_takes_the_body_out_of_the_style_run_clip() -> void:
	var v := _style_runner(FlairPose.StyleRun.BACKWARDS)
	_step(v, 0.1)
	assert_str(_on(v)).is_equal(String(PlayerVisual.STYLE_RUN_BACKWARDS))
	v.controller.celebrated.emit(0)
	_step(v, 0.1)
	# The celebration's own clip drives the body now (#738): the style run clip is out.
	assert_str(_on(v)).is_equal(String(PlayerVisual.CELEBRATE_SPIKE))


func test_the_backwards_clip_replaces_the_coded_half_turn() -> void:
	var v := _style_runner(FlairPose.StyleRun.BACKWARDS)
	_step(v, 0.4)
	# The coded pose turns the body PI about the hips; the authored clip is facing back itself.
	assert_float(absf((v._flair_pose.basis * Vector3.BACK).z - 1.0)).is_less(0.001)
	var coded := _style_runner(FlairPose.StyleRun.BACKWARDS)
	_uninstall(coded, PlayerVisual.STYLE_RUN_BACKWARDS)
	_step(coded, 0.4)
	assert_float((coded._flair_pose.basis * Vector3.BACK).z).is_less(-0.9)


func test_style_run_clips_play_at_the_runs_stride_rate() -> void:
	# Two steps in 22 frames is a little over the 2.8 steps a second of the run clips.
	var length := 22.0 / 30.0
	assert_float(PlayerVisual.style_run_clip_scale(length, 1.0, 2.8)).is_equal_approx(length * 2.8 * 0.5, 0.0001)
	assert_float(PlayerVisual.style_run_clip_scale(length, 0.6, 2.8)).is_equal_approx(length * 2.8 * 0.3, 0.0001)
	assert_float(PlayerVisual.style_run_clip_scale(length, 0.0, 2.8)).is_equal(0.0)
	assert_float(PlayerVisual.style_run_clip_scale(0.0, 1.0, 2.8)).is_equal(1.0)
	var v := _style_runner(FlairPose.StyleRun.THROUGH_LEGS)
	v.controller.movement.sync_velocity(Vector3(0.0, 0.0, v.tuning.jog_speed_mps * 0.7))
	_step(v, 0.2)
	assert_str(_on(v)).is_equal(String(PlayerVisual.STYLE_RUN_THROUGH_LEGS))
	assert_float(v.time_scale).is_less(1.0)
	assert_float(_scale(v, PlayerVisual.STYLE_RUN_THROUGH_LEGS)).is_equal_approx(
			_length(v, PlayerVisual.STYLE_RUN_THROUGH_LEGS) * v.tuning.stride_hz * v.time_scale * 0.5, 0.02)
	v.controller.movement.sync_velocity(Vector3(0.0, 0.0, v.tuning.sprint_speed_mps))
	_step(v, 0.2)
	assert_float(v.time_scale).is_equal_approx(1.0, 0.001)
	assert_float(_scale(v, PlayerVisual.STYLE_RUN_THROUGH_LEGS)).is_equal_approx(
			_length(v, PlayerVisual.STYLE_RUN_THROUGH_LEGS) * v.tuning.stride_hz * 0.5, 0.02)


func test_a_left_handed_style_runner_plays_the_mirrored_clip() -> void:
	var v := _style_runner(FlairPose.StyleRun.DANCE, true)
	_step(v, 0.2)
	assert_str(_on(v)).is_equal(String(PlayerVisual.STYLE_RUN_DANCE))
	assert_bool(v._move_clips_mirrored).is_true()


# --- trick throws ------------------------------------------------------------

func _qb(left_handed := false) -> Array:
	var body := _player(left_handed)
	var ball := auto_free(Ball.new()) as Ball
	add_child(ball)
	body.ball = ball
	var v := _visual(body)
	v._physics_process(FRAME)
	return [body, ball, v]


func test_a_style_throw_plays_the_trick_clip_for_its_side() -> void:
	var cases := [[AIM_THROUGH_LEGS, PlayerVisual.QB_THROW_THROUGH_LEGS, PlayerVisual.Trick.THROUGH_LEGS],
			[AIM_BEHIND_BACK, PlayerVisual.QB_THROW_BEHIND_BACK, PlayerVisual.Trick.BEHIND_BACK]]
	for c: Array in cases:
		var parts := _qb()
		var body: PlayerController = parts[0]
		var ball: Ball = parts[1]
		var v: PlayerVisual = parts[2]
		ball.throw_started.emit(body, 0.38)
		ball.throw_aimed.emit(body, c[0], true)
		assert_int(v._trick).is_equal(c[2])
		assert_str(String(v.active_throw_clip())).is_equal(String(c[1]))
		_step(v, 0.15)
		assert_str(_on(v)).is_equal(String(c[1]))
		# The clip, not the code, draws the arm; the ball sits in his palms.
		assert_bool(v.throw_motion.is_active()).is_false()
		assert_bool(v.is_ball_in_palms()).is_true()
		assert_bool(v.is_ball_tucked()).is_false()


func test_a_trick_throw_for_a_left_hander_plays_the_same_clip_mirrored() -> void:
	var parts := _qb(true)
	var body: PlayerController = parts[0]
	var ball: Ball = parts[1]
	var v: PlayerVisual = parts[2]
	# trick_for is mirrored for a left-hander: his through-the-legs side is +X.
	ball.throw_started.emit(body, 0.38)
	ball.throw_aimed.emit(body, Vector3(1.0, 0.0, 0.2), true)
	assert_str(String(v.active_throw_clip())).is_equal(String(PlayerVisual.QB_THROW_THROUGH_LEGS))
	_step(v, 0.1)
	assert_bool(v._move_clips_mirrored).is_true()


func test_the_trick_clip_reaches_its_release_frame_as_the_ball_leaves_the_hand() -> void:
	for clip: StringName in [PlayerVisual.QB_THROW_BEHIND_BACK, PlayerVisual.QB_THROW_THROUGH_LEGS]:
		var aim := AIM_BEHIND_BACK if clip == PlayerVisual.QB_THROW_BEHIND_BACK else AIM_THROUGH_LEGS
		var parts := _qb()
		var body: PlayerController = parts[0]
		var ball: Ball = parts[1]
		var v: PlayerVisual = parts[2]
		var windup := 0.38
		var release_s: float = PlayerVisual.THROW_CLIP_RELEASE_S[clip]
		ball.throw_started.emit(body, windup)
		ball.throw_aimed.emit(body, aim, true)
		# The seek is the same fit as the other throws: release frame at the end of the windup.
		assert_float(PlayerVisual.throw_clip_time(windup, windup, INF, release_s)).is_equal_approx(release_s, 0.0001)
		assert_float(PlayerVisual.throw_clip_time(0.0, windup, INF, release_s)).is_equal_approx(0.0, 0.0001)
		_step(v, windup)
		# The arm bone is where the clip has it at the release frame (the move transition is
		# fully over by now, the layer on top of nothing).
		var anim := v.animation_player.get_animation(clip)
		var skeleton := v.find_child("Skeleton3D", true, false) as Skeleton3D
		var bone := &"RightUpperArm"
		var track := anim.find_track(NodePath("%s:%s" % [v._skeleton_path(), bone]), Animation.TYPE_ROTATION_3D)
		assert_int(track).is_greater_equal(0)
		var at_release: Quaternion = anim.rotation_track_interpolate(track, release_s)
		var at_start: Quaternion = anim.rotation_track_interpolate(track, 0.0)
		var now := skeleton.get_bone_pose_rotation(skeleton.find_bone(bone))
		assert_float(now.angle_to(at_release)).override_failure_message(String(clip)) \
				.is_less(maxf(now.angle_to(at_start) * 0.5, 0.2))
		# After the release it plays out to the end, then the clip is gone.
		ball.throw_released.emit(body)
		var after := anim.length - release_s
		_step(v, after * 0.5)
		assert_str(_on(v)).is_equal(String(clip))
		_step(v, after * 0.5 + 0.2)
		assert_str(String(v.active_throw_clip())).is_empty()
		assert_str(_on(v)).is_not_equal(String(clip))


func test_a_trick_throw_without_its_clip_is_drawn_in_code() -> void:
	for clip: StringName in [PlayerVisual.QB_THROW_BEHIND_BACK, PlayerVisual.QB_THROW_THROUGH_LEGS]:
		var parts := _qb()
		var body: PlayerController = parts[0]
		var ball: Ball = parts[1]
		var v: PlayerVisual = parts[2]
		_uninstall(v, clip)
		ball.throw_started.emit(body, 0.38)
		ball.throw_aimed.emit(body, AIM_BEHIND_BACK if clip == PlayerVisual.QB_THROW_BEHIND_BACK \
				else AIM_THROUGH_LEGS, true)
		assert_str(String(v.active_throw_clip())).is_empty()
		_step(v, 0.3)
		assert_str(_on(v)).is_empty()
		assert_bool(v.throw_motion.is_active()).is_true()
		assert_bool(v.is_ball_in_palms()).is_false()


func test_a_trick_throw_on_the_run_stays_in_code() -> void:
	var parts := _qb()
	var body: PlayerController = parts[0]
	var ball: Ball = parts[1]
	var v: PlayerVisual = parts[2]
	body.movement.sync_velocity(Vector3(0.0, 0.0, PlayerVisual.DEFAULT_DROP.throw_on_run_min_mps + 2.0))
	ball.throw_started.emit(body, 0.38)
	ball.throw_aimed.emit(body, AIM_BEHIND_BACK, true)
	assert_str(String(v.active_throw_clip())).is_empty()


func test_a_cancelled_trick_throw_drops_its_clip() -> void:
	var parts := _qb()
	var body: PlayerController = parts[0]
	var ball: Ball = parts[1]
	var v: PlayerVisual = parts[2]
	ball.throw_started.emit(body, 0.38)
	ball.throw_aimed.emit(body, AIM_BEHIND_BACK, true)
	_step(v, 0.1)
	assert_str(_on(v)).is_equal(String(PlayerVisual.QB_THROW_BEHIND_BACK))
	ball.throw_cancelled.emit(body)
	_step(v, 0.2)
	assert_str(String(v.active_throw_clip())).is_empty()
	assert_str(_on(v)).is_empty()



## The through-the-legs throw ends turned away from the aim, so leaving it fades over
## trick_turn_back_s, not the quick move fade (#745 review).
func test_leaving_the_through_the_legs_throw_turns_back_slowly() -> void:
	var cases := [[AIM_THROUGH_LEGS, PlayerVisual.QB_THROW_THROUGH_LEGS], [AIM_BEHIND_BACK, PlayerVisual.QB_THROW_BEHIND_BACK]]
	for c: Array in cases:
		var parts := _qb()
		var body: PlayerController = parts[0]
		var ball: Ball = parts[1]
		var v: PlayerVisual = parts[2]
		ball.throw_started.emit(body, 0.38)
		ball.throw_aimed.emit(body, c[0], true)
		_step(v, 0.1)
		assert_str(_on(v)).is_equal(String(c[1]))
		ball.throw_cancelled.emit(body)
		_step(v, 0.05)
		var want: float = v.tuning.trick_turn_back_s if c[1] == PlayerVisual.QB_THROW_THROUGH_LEGS \
				else PlayerVisual.MOVE_XFADE_S
		assert_float(v._move_node.xfade_time).is_equal_approx(want, 0.0001)

# --- style hurdle ------------------------------------------------------------

func _hurdle(style: bool) -> PlayerVisual:
	var body := _player()
	var v := _visual(body)
	body.carrier_moves.start_hurdle(style)
	body.hurdled.emit()
	_step(v, 0.1)
	return v


func test_the_style_hurdle_plays_its_own_clip_and_the_coded_turn_is_off() -> void:
	# The style hurdle has its own clip (style_hurdle.glb, the reverse hurdle with the turn keyed
	# in): it plays instead of the coded backwards hurdle, and the plain hurdle clip does not
	# stand in for it. The coded pose, lift and body yaw are off while it plays.
	var v := _hurdle(true)
	assert_int(v.carrier_motion.motion).is_equal(CarrierMotion.Motion.STYLE_HURDLE)
	assert_str(_on(v)).is_equal(String(PlayerVisual.STYLE_HURDLE))
	assert_bool(v._is_carrier_procedural_suppressed()).is_true()


# --- style stiff arm ---------------------------------------------------------

func test_a_style_stiff_arm_plays_style_stiff_arm_and_a_plain_one_stiff_arm() -> void:
	var cases := [[true, PlayerVisual.STYLE_STIFF_ARM], [false, &"stiff_arm"]]
	for c: Array in cases:
		var body := _player()
		var v := _visual(body)
		_step(v, 0.05)
		body.carrier_moves.start_stiff_arm(Vector3(0.0, 0.0, 6.0), c[0])
		body.stiff_armed.emit()
		_step(v, 0.05)
		assert_str(String(v.upper_body.active_clip())).is_equal(String(c[1]))


func test_a_style_stiff_arm_without_its_clip_plays_the_plain_clip_and_the_coded_toss_stays() -> void:
	var body := _player()
	var v := _visual(body)
	var lib := v.animation_player.get_animation_library(&"")
	lib.remove_animation(PlayerVisual.STYLE_STIFF_ARM)
	_step(v, 0.05)
	body.carrier_moves.start_stiff_arm(Vector3(0.0, 0.0, 6.0), true)
	body.stiff_armed.emit()
	_step(v, 0.05)
	assert_str(String(v.upper_body.active_clip())).is_equal("stiff_arm")
	assert_int(v.carrier_motion.motion).is_equal(CarrierMotion.Motion.STYLE_STIFF_ARM)


func test_a_left_handers_style_stiff_arm_is_the_mirrored_clip() -> void:
	var v := _visual(_player(true))
	assert_bool(v._upper_clips_mirrored).is_true()
	var righty := _visual(_player())
	var left_clip := v.animation_player.get_animation(PlayerVisual.STYLE_STIFF_ARM)
	var right_clip := righty.animation_player.get_animation(PlayerVisual.STYLE_STIFF_ARM)
	var swapped := false
	for i in right_clip.get_track_count():
		var bone := String(right_clip.track_get_path(i)).get_slice(":", 1)
		if bone.begins_with("Left") or bone.begins_with("Right"):
			var other := String(left_clip.track_get_path(i)).get_slice(":", 1)
			swapped = other != bone
			break
	assert_bool(swapped).is_true()


func test_a_hit_does_not_cut_the_style_stiff_arm_short() -> void:
	assert_bool(PlayerVisual.HIT_REACT_YIELDS_TO.has(PlayerVisual.STYLE_STIFF_ARM)).is_true()


# --- jarred fumble -----------------------------------------------------------

func test_a_fumble_plays_fumble_jarred_on_the_carrier_in_place_of_the_coded_recoil() -> void:
	var carrier := _player()
	var tackler := _player()
	var v := _visual(carrier)
	_step(v, 0.05)
	_tackle.tackle_resolved.emit(carrier, tackler, Tackle.Outcome.FUMBLE)
	assert_int(v.current_action()).is_equal(PlayerVisual.Action.NONE)
	_step(v, 0.1)
	assert_str(_on(v)).is_equal(String(PlayerVisual.FUMBLE_JARRED))
	# Authored to its own 0.5 s: played at 1x, then done.
	assert_float(_scale(v, PlayerVisual.FUMBLE_JARRED)).is_equal_approx(1.0, 0.001)
	_step(v, 0.3)
	assert_str(_on(v)).is_equal(String(PlayerVisual.FUMBLE_JARRED))
	_step(v, 0.3)
	assert_str(_on(v)).is_empty()
	# The tackler is not the one whose ball came loose.
	var other := _visual(tackler)
	_step(other, 0.2)
	assert_str(_on(other)).is_empty()


func test_a_fumble_without_the_clip_keeps_the_coded_recoil() -> void:
	var carrier := _player()
	var v := _visual(carrier)
	_uninstall(v, PlayerVisual.FUMBLE_JARRED)
	_step(v, 0.05)
	_tackle.tackle_resolved.emit(carrier, _player(), Tackle.Outcome.FUMBLE)
	assert_int(v.current_action()).is_equal(PlayerVisual.Action.HIT_REACT)
	_step(v, 0.1)
	assert_str(_on(v)).is_empty()


func test_only_a_fumble_plays_the_jarred_clip() -> void:
	for outcome in [Tackle.Outcome.WRAP, Tackle.Outcome.STUMBLE]:
		var carrier := _player()
		var v := _visual(carrier)
		_step(v, 0.05)
		_tackle.tackle_resolved.emit(carrier, _player(), outcome)
		_step(v, 0.1)
		assert_str(_on(v)).is_not_equal(String(PlayerVisual.FUMBLE_JARRED))


func test_a_left_handed_carrier_gets_the_mirrored_fumble_clip() -> void:
	var carrier := _player(true)
	var v := _visual(carrier)
	_step(v, 0.05)
	_tackle.tackle_resolved.emit(carrier, _player(), Tackle.Outcome.FUMBLE)
	_step(v, 0.1)
	assert_str(_on(v)).is_equal(String(PlayerVisual.FUMBLE_JARRED))
	assert_bool(v._move_clips_mirrored).is_true()
