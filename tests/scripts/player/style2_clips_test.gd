# gdUnit4 unit tests for Style2Clips (issue #757).
class_name Style2ClipsTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	return body


func test_style_move_selection_and_plain_fallback() -> void:
	assert_str(String(Style2Clips.spin_clip_for(true, true, true))).is_equal("style_spin")
	assert_str(String(Style2Clips.spin_clip_for(true, false, true))).is_equal("spin_move")
	assert_str(String(Style2Clips.spin_clip_for(false, true, true))).is_equal("spin_move")
	assert_str(String(Style2Clips.spin_clip_for(true, false, false))).is_empty()

	assert_str(String(Style2Clips.dive_clip_for(true, true, true))).is_equal("style_dive")
	assert_str(String(Style2Clips.dive_clip_for(true, false, true))).is_equal("carrier_dive")
	assert_str(String(Style2Clips.dive_clip_for(false, true, true))).is_equal("carrier_dive")

	assert_str(String(Style2Clips.truck_clip_for(true, true, true))).is_equal("style_truck")
	assert_str(String(Style2Clips.truck_clip_for(true, false, true))).is_equal("truck_shoulder")
	assert_str(String(Style2Clips.truck_clip_for(false, true, true))).is_equal("truck_shoulder")


func test_celebration_clip_for_maps_all_batch12_kinds() -> void:
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.SHIMMY))).is_equal("celebrate_shimmy")
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.BOW))).is_equal("celebrate_bow")
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.DOUBLE_FLEX))).is_equal("celebrate_double_flex")
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.KNEE_SLIDE))).is_equal("celebrate_knee_slide")
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.POINT_SKY))).is_equal("celebrate_point_sky")
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.SACK))).is_equal("celebrate_sack")
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.PICK))).is_equal("celebrate_pick")
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.BIG_HIT))).is_equal("celebrate_big_hit")
	assert_str(String(Style2Clips.celebration_clip_for(FlairPose.Celebration.FORCED_FUMBLE))).is_equal("celebrate_forced_fumble")
	assert_str(String(Style2Clips.celebration_clip_for(-1))).is_empty()


func test_defensive_celebration_tracker_priority_and_whistle_reset() -> void:
	var tracker := Style2Clips.new()
	var hitter := _player()
	var sacker := _player()
	var picker := _player()
	var received: Array[int] = []
	hitter.celebrated.connect(func(k: int) -> void: received.append(k))
	sacker.celebrated.connect(func(k: int) -> void: received.append(k))
	picker.celebrated.connect(func(k: int) -> void: received.append(k))

	# Light/solid hits do not trigger big-hit celebration.
	tracker.record_big_hit(hitter, HitTier.Tier.SOLID)
	tracker.trigger_on_whistle()
	assert_array(received).is_empty()

	# Higher-priority play (PICK > FORCED_FUMBLE > SACK > BIG_HIT) wins.
	tracker.record_big_hit(hitter, HitTier.Tier.HEAVY)
	tracker.record_sack(sacker)
	tracker.record_pick(picker)
	tracker.trigger_on_whistle()
	assert_array(received).is_equal([FlairPose.Celebration.PICK])

	# Trigger clears pending state so a second WHISTLE does not re-fire.
	tracker.trigger_on_whistle()
	assert_array(received).has_size(1)

	# Reset clears pending celebration before whistle.
	tracker.record_forced_fumble(hitter)
	tracker.reset()
	tracker.trigger_on_whistle()
	assert_array(received).has_size(1)
