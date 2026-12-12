# Tests for scripts/player/stance_motion.gd (issue #525): the blend, the drop and the
# crouch pose on the real skeleton.
extends GdUnitTestSuite

const DT := 1.0 / 60.0

var _tuning: StanceTuning = preload("res://data/players/stance_tuning.tres")


func _run(motion: StanceMotion, seconds: float, kind: StringName, holding: bool) -> void:
	for i in roundi(seconds / DT):
		motion.step(DT, kind, holding, _tuning)


func _skeleton() -> Skeleton3D:
	var model := auto_free((load("res://assets/characters/base_player.glb") as PackedScene).instantiate()) as Node
	add_child(model)
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	sk.reset_bone_poses()
	return sk


func test_it_eases_in_and_out() -> void:
	var m := StanceMotion.new()
	_run(m, _tuning.blend_in_s * 0.5, StanceTuning.TWO_POINT, true)
	assert_float(m.blend()).is_equal_approx(0.5, 0.06)
	_run(m, _tuning.blend_in_s, StanceTuning.TWO_POINT, true)
	assert_float(m.blend()).is_equal(1.0)
	_run(m, _tuning.release_s * 0.5, StanceTuning.TWO_POINT, false)
	assert_float(m.blend()).is_equal_approx(0.5, 0.08)
	_run(m, _tuning.release_s, StanceTuning.TWO_POINT, false)
	assert_float(m.blend()).is_equal(0.0)
	assert_str(String(m.kind())).is_empty()


func test_only_the_crouches_without_a_clip_are_posed_in_code() -> void:
	var m := StanceMotion.new()
	_run(m, 1.0, StanceTuning.THREE_POINT, true)
	assert_str(String(m.kind())).is_equal("three_point")
	assert_bool(m.is_posed()).is_false()
	var q := StanceMotion.new()
	_run(q, 1.0, StanceTuning.QB_SET, true)
	assert_bool(q.is_posed()).is_true()


func test_the_drop_follows_the_blend_and_kind() -> void:
	var m := StanceMotion.new()
	assert_float(m.drop_m(_tuning)).is_equal(0.0)
	_run(m, 1.0, StanceTuning.QB_SET, true)
	assert_float(m.drop_m(_tuning)).is_equal_approx(_tuning.qb_drop_m, 0.0001)
	var w := StanceMotion.new()
	_run(w, 1.0, StanceTuning.TWO_POINT, true)
	assert_float(w.drop_m(_tuning)).is_equal_approx(_tuning.two_point_drop_m, 0.0001)
	var l := StanceMotion.new()
	_run(l, 1.0, StanceTuning.THREE_POINT, true)
	assert_float(l.drop_m(_tuning)).is_equal(0.0)


func test_a_new_stance_fades_the_old_one_out_first() -> void:
	var m := StanceMotion.new()
	_run(m, 1.0, StanceTuning.TWO_POINT, true)
	m.step(DT, StanceTuning.QB_SET, true, _tuning)
	assert_str(String(m.kind())).is_equal("two_point")
	_run(m, 1.0, StanceTuning.QB_SET, true)
	assert_str(String(m.kind())).is_equal("qb_set")


func test_crouch_bends_the_knees_forward_and_leans_the_back() -> void:
	var sk := _skeleton()
	var knee := sk.find_bone(&"LeftLowerLeg")
	var head := sk.find_bone(&"Head")
	var knee_before := sk.get_bone_global_pose(knee).origin
	var head_before := sk.get_bone_global_pose(head).origin
	var m := StanceMotion.new()
	_run(m, 1.0, StanceTuning.TWO_POINT, true)
	m.pose_bones(sk, _tuning)
	var knee_after := sk.get_bone_global_pose(knee).origin
	var head_after := sk.get_bone_global_pose(head).origin
	# Forward is +Z in the model's axes; the head comes forward and down over the knees.
	assert_float(knee_after.z).is_greater(knee_before.z)
	assert_float(head_after.z).is_greater(head_before.z)
	assert_float(head_after.y).is_less(head_before.y)


func test_nothing_is_posed_when_the_stance_is_off() -> void:
	var sk := _skeleton()
	var knee := sk.find_bone(&"LeftLowerLeg")
	var before := sk.get_bone_global_pose(knee).origin
	StanceMotion.new().pose_bones(sk, _tuning)
	assert_vector(sk.get_bone_global_pose(knee).origin).is_equal_approx(before, Vector3(0.0001, 0.0001, 0.0001))
	var m := StanceMotion.new()
	_run(m, 1.0, StanceTuning.THREE_POINT, true)
	m.pose_bones(sk, _tuning)
	assert_vector(sk.get_bone_global_pose(knee).origin).is_equal_approx(before, Vector3(0.0001, 0.0001, 0.0001))


func test_the_qb_reaches_his_hands_forward() -> void:
	var sk := _skeleton()
	var hand := sk.find_bone(&"RightHand")
	var before := sk.get_bone_global_pose(hand).origin
	var m := StanceMotion.new()
	_run(m, 1.0, StanceTuning.QB_SET, true)
	m.pose_bones(sk, _tuning)
	assert_float(sk.get_bone_global_pose(hand).origin.z).is_greater(before.z)
