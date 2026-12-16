# Checks for the upper-body layer on the player visual (issue #549): the filtered
# blend node is in the tree, the catch hands play on a pass about to arrive, and the
# legs keep the run clip while they do (at a jog and at a sprint).
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const DT := 1.0 / 60.0
const LEG := &"RightUpperLeg"
const ARM := &"LeftUpperArm"


func _visual() -> PlayerVisual:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	return body.get_node("Visual") as PlayerVisual


func _pose(v: PlayerVisual, bone: StringName) -> Transform3D:
	var sk := v.find_child("Skeleton3D", true, false) as Skeleton3D
	return sk.get_bone_pose(sk.find_bone(String(bone)))


func _same(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.is_equal_approx(b.origin) and a.basis.is_equal_approx(b.basis)


func test_the_tree_has_a_filtered_one_shot_on_the_upper_body_only() -> void:
	var v := _visual()
	var root := v.animation_tree.tree_root as AnimationNodeBlendTree
	var shot := root.get_node(UpperBodyLayer.NODE) as AnimationNodeOneShot
	assert_bool(shot.filter_enabled).is_true()
	assert_bool(shot.is_path_filtered(NodePath("Armature/Skeleton3D:LeftHand"))).is_true()
	assert_bool(shot.is_path_filtered(NodePath("Armature/Skeleton3D:LeftFoot"))).is_false()
	assert_bool(shot.is_path_filtered(NodePath("Armature/Skeleton3D:Hips"))).is_false()
	assert_bool(v.animation_player.has_animation(&"catch_hands")).is_true()


func test_legs_keep_the_run_while_the_hands_play_at_jog_and_sprint() -> void:
	for speed: float in [PlayerVisual.DEFAULT_TUNING.jog_speed_mps, PlayerVisual.DEFAULT_TUNING.sprint_speed_mps]:
		var plain := _visual()
		var layered := _visual()
		plain.apply(speed, false, false)
		layered.apply(speed, false, false)
		assert_bool(layered.play_upper_body(&"catch_hands")).is_true()
		for _i in 3:  # in steps: the one-shot fades in over the first ticks, so one big step shows no blend
			plain.animation_tree.advance(0.1)
			layered.animation_tree.advance(0.1)
		assert_bool(_same(_pose(plain, LEG), _pose(layered, LEG))).is_true()
		assert_bool(_same(_pose(plain, ARM), _pose(layered, ARM))).is_false()


func test_the_arms_return_to_the_run_when_the_clip_is_done() -> void:
	var plain := _visual()
	var layered := _visual()
	var speed := PlayerVisual.DEFAULT_TUNING.jog_speed_mps
	plain.apply(speed, false, false)
	layered.apply(speed, false, false)
	layered.play_upper_body(&"catch_hands")
	layered.animation_tree.advance(0.1)
	plain.animation_tree.advance(0.1)
	for i in 120:
		layered.animation_tree.advance(DT)
		plain.animation_tree.advance(DT)
		layered._step_upper_body(DT)
	assert_bool(layered.upper_body.is_playing()).is_false()
	assert_bool(_same(_pose(plain, ARM), _pose(layered, ARM))).is_true()


func test_an_unknown_clip_is_refused() -> void:
	assert_bool(_visual().play_upper_body(&"nope")).is_false()


func test_the_catch_hands_start_once_when_the_pass_is_about_to_land_close() -> void:
	var v := _visual()
	var t := v.upper_body_tuning
	assert_bool(v.try_start_catch_hands(t.catch_contact_s + 0.5, 1.0)).is_false()
	assert_bool(v.try_start_catch_hands(0.1, t.catch_trigger_radius_m + 2.0)).is_false()
	assert_bool(v.try_start_catch_hands(0.1, 1.0)).is_true()
	assert_str(String(v.upper_body.active_clip())).is_equal(String(t.catch_clip))
	assert_bool(v.try_start_catch_hands(0.05, 1.0)).is_false()
