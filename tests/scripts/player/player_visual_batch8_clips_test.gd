# Integration tests for batch 8 carrier move clips and trucked fall in
# PlayerVisual (issue #753).
class_name PlayerVisualBatch8ClipsTest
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


func test_batch8_clips_load() -> void:
	var visual := _visual(_body())
	for clip: StringName in [
		CarrierMoveClips.TRUCK_SHOULDER,
		CarrierMoveClips.JUKE_HOP_LEFT,
		CarrierMoveClips.JUKE_HOP_RIGHT,
		CarrierMoveClips.HEAD_FAKE_LEFT,
		CarrierMoveClips.HEAD_FAKE_RIGHT,
		CarrierMoveClips.TRUCKED_FALL,
	]:
		assert_bool(visual.animation_player.has_animation(clip)) \
				.override_failure_message(String(clip)).is_true()


func test_truck_plays_truck_shoulder_and_keeps_ball_tucked() -> void:
	var body := _body()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	body.carrier_moves.start_truck()
	body.trucked.emit()
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(CarrierMoveClips.TRUCK_SHOULDER))
	assert_bool(visual.is_ball_tucked()).is_true()


func test_juke_hop_plays_hop_clip_and_preserves_controller_lift() -> void:
	var body := _body()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	body.carrier_moves.state = CarrierMoves.State.JUKE
	body.carrier_moves.juke_variant = CarrierMoves.JukeVariant.SIDE_HOP
	body.carrier_moves.juke_side = -1
	visual.carrier_motion.play(CarrierMotion.Motion.JUKE_HOP,
			visual.carrier_motion.tuning.juke_hop_s, false)
	_frames(body, 8)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(CarrierMoveClips.JUKE_HOP_LEFT))
	assert_float(visual.transform.origin.y).is_greater(0.05)


func test_head_fake_plays_head_fake_clip_by_side() -> void:
	var body := _body()
	body.carrier_moves_need_ball = false
	var visual := _visual(body)
	body.carrier_moves.state = CarrierMoves.State.JUKE
	body.carrier_moves.juke_variant = CarrierMoves.JukeVariant.HEAD_FAKE
	body.carrier_moves.juke_side = 1
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(CarrierMoveClips.HEAD_FAKE_RIGHT))


func test_trucked_defender_falls_then_gets_up_and_falls_back_if_missing() -> void:
	var carrier := _body()
	var tackler := _body()
	var tackle := auto_free(Tackle.new()) as Tackle
	add_child(tackle)
	var visual := _visual(tackler)
	tackler.tackle = tackle
	visual._watch_tackle()

	tackle.move_beat_tackle.emit(carrier, tackler, CarrierMoves.State.TRUCK)
	_frames(tackler, 2)
	assert_str(String(visual.active_move_clip())) \
			.is_equal(String(CarrierMoveClips.TRUCKED_FALL))

	# Advance past the 0.6 s fall into get_up.
	_frames(tackler, 40)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.GET_UP))

	# Missing trucked_fall falls back cleanly.
	visual.carrier_move_clips.reset()
	var lib := visual.animation_player.get_animation_library(&"")
	lib.remove_animation(CarrierMoveClips.TRUCKED_FALL)
	visual._move_clips_ready.erase(CarrierMoveClips.TRUCKED_FALL)
	tackle.move_beat_tackle.emit(carrier, tackler, CarrierMoves.State.TRUCK)
	_frames(tackler, 2)
	assert_str(String(visual.active_move_clip())).is_empty()
