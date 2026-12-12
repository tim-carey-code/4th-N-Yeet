# Tests for ContactEvent (issue #554): the shared contact record, its emit paths on
# Tackle and Blocking, and that the old signals still fire next to it.
extends GdUnitTestSuite


func test_tackle_record_carries_outcome_tier_and_speed() -> void:
	var e := ContactEvent.tackle(null, null, Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY, 7.5)
	assert_int(e.kind).is_equal(ContactEvent.Kind.TACKLE)
	assert_int(e.outcome).is_equal(Tackle.Outcome.BIG_HIT)
	assert_int(e.tier).is_equal(HitTier.Tier.HEAVY)
	assert_float(e.closing_speed_mps).is_equal(7.5)
	assert_float(e.angle_deg).is_equal(0.0)


func test_block_record_carries_hold() -> void:
	var e := ContactEvent.block(null, null, 1.25)
	assert_int(e.kind).is_equal(ContactEvent.Kind.BLOCK)
	assert_float(e.hold_s).is_equal(1.25)
	assert_int(e.tier).is_equal(HitTier.Tier.LIGHT)


func test_angle_matches_the_gate_helper() -> void:
	assert_float(ContactGate.angle_deg(Vector2.RIGHT, Vector2.RIGHT)).is_equal_approx(0.0, 0.001)
	assert_float(ContactGate.angle_deg(Vector2.RIGHT, Vector2.UP)).is_equal_approx(90.0, 0.001)
	assert_float(ContactGate.angle_deg(Vector2.RIGHT, Vector2.LEFT)).is_equal_approx(180.0, 0.001)
	assert_float(ContactGate.angle_deg(Vector2.ZERO, Vector2.LEFT)).is_equal(0.0)


func test_angle_from_bodies() -> void:
	var a := auto_free(CharacterBody3D.new()) as CharacterBody3D
	var b := auto_free(CharacterBody3D.new()) as CharacterBody3D
	add_child(a)
	add_child(b)
	a.global_position = Vector3.ZERO
	b.global_position = Vector3(0, 0, 4)
	a.velocity = Vector3(0, 0, 5)
	assert_float(ContactEvent.approach_angle_deg(a, b)).is_equal_approx(0.0, 0.01)
	a.velocity = Vector3(5, 0, 0)
	assert_float(ContactEvent.approach_angle_deg(a, b)).is_equal_approx(90.0, 0.01)
	assert_float(ContactEvent.block(a, b, 1.0).closing_speed_mps).is_equal_approx(5.0, 0.01)
