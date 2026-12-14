# The ball seated in an open carry hand (#734): as the hand swings through a run
# the ball turns smoothly with it and never flips about its nose.
extends GdUnitTestSuite

const BALL_SCENE := "res://scenes/match/ball.tscn"


func test_the_seated_ball_never_flips_in_the_hand() -> void:
	var ball := auto_free((load(BALL_SCENE) as PackedScene).instantiate()) as Ball
	var ready := Basis()
	for axis: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 1, 0.5).normalized()]:
		var last := Basis()
		var worst := 0.0
		for i in 181:
			# The hand turns 2 degrees a frame, all the way round.
			var hand := Transform3D(Basis(axis, deg_to_rad(2.0 * i)), Vector3.ZERO)
			var local := (hand.affine_inverse() * ball._seated_in_hand(hand, ready)).basis.orthonormalized()
			if i > 0:
				worst = maxf(worst, rad_to_deg(last.get_rotation_quaternion().angle_to(local.get_rotation_quaternion())))
			last = local
		assert_float(worst).override_failure_message(str(axis)).is_less(20.0)



## A skeleton with the bones the carry reads: a forearm along +Z from the elbow to
## the hand, the chest to one side of it (mirrored for a left hand).
func _arm_skeleton(left: bool) -> Skeleton3D:
	var skeleton := auto_free(Skeleton3D.new()) as Skeleton3D
	var m := -1.0 if left else 1.0
	var side := "Left" if left else "Right"
	var rests := {
		"Chest": Transform3D(Basis.IDENTITY, Vector3(-0.2 * m, 0.0, 0.0)),
		side + "LowerArm": Transform3D(Basis.IDENTITY, Vector3.ZERO),
		side + "Hand": Transform3D(_hand_basis(left), Vector3(0.0, 0.0, 0.25)),
	}
	for bone_name: String in rests:
		skeleton.add_bone(bone_name)
		var i := skeleton.find_bone(bone_name)
		skeleton.set_bone_rest(i, rests[bone_name])
		skeleton.set_bone_pose(i, rests[bone_name])
	return skeleton


## The hand's basis: fingers (Y) along the forearm, the palm toward the chest.
func _hand_basis(left: bool) -> Basis:
	var x := Vector3.LEFT if left else Vector3.RIGHT
	return Basis(x, Vector3.BACK, x.cross(Vector3.BACK))


class TuckedVisual extends Node:
	func is_ball_tucked() -> bool:
		return true


func test_a_tucked_ball_has_its_nose_at_the_hand_for_either_hand() -> void:
	var seats := {}
	for left: bool in [false, true]:
		var ball := auto_free((load(BALL_SCENE) as PackedScene).instantiate()) as Ball
		var skeleton := _arm_skeleton(left)
		var side := "Left" if left else "Right"
		ball._carry_skeleton = skeleton
		ball._carry_left = left
		ball._carry_bone = skeleton.find_bone(side + "Hand")
		ball._carry_forearm = skeleton.find_bone(side + "LowerArm")
		ball._carry_chest = skeleton.find_bone("Chest")
		ball._carry_visual = auto_free(TuckedVisual.new())
		var hand := skeleton.get_bone_global_pose(ball._carry_bone)
		var held := ball._held_in_hand(Transform3D.IDENTITY, hand, Basis())
		assert_int(held[0]).is_equal(Ball.GRIP_TUCK)
		var world: Transform3D = held[1]
		var tuning := ball.tuning
		var nose := world.origin + world.basis.z * tuning.ball_half_length_m
		var tail := world.origin - world.basis.z * tuning.ball_half_length_m
		# Nose toward the hand along the forearm, tail back toward the elbow.
		assert_float(world.basis.z.dot(Vector3.BACK)).is_greater(0.99)
		assert_float(nose.z).is_between(hand.origin.z, hand.origin.z + 0.12)
		assert_float(tail.z).is_less(hand.origin.z - 0.2)
		# Between the arm and the ribs.
		assert_float(world.origin.x * (-1.0 if left else 1.0)).is_less(0.0)
		seats[left] = world
	# The left hand's seat is the right's mirrored across the arm.
	var right_seat: Transform3D = seats[false]
	var left_seat: Transform3D = seats[true]
	assert_float(left_seat.origin.x).is_equal_approx(-right_seat.origin.x, 0.0005)
	assert_float(left_seat.origin.z).is_equal_approx(right_seat.origin.z, 0.0005)
	assert_float(left_seat.origin.y).is_equal_approx(right_seat.origin.y, 0.0005)


func test_the_body_push_takes_a_ball_in_the_belly_out_and_leaves_a_clear_one() -> void:
	var ball := auto_free((load(BALL_SCENE) as PackedScene).instantiate()) as Ball
	var skeleton := auto_free(Skeleton3D.new()) as Skeleton3D
	skeleton.add_bone("Hips")
	skeleton.add_bone("Spine")
	skeleton.set_bone_rest(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0)))
	skeleton.set_bone_pose(0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.0)))
	skeleton.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, 0.0)))
	skeleton.set_bone_pose(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, 0.0)))
	ball._carry_skeleton = skeleton
	ball._carry_body_segments = Ball._body_segments(skeleton)
	assert_int(ball._carry_body_segments.size()).is_equal(1)
	var tuning := ball.tuning
	# The ball's side on the front of the belly: its centre at the torso radius.
	var in_belly := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, tuning.carry_torso_radius_m))
	var push := ball._body_push(Transform3D.IDENTITY, in_belly)
	assert_float(push.z).is_greater(tuning.ball_half_length_m * 0.9)
	assert_float(absf(push.x)).is_less(0.001)
	# Moved out by that push it is clear.
	var out := Transform3D(Basis.IDENTITY, in_belly.origin + push)
	assert_float(ball._body_push(Transform3D.IDENTITY, out).length()).is_less(0.002)
	var clear := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.6))
	assert_vector(ball._body_push(Transform3D.IDENTITY, clear)).is_equal(Vector3.ZERO)
