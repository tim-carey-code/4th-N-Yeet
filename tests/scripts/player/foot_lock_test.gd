# Checks for the foot lock (issue #704): the two-bone leg solve reaches its target
# without stretching the leg or turning the foot, a planted foot stays where it
# landed while the body moves over it, and the lock stays out when it is switched
# off, not asked for, or the body is still too fast.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const TUNING := preload("res://data/players/foot_lock_tuning.tres")
const DT := 1.0 / 60.0
const LEG_BONES: Array[String] = ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg",
		"RightFoot"]


## A player's skeleton with both feet on the turf and the knees bent (hips 10 cm
## under a stand), so a leg has room to reach a foot the body moves away from.
func _standing_skeleton() -> Skeleton3D:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	var v := body.get_node("Visual") as PlayerVisual
	v.set_physics_process(false)
	v.apply(0.0, false, false)
	v.animation_tree.advance(0.2)
	v.animation_tree.active = false
	var sk := v.find_child("Skeleton3D", true, false) as Skeleton3D
	var ankles: Array[Vector3] = []
	for side: String in ["Left", "Right"]:
		ankles.append(sk.get_bone_global_pose(sk.find_bone(side + "Foot")).origin)
	var hips := sk.find_bone("Hips")
	var parent := sk.get_bone_parent(hips)
	var parent_pose := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	sk.set_bone_pose_position(hips, parent_pose.affine_inverse()
			* (sk.get_bone_global_pose(hips).origin + Vector3(0.0, -0.1, 0.0)))
	var i := 0
	for side: String in ["Left", "Right"]:
		FootLock.solve_leg(sk, sk.find_bone(side + "UpperLeg"), sk.find_bone(side + "LowerLeg"),
				sk.find_bone(side + "Foot"), ankles[i], 1.0)
		i += 1
	return sk


func _leg_pose(sk: Skeleton3D) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for b in LEG_BONES:
		out.append(sk.get_bone_pose_rotation(sk.find_bone(b)))
	return out


## Puts the legs back on the clip's pose, as the animation does every frame.
func _restore(sk: Skeleton3D, pose: Array[Quaternion]) -> void:
	for i in LEG_BONES.size():
		sk.set_bone_pose_rotation(sk.find_bone(LEG_BONES[i]), pose[i])


func _toe(sk: Skeleton3D, world: Transform3D, side: String) -> Vector3:
	return world * sk.get_bone_global_pose(sk.find_bone(side + "Toes")).origin


func test_the_data_file_is_valid() -> void:
	assert_array(TUNING.validate()).is_empty()
	assert_bool(TUNING.enabled).is_true()


func test_solve_leg_puts_the_ankle_on_the_target_and_keeps_the_foot_turned_as_it_was() -> void:
	var sk := _standing_skeleton()
	var upper := sk.find_bone("LeftUpperLeg")
	var lower := sk.find_bone("LeftLowerLeg")
	var foot := sk.find_bone("LeftFoot")
	var before := sk.get_bone_global_pose(foot)
	var thigh := sk.get_bone_global_pose(lower).origin.distance_to(sk.get_bone_global_pose(upper).origin)
	var shin := before.origin.distance_to(sk.get_bone_global_pose(lower).origin)
	var target := before.origin + Vector3(0.04, 0.05, -0.08)
	var reached := FootLock.solve_leg(sk, upper, lower, foot, target, 0.99)
	var after := sk.get_bone_global_pose(foot)
	assert_float(reached.distance_to(target)).is_less(0.001)
	assert_float(after.origin.distance_to(target)).is_less(0.002)
	# The bones keep their lengths and the foot its own rotation.
	assert_float(sk.get_bone_global_pose(lower).origin.distance_to(sk.get_bone_global_pose(upper).origin)) \
			.is_equal_approx(thigh, 0.001)
	assert_float(after.origin.distance_to(sk.get_bone_global_pose(lower).origin)).is_equal_approx(shin, 0.001)
	assert_float(after.basis.orthonormalized().get_rotation_quaternion().angle_to(
			before.basis.orthonormalized().get_rotation_quaternion())).is_less(0.01)


func test_solve_leg_never_stretches_the_leg_past_its_length() -> void:
	var sk := _standing_skeleton()
	var upper := sk.find_bone("RightUpperLeg")
	var lower := sk.find_bone("RightLowerLeg")
	var foot := sk.find_bone("RightFoot")
	var hip := sk.get_bone_global_pose(upper).origin
	var length := sk.get_bone_global_pose(lower).origin.distance_to(hip) \
			+ sk.get_bone_global_pose(foot).origin.distance_to(sk.get_bone_global_pose(lower).origin)
	var reached := FootLock.solve_leg(sk, upper, lower, foot, hip + Vector3(0.0, -1.0, 1.2), 0.99)
	assert_float(reached.distance_to(hip)).is_equal_approx(length * 0.99, 0.001)
	assert_float(sk.get_bone_global_pose(foot).origin.distance_to(hip)).is_less(length)


func test_a_planted_foot_stays_where_it_landed_while_the_body_moves_over_it() -> void:
	var sk := _standing_skeleton()
	var pose := _leg_pose(sk)
	var lock := FootLock.new(TUNING)
	var world := sk.global_transform
	lock.pose_bones(sk, world, true, 3.0, DT)
	assert_bool(lock.is_locked(&"Left")).is_true()
	assert_bool(lock.is_locked(&"Right")).is_true()
	var left := _toe(sk, world, "Left")
	var right := _toe(sk, world, "Right")
	# The body travels 18 cm in six frames; the clip's feet would go with it.
	for i in 6:
		world = world.translated(Vector3(0.01, 0.0, 0.03))
		_restore(sk, pose)
		assert_float(_toe(sk, world, "Left").distance_to(left)).is_greater(0.02)
		lock.pose_bones(sk, world, true, 3.0, DT)
		assert_float(_toe(sk, world, "Left").distance_to(left)).is_less(0.003)
		assert_float(_toe(sk, world, "Right").distance_to(right)).is_less(0.003)
	assert_bool(lock.is_posing()).is_true()


func test_a_foot_that_is_let_go_eases_back_onto_the_clip() -> void:
	var sk := _standing_skeleton()
	var pose := _leg_pose(sk)
	var lock := FootLock.new(TUNING)
	var world := sk.global_transform
	lock.pose_bones(sk, world, true, 3.0, DT)
	world = world.translated(Vector3(0.0, 0.0, 0.12))
	_restore(sk, pose)
	lock.pose_bones(sk, world, true, 3.0, DT)
	var held := _toe(sk, world, "Left")
	# The clip stops asking: the foot lets go and closes the gap at release_mps.
	_restore(sk, pose)
	var on_clip := _toe(sk, world, "Left")
	lock.pose_bones(sk, world, false, 3.0, DT)
	assert_bool(lock.is_locked(&"Left")).is_false()
	var gap := _toe(sk, world, "Left").distance_to(on_clip)
	assert_float(gap).is_less(held.distance_to(on_clip))
	assert_float(gap).is_equal_approx(0.12 - TUNING.release_mps * DT, 0.004)
	for i in 10:
		_restore(sk, pose)
		lock.pose_bones(sk, world, false, 3.0, DT)
	assert_bool(lock.is_posing()).is_false()
	assert_float(_toe(sk, world, "Left").distance_to(on_clip)).is_less(0.001)


func test_no_lock_when_switched_off_not_asked_for_or_too_fast() -> void:
	var sk := _standing_skeleton()
	var world := sk.global_transform
	var off := TUNING.duplicate() as FootLockTuning
	off.enabled = false
	var lock := FootLock.new(off)
	lock.pose_bones(sk, world, true, 3.0, DT)
	assert_bool(lock.is_locked(&"Left")).is_false()
	lock = FootLock.new(TUNING)
	lock.pose_bones(sk, world, false, 3.0, DT)
	assert_bool(lock.is_locked(&"Left")).is_false()
	lock.pose_bones(sk, world, true, TUNING.max_lock_speed_mps + 0.5, DT)
	assert_bool(lock.is_locked(&"Left")).is_false()
	assert_bool(lock.is_posing()).is_false()


func test_reset_lets_both_feet_go_at_once() -> void:
	var sk := _standing_skeleton()
	var pose := _leg_pose(sk)
	var lock := FootLock.new(TUNING)
	var world := sk.global_transform
	lock.pose_bones(sk, world, true, 3.0, DT)
	world = world.translated(Vector3(0.0, 0.0, 0.1))
	_restore(sk, pose)
	lock.pose_bones(sk, world, true, 3.0, DT)
	assert_bool(lock.is_posing()).is_true()
	lock.reset()
	assert_bool(lock.is_locked(&"Left")).is_false()
	assert_bool(lock.is_posing()).is_false()


func test_bad_tuning_is_reported() -> void:
	var t := TUNING.duplicate() as FootLockTuning
	t.release_height_m = t.contact_height_m - 0.01
	assert_array(t.validate()).is_not_empty()
