# Integration tests for batch 9 tackling and pump-fake-bite clips in
# PlayerVisual and TackleMotion (issue #754).
class_name PlayerVisualBatch9ClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FRAME := 1.0 / 60.0


func _body() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _frames(body: PlayerController, count: int) -> void:
	for i in count:
		var visual := _visual(body)
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)


func test_batch9_clips_load() -> void:
	var visual := _visual(_body())
	for clip: StringName in [
		TacklingClips.TACKLE_LUNGE_WRAP,
		TacklingClips.TACKLE_LUNGE_BIG_HIT,
		TacklingClips.TACKLE_WHIFF_STUMBLE,
		TacklingClips.TACKLE_WRAP_BEHIND_DEFENDER,
		TacklingClips.TACKLE_WRAP_BEHIND_CARRIER,
		TacklingClips.PUMP_FAKE_BITE,
	]:
		assert_bool(visual.animation_player.has_animation(clip)) \
				.override_failure_message(String(clip)).is_true()


func test_standing_lunges_and_whiff_play_clips_and_suppress_action_pose() -> void:
	var body := _body()
	var visual := _visual(body)

	body._lunge_attempt = Tackle.Attempt.WRAP
	body.lunge_phase = PlayerController.LungePhase.ACTIVE
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(TacklingClips.TACKLE_LUNGE_WRAP))
	assert_bool(visual._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()

	body._lunge_attempt = Tackle.Attempt.BIG_HIT
	body.lunge_phase = PlayerController.LungePhase.WINDUP
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(TacklingClips.TACKLE_LUNGE_BIG_HIT))
	assert_bool(visual._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()

	body.lunge_phase = PlayerController.LungePhase.RECOVER
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(TacklingClips.TACKLE_WHIFF_STUMBLE))

	# Missing lunge clip falls back cleanly to coded action_pose.
	visual._move_clips_ready[TacklingClips.TACKLE_LUNGE_WRAP] = false
	body._lunge_attempt = Tackle.Attempt.WRAP
	body.lunge_phase = PlayerController.LungePhase.ACTIVE
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())).is_empty()


func test_wrap_from_behind_selects_behind_pair_and_wall_pin_keeps_front_pair() -> void:
	var carrier := _body()
	var tackler := _body()
	var tackle := auto_free(Tackle.new()) as Tackle
	add_child(tackle)
	carrier.tackle = tackle
	tackler.tackle = tackle
	var c_visual := _visual(carrier)
	var t_visual := _visual(tackler)
	c_visual._watch_tackle()
	t_visual._watch_tackle()

	# Step one frame so TackleMotion._watch_tackle() connects to tackle signals.
	_frames(carrier, 1)
	_frames(tackler, 1)

	# Carrier faces +Z; tackler approaches from behind (-Z).
	carrier.global_position = Vector3.ZERO
	carrier.global_rotation = Vector3.ZERO
	tackler.global_position = Vector3(0.0, 0.0, -1.5)
	tackle.tackle_resolved.emit(carrier, tackler, Tackle.Outcome.WRAP)
	_frames(carrier, 2)
	_frames(tackler, 2)
	assert_str(String(c_visual.tackle_motion.active_clip())) \
			.is_equal(String(TacklingClips.TACKLE_WRAP_BEHIND_CARRIER))
	assert_str(String(t_visual.tackle_motion.active_clip())) \
			.is_equal(String(TacklingClips.TACKLE_WRAP_BEHIND_DEFENDER))
	assert_bool(c_visual.is_ball_tucked()).is_true()

	# Wall pin keeps the front pair even when tackler is behind.
	tackle.wall_pinned.emit(carrier, tackler)
	_frames(carrier, 2)
	_frames(tackler, 2)
	assert_str(String(c_visual.tackle_motion.active_clip())) \
			.is_equal(String(PlayerVisual.TACKLE_WRAP_CARRIER))
	assert_str(String(t_visual.tackle_motion.active_clip())) \
			.is_equal(String(PlayerVisual.TACKLE_WRAP_DEFENDER))


func test_wrap_behind_carrier_mirrors_for_left_handed_carrier() -> void:
	var body := _body()
	var data := PlayerData.new()
	data.dominant_hand = PlayerData.Hand.LEFT
	body.player_data = data
	var visual := _visual(body)
	_frames(body, 2)
	assert_bool(visual._move_clips_mirrored).is_true()
	assert_bool(visual.animation_player.has_animation(
			TacklingClips.TACKLE_WRAP_BEHIND_CARRIER)).is_true()


func test_pump_fake_bite_plays_and_expires_cleanly() -> void:
	var body := _body()
	var visual := _visual(body)
	visual.play_pump_fake_bite(0.3)
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(TacklingClips.PUMP_FAKE_BITE))
	_frames(body, 20)
	assert_str(String(visual.active_move_clip())).is_empty()
