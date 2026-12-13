# Tests for scripts/player/upper_body_layer.gd and upper_body_tuning.gd (issue #549):
# the catch trigger, the bone filter, the clip retargeting and the layer's clock.
extends GdUnitTestSuite

var _t: UpperBodyTuning = preload("res://data/players/upper_body_tuning.tres")


func _skeleton() -> Skeleton3D:
	var model := auto_free((load("res://assets/characters/base_player.glb") as PackedScene).instantiate()) as Node
	add_child(model)
	return model.find_child("Skeleton3D", true, false) as Skeleton3D


func test_the_shipped_tuning_is_valid() -> void:
	assert_array(_t.validate()).is_empty()


func test_an_empty_tuning_is_rejected() -> void:
	assert_int(UpperBodyTuning.new().validate().size()).is_greater(0)


func test_a_catch_starts_only_inside_the_lead_time_and_radius() -> void:
	assert_bool(UpperBodyLayer.catch_should_start(_t.catch_contact_s * 0.5, 1.0, _t)).is_true()
	assert_bool(UpperBodyLayer.catch_should_start(_t.catch_contact_s + 0.3, 1.0, _t)).is_false()
	assert_bool(UpperBodyLayer.catch_should_start(0.0, 1.0, _t)).is_false()
	assert_bool(UpperBodyLayer.catch_should_start(0.1, _t.catch_trigger_radius_m + 1.0, _t)).is_false()
	assert_bool(UpperBodyLayer.catch_should_start(0.1, 1.0, null)).is_false()


func test_the_filter_is_the_spine_subtree_and_never_the_legs() -> void:
	var paths := UpperBodyLayer.filter_paths(_skeleton(), "Armature/Skeleton3D", &"Spine")
	assert_array(paths).contains(["Armature/Skeleton3D:Spine", "Armature/Skeleton3D:LeftHand",
			"Armature/Skeleton3D:RightUpperArm", "Armature/Skeleton3D:Head"])
	for p in paths:
		assert_bool(String(p).contains("Leg") or String(p).contains("Foot") or String(p).ends_with(":Hips")).is_false()


func test_an_unknown_root_bone_filters_nothing() -> void:
	assert_int(UpperBodyLayer.filter_paths(_skeleton(), "Armature/Skeleton3D", &"Nope").size()).is_equal(0)


func test_the_catch_clip_is_retargeted_to_the_model_skeleton() -> void:
	var anim := UpperBodyLayer.load_clip(&"catch_hands", "Armature/Skeleton3D")
	assert_object(anim).is_not_null()
	assert_float(anim.length).is_greater(0.3)
	for i in anim.get_track_count():
		assert_str(String(anim.track_get_path(i))).starts_with("Armature/Skeleton3D:")
	assert_object(UpperBodyLayer.load_clip(&"nope", "Armature/Skeleton3D")).is_null()


func test_the_layer_clock_plays_a_clip_then_goes_idle() -> void:
	var layer := UpperBodyLayer.new()
	assert_bool(layer.is_playing()).is_false()
	assert_bool(layer.play(&"nope", 1.0)).is_false()
	assert_bool(layer.play(&"catch_hands", 0.5)).is_true()
	layer.step(0.25)
	assert_str(String(layer.active_clip())).is_equal("catch_hands")
	assert_float(layer.age_s()).is_equal_approx(0.25, 0.0001)
	layer.step(0.3)
	assert_bool(layer.is_playing()).is_false()


func test_stiff_arm_and_ball_switch_clips_load_and_trigger_on_player_visual() -> void:
	for clip_name: StringName in [&"stiff_arm", &"ball_switch_hands"]:
		var anim := UpperBodyLayer.load_clip(clip_name, "Armature/Skeleton3D")
		assert_object(anim).is_not_null()
		assert_int(anim.get_track_count()).is_greater(0)
		for i in anim.get_track_count():
			assert_str(String(anim.track_get_path(i))).starts_with("Armature/Skeleton3D:")

	var player_scene := preload("res://scenes/match/player_capsule.tscn")
	var body := auto_free(player_scene.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	var visual := body.get_node("Visual") as PlayerVisual
	assert_bool(visual.animation_player.has_animation(&"stiff_arm")).is_true()
	assert_bool(visual.animation_player.has_animation(&"ball_switch_hands")).is_true()

	body.carrier_moves.start_stiff_arm(Vector3(0.0, 0.0, 5.0))
	visual._step_upper_body(1.0 / 60.0)
	assert_str(String(visual.upper_body.active_clip())).is_equal("stiff_arm")

	# Juking one side then the opposite side triggers ball_switch_hands.
	body.carrier_moves.reset()
	visual._step_upper_body(1.0 / 60.0)
	body.carrier_moves.start_juke(-1, Vector3(0.0, 0.0, 5.0))
	visual._step_upper_body(1.0 / 60.0)
	body.carrier_moves.reset()
	visual._step_upper_body(1.0 / 60.0)
	body.carrier_moves.start_juke(1, Vector3(0.0, 0.0, 5.0))
	visual._step_upper_body(1.0 / 60.0)
	assert_str(String(visual.upper_body.active_clip())).is_equal("ball_switch_hands")
