# Tests for runtime clip mirroring and BoneMirrorTable (issue #632).
class_name ClipMirrorTest
extends GdUnitTestSuite

const TABLE_PATH := "res://data/players/bone_mirror_table.tres"
const BASE_PLAYER := preload("res://assets/characters/base_player.glb")
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const DT := 1.0 / 60.0


func test_shipped_bone_mirror_table_is_valid_and_matches_base_player_skeleton() -> void:
	var table := load(TABLE_PATH) as BoneMirrorTable
	assert_object(table).is_not_null()
	assert_array(table.validate()).is_empty()

	var root := BASE_PLAYER.instantiate()
	var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D
	assert_object(skel).is_not_null()
	for left_key: Variant in table.bone_pairs:
		var left := StringName(left_key)
		var right := StringName(table.bone_pairs[left_key])
		assert_int(skel.find_bone(String(left))).is_greater_equal(0)
		assert_int(skel.find_bone(String(right))).is_greater_equal(0)
		assert_str(String(table.opposite_bone(left))).is_equal(String(right))
		assert_str(String(table.opposite_bone(right))).is_equal(String(left))
	assert_str(String(table.opposite_bone(&"Spine"))).is_equal("Spine")
	root.free()


func test_validate_rejects_bad_bone_mirror_table() -> void:
	var empty := BoneMirrorTable.new()
	assert_array(empty.validate()).contains(["bone_pairs must not be empty"])

	var bad := BoneMirrorTable.new()
	bad.bone_pairs = {&"Spine": &"Spine"}
	assert_array(bad.validate()).contains(["bone_pairs cannot map Spine to itself"])

	bad.bone_pairs = {&"LeftHand": &"RightHand", &"LeftArm": &"RightHand"}
	assert_array(bad.validate()).contains(["duplicate right bone target RightHand"])

	bad.bone_pairs = {&"LeftHand": &"RightHand"}
	bad.mirror_rotation_axes = Vector3(2.0, -1.0, -1.0)
	assert_array(bad.validate()).contains(["mirror_rotation_axes components must be +1 or -1"])


func test_mirror_animation_swaps_tracks_negates_axes_and_is_an_involution() -> void:
	var table := load(TABLE_PATH) as BoneMirrorTable
	var anim := Animation.new()
	anim.length = 0.5
	var t_rot := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t_rot, NodePath("Armature/Skeleton3D:LeftUpperArm"))
	var q_orig := Quaternion(0.2, 0.3, -0.4, 0.842615).normalized()
	anim.rotation_track_insert_key(t_rot, 0.0, q_orig)

	var t_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(t_pos, NodePath("Armature/Skeleton3D:Hips"))
	anim.position_track_insert_key(t_pos, 0.0, Vector3(0.25, 0.9, -0.1))

	var mirrored := ClipMirror.mirror_animation(anim, table)
	assert_str(String(mirrored.track_get_path(t_rot))).is_equal("Armature/Skeleton3D:RightUpperArm")
	assert_str(String(mirrored.track_get_path(t_pos))).is_equal("Armature/Skeleton3D:Hips")
	var q_mir: Quaternion = mirrored.track_get_key_value(t_rot, 0)
	assert_float(q_mir.x).is_equal_approx(q_orig.x, 0.0001)
	assert_float(q_mir.y).is_equal_approx(-q_orig.y, 0.0001)
	assert_float(q_mir.z).is_equal_approx(-q_orig.z, 0.0001)
	assert_vector(mirrored.track_get_key_value(t_pos, 0) as Vector3) \
			.is_equal_approx(Vector3(-0.25, 0.9, -0.1), Vector3.ONE * 0.0001)

	var twice := ClipMirror.mirror_animation(mirrored, table)
	assert_str(String(twice.track_get_path(t_rot))).is_equal("Armature/Skeleton3D:LeftUpperArm")
	var q_twice: Quaternion = twice.track_get_key_value(t_rot, 0)
	assert_float(absf(q_twice.dot(q_orig))).is_equal_approx(1.0, 0.0001)
	assert_vector(twice.track_get_key_value(t_pos, 0) as Vector3) \
			.is_equal_approx(Vector3(0.25, 0.9, -0.1), Vector3.ONE * 0.0001)


func test_player_visual_mirrors_move_clips_for_left_handed_carrier() -> void:
	var righty := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	righty.human_controlled = false
	var r_data := PlayerData.new()
	r_data.dominant_hand = PlayerData.Hand.RIGHT
	righty.player_data = r_data
	add_child(righty)
	var r_vis := righty.get_node("Visual") as PlayerVisual

	var lefty := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	lefty.human_controlled = false
	var l_data := PlayerData.new()
	l_data.dominant_hand = PlayerData.Hand.LEFT
	lefty.player_data = l_data
	add_child(lefty)
	var l_vis := lefty.get_node("Visual") as PlayerVisual

	r_vis.apply(6.0, false, false)
	l_vis.apply(6.0, false, false)
	assert_bool(r_vis.is_left_handed_carrier()).is_false()
	assert_bool(l_vis.is_left_handed_carrier()).is_true()

	var r_lib := r_vis.animation_player.get_animation_library(&"")
	var l_lib := l_vis.animation_player.get_animation_library(&"")
	var r_spin := r_lib.get_animation(PlayerVisual.SPIN_MOVE)
	var l_spin := l_lib.get_animation(PlayerVisual.SPIN_MOVE)
	assert_object(r_spin).is_not_null()
	assert_object(l_spin).is_not_null()
	# Left-handed carrier's spin clip has mirrored Hips yaw (negated Y/Z on keys).
	var t_hips := -1
	for t in r_spin.get_track_count():
		if String(r_spin.track_get_path(t)).ends_with(":Hips") \
				and r_spin.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			t_hips = t
			break
	assert_int(t_hips).is_greater_equal(0)
	var mid_key := r_spin.track_get_key_count(t_hips) / 2
	var rq: Quaternion = r_spin.track_get_key_value(t_hips, mid_key)
	var lq: Quaternion = l_spin.track_get_key_value(t_hips, mid_key)
	assert_float(lq.y).is_equal_approx(-rq.y, 0.001)
