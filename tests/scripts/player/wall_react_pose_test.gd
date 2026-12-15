# Wall and fence reaction pose (issue #551): tuning, strength scaling, trigger and recovery.
extends GdUnitTestSuite

const TUNING := preload("res://data/players/wall_react_tuning.tres")
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const PIVOT := 0.9
const HEAD := Vector3(0.3, 1.7, 0.2)
const AWAY := Vector3(1.0, 0.0, 0.0)


func _moved(pose: Transform3D) -> float:
	return (pose * HEAD).distance_to(HEAD)


func _visual() -> PlayerVisual:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	return body.get_node("Visual") as PlayerVisual


func test_shipped_tuning_is_valid_and_catches_mistakes() -> void:
	assert_array(TUNING.validate()).is_empty()
	var bad := TUNING.duplicate() as WallReactTuning
	bad.full_impact_mps = bad.min_impact_mps
	bad.duration_s = 0.0
	bad.wall_squash = 1.0
	bad.fence_whip_deg = -1.0
	bad.clip_max_speed_mps = -1.0
	assert_int(bad.validate().size()).is_equal(5)


func test_strength_scales_with_impact_speed() -> void:
	assert_float(WallReactPose.strength(TUNING.min_impact_mps - 0.1, TUNING)).is_equal(0.0)
	var soft := WallReactPose.strength(TUNING.min_impact_mps, TUNING)
	var mid := WallReactPose.strength((TUNING.min_impact_mps + TUNING.full_impact_mps) / 2.0, TUNING)
	var full := WallReactPose.strength(TUNING.full_impact_mps * 2.0, TUNING)
	assert_float(soft).is_greater(0.0)
	assert_float(mid).is_greater(soft)
	assert_float(full).is_equal(1.0)


func test_each_kind_is_at_rest_at_the_ends_and_moves_in_the_middle() -> void:
	for kind in WallReactPose.Kind.values():
		for p: float in [0.0, 1.0]:
			assert_float(_moved(WallReactPose.pose(kind, p, 1.0, AWAY, TUNING, PIVOT))).is_less(0.0001)
		var peak := WallReactPose.pose(kind, TUNING.attack_fraction, 1.0, AWAY, TUNING, PIVOT)
		assert_float(_moved(peak)).is_greater(0.02)
		var weak := WallReactPose.pose(kind, TUNING.attack_fraction, 0.3, AWAY, TUNING, PIVOT)
		assert_float(_moved(weak)).is_less(_moved(peak))


func test_fence_whips_away_and_wall_folds_into_the_wall() -> void:
	var fence := WallReactPose.pose(WallReactPose.Kind.FENCE, TUNING.attack_fraction, 1.0, AWAY, TUNING, PIVOT)
	var wall := WallReactPose.pose(WallReactPose.Kind.WALL, TUNING.attack_fraction, 1.0, AWAY, TUNING, PIVOT)
	assert_float((fence * HEAD).x - HEAD.x).is_greater(0.0)
	assert_float((wall * HEAD).x - HEAD.x).is_less(0.0)


func test_impact_triggers_reaction_and_it_recovers() -> void:
	var visual := _visual()
	var body := visual.controller
	# Force the coded-pose fallback: the authored bounce clip is covered by the batch-11 tests.
	for clip: StringName in [PlayerVisual.WALL_BOUNCE_REACT, PlayerVisual.WALL_BOUNCE_REACT_RIGHT,
			PlayerVisual.FENCE_BOUNCE_REACT, PlayerVisual.FENCE_BOUNCE_REACT_RIGHT]:
		visual._move_clips_ready[clip] = false
	assert_bool(visual.is_in_wall_react()).is_false()
	body.wall_impact.emit(8.0, Vector3.RIGHT, true)
	visual._step_wall_react(0.0)
	assert_bool(visual.is_in_wall_react()).is_true()
	visual._step_wall_react(visual.wall_react.duration_s * visual.wall_react.attack_fraction)
	assert_float(_moved(visual._react_pose)).is_greater(0.02)
	visual._step_wall_react(visual.wall_react.duration_s)
	assert_bool(visual.is_in_wall_react()).is_false()
	assert_float(_moved(visual._react_pose)).is_less(0.0001)


func test_soft_impacts_and_quick_repeats_are_ignored() -> void:
	var visual := _visual()
	var body := visual.controller
	body.wall_impact.emit(visual.wall_react.min_impact_mps - 0.5, Vector3.RIGHT, false)
	assert_bool(visual.is_in_wall_react()).is_false()
	body.wall_impact.emit(8.0, Vector3.RIGHT, false)
	visual._step_wall_react(visual.wall_react.duration_s + 0.01)
	assert_bool(visual.is_in_wall_react()).is_false()
	# Still inside the cooldown after the reaction ended: a second hit is dropped.
	body.wall_impact.emit(8.0, Vector3.RIGHT, false)
	assert_bool(visual.is_in_wall_react()).is_false()
	visual._step_wall_react(visual.wall_react.cooldown_s + 0.01)
	body.wall_impact.emit(8.0, Vector3.RIGHT, false)
	assert_bool(visual.is_in_wall_react()).is_true()
