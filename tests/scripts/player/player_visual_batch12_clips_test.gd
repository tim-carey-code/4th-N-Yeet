# Integration tests for batch 12 style moves and TD/defensive celebrations
# in PlayerVisual and MatchJuice (issue #757).
class_name PlayerVisualBatch12ClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const FRAME := 1.0 / 60.0


func _body() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.carrier_moves_need_ball = false
	body.set_physics_process(false)
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _frames(body: PlayerController, count: int) -> void:
	var visual := _visual(body)
	for i in count:
		visual._physics_process(FRAME)
		visual.animation_tree.advance(FRAME)


func test_batch12_clips_load() -> void:
	var visual := _visual(_body())
	for clip: StringName in [
		Style2Clips.STYLE_SPIN,
		Style2Clips.STYLE_DIVE,
		Style2Clips.STYLE_TRUCK,
		Style2Clips.CELEBRATE_SHIMMY,
		Style2Clips.CELEBRATE_BOW,
		Style2Clips.CELEBRATE_DOUBLE_FLEX,
		Style2Clips.CELEBRATE_KNEE_SLIDE,
		Style2Clips.CELEBRATE_POINT_SKY,
		Style2Clips.CELEBRATE_SACK,
		Style2Clips.CELEBRATE_PICK,
		Style2Clips.CELEBRATE_BIG_HIT,
		Style2Clips.CELEBRATE_FORCED_FUMBLE,
	]:
		assert_bool(visual.animation_player.has_animation(clip)) \
				.override_failure_message(String(clip)).is_true()


func test_style_spin_dive_truck_play_and_fall_back_when_missing() -> void:
	var body := _body()
	var visual := _visual(body)

	# Style spin plays style_spin and keeps ball tucked; missing clip falls back to spin_move.
	body.carrier_moves.state = CarrierMoves.State.SPIN
	body.carrier_moves.is_style_move = true
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(Style2Clips.STYLE_SPIN))
	assert_bool(visual.is_ball_tucked()).is_true()

	visual._move_clips_ready[Style2Clips.STYLE_SPIN] = false
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.SPIN_MOVE))

	# Style truck plays style_truck and keeps ball tucked; missing clip falls back to truck_shoulder.
	body.carrier_moves.state = CarrierMoves.State.TRUCK
	body.carrier_moves.is_style_move = true
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(Style2Clips.STYLE_TRUCK))
	assert_bool(visual.is_ball_tucked()).is_true()

	visual._move_clips_ready[Style2Clips.STYLE_TRUCK] = false
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(CarrierMoveClips.TRUCK_SHOULDER))

	# Style dive plays style_dive; missing clip falls back to carrier_dive.
	body.carrier_moves.state = CarrierMoves.State.DIVE
	body.carrier_moves.is_style_move = true
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(Style2Clips.STYLE_DIVE))

	visual._move_clips_ready[Style2Clips.STYLE_DIVE] = false
	_frames(body, 2)
	assert_str(String(visual.active_move_clip())).is_equal(String(PlayerVisual.CARRIER_DIVE))


func test_all_nine_new_celebrations_play_and_fall_back_to_coded_pose() -> void:
	var body := _body()
	var visual := _visual(body)
	var expected := {
		FlairPose.Celebration.SHIMMY: Style2Clips.CELEBRATE_SHIMMY,
		FlairPose.Celebration.BOW: Style2Clips.CELEBRATE_BOW,
		FlairPose.Celebration.DOUBLE_FLEX: Style2Clips.CELEBRATE_DOUBLE_FLEX,
		FlairPose.Celebration.KNEE_SLIDE: Style2Clips.CELEBRATE_KNEE_SLIDE,
		FlairPose.Celebration.POINT_SKY: Style2Clips.CELEBRATE_POINT_SKY,
		FlairPose.Celebration.SACK: Style2Clips.CELEBRATE_SACK,
		FlairPose.Celebration.PICK: Style2Clips.CELEBRATE_PICK,
		FlairPose.Celebration.BIG_HIT: Style2Clips.CELEBRATE_BIG_HIT,
		FlairPose.Celebration.FORCED_FUMBLE: Style2Clips.CELEBRATE_FORCED_FUMBLE,
	}
	for kind: int in expected:
		body.celebrate(kind)
		_frames(body, 3)
		assert_str(String(visual.active_move_clip())).is_equal(String(expected[kind]))
		assert_bool(visual._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()

	# Missing celebration clip keeps the coded FlairPose fallback active.
	visual._move_clips_ready[Style2Clips.CELEBRATE_SACK] = false
	body.celebrate(FlairPose.Celebration.SACK)
	_frames(body, 15)
	assert_str(String(visual.active_move_clip())).is_empty()
	assert_bool(visual._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_match_juice_triggers_defensive_celebration_on_whistle() -> void:
	var juice := auto_free(MatchJuice.new()) as MatchJuice
	juice.drive_engine_time_scale = false
	var bus: Node = auto_free(EventsScript.new())
	var sacks := auto_free(SackDetector.new()) as SackDetector
	var passer := _body()
	var tackler := _body()
	add_child(bus)
	add_child(sacks)
	juice.events = bus
	add_child(juice)
	juice.bind_sacks(sacks)

	sacks.sacked.emit(passer, tackler, 7.0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	_frames(tackler, 3)
	assert_str(String(_visual(tackler).active_move_clip())).is_equal(String(Style2Clips.CELEBRATE_SACK))
