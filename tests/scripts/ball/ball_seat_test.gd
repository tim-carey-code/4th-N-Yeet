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

