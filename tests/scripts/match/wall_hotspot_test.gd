# Tests for scripts/match/wall_hotspot.gd (issue #516): contact_at() and the
# spot's own validate(). Wall bodies are stand-ins carrying the same meta Field
# stamps; tests/scenes/match/field_test.gd covers the real ones.
extends GdUnitTestSuite

const X_AXIS := 0
const Z_AXIS := 2


func _wall(axis: int, spans: Array) -> Node:
	var body: Node = auto_free(Node.new())
	body.set_meta(WallHotspot.AXIS_META, axis)
	body.set_meta(WallHotspot.SPANS_META, PackedFloat32Array(spans))
	return body


func test_contact_inside_a_span_hits() -> void:
	var wall := _wall(Z_AXIS, [-3.0, 3.0])
	assert_bool(WallHotspot.contact_at(wall, Vector3(0.0, 1.0, 0.0))).is_true()


func test_contact_outside_a_span_misses() -> void:
	var wall := _wall(Z_AXIS, [-3.0, 3.0])
	assert_bool(WallHotspot.contact_at(wall, Vector3(0.0, 1.0, -3.01))).is_false()
	assert_bool(WallHotspot.contact_at(wall, Vector3(0.0, 1.0, 3.01))).is_false()


func test_both_ends_of_a_span_count() -> void:
	var wall := _wall(Z_AXIS, [-3.0, 3.0])
	assert_bool(WallHotspot.contact_at(wall, Vector3(0.0, 1.0, -3.0))).is_true()
	assert_bool(WallHotspot.contact_at(wall, Vector3(0.0, 1.0, 3.0))).is_true()


func test_only_the_wall_axis_and_not_height_decides_the_hit() -> void:
	# An end wall runs along X: Z and Y are ignored.
	var end_wall := _wall(X_AXIS, [4.0, 8.0])
	assert_bool(WallHotspot.contact_at(end_wall, Vector3(6.0, 99.0, 99.0))).is_true()
	assert_bool(WallHotspot.contact_at(end_wall, Vector3(0.0, 1.0, 6.0))).is_false()
	# A sideline runs along Z: X is ignored.
	var sideline := _wall(Z_AXIS, [4.0, 8.0])
	assert_bool(WallHotspot.contact_at(sideline, Vector3(99.0, 1.0, 6.0))).is_true()
	assert_bool(WallHotspot.contact_at(sideline, Vector3(6.0, 1.0, 0.0))).is_false()


func test_every_span_on_a_wall_is_checked() -> void:
	var wall := _wall(Z_AXIS, [-10.0, -8.0, 8.0, 10.0])
	assert_bool(WallHotspot.contact_at(wall, Vector3(0.0, 1.0, -9.0))).is_true()
	assert_bool(WallHotspot.contact_at(wall, Vector3(0.0, 1.0, 9.0))).is_true()
	assert_bool(WallHotspot.contact_at(wall, Vector3(0.0, 1.0, 0.0))).is_false()


func test_a_wall_with_no_usable_spans_never_hits() -> void:
	assert_bool(WallHotspot.contact_at(_wall(Z_AXIS, []), Vector3.ZERO)).is_false()
	# A dangling start with no end is ignored, not read past.
	assert_bool(WallHotspot.contact_at(_wall(Z_AXIS, [0.0]), Vector3.ZERO)).is_false()
	var axis_only: Node = auto_free(Node.new())
	axis_only.set_meta(WallHotspot.AXIS_META, Z_AXIS)
	assert_bool(WallHotspot.contact_at(axis_only, Vector3.ZERO)).is_false()


func test_a_body_without_a_valid_axis_never_hits() -> void:
	var unstamped: Node = auto_free(Node.new())
	assert_bool(WallHotspot.contact_at(unstamped, Vector3.ZERO)).is_false()
	assert_bool(WallHotspot.contact_at(_wall(-1, [-3.0, 3.0]), Vector3.ZERO)).is_false()


func test_a_missing_or_freed_collider_never_hits() -> void:
	# A raycast miss has no collider key, so the controller may pass null.
	assert_bool(WallHotspot.contact_at(null, Vector3.ZERO)).is_false()
	assert_bool(WallHotspot.contact_at(7, Vector3.ZERO)).is_false()
	var freed := Node.new()
	freed.set_meta(WallHotspot.AXIS_META, Z_AXIS)
	freed.set_meta(WallHotspot.SPANS_META, PackedFloat32Array([-3.0, 3.0]))
	freed.free()
	assert_bool(WallHotspot.contact_at(freed, Vector3.ZERO)).is_false()


func test_validate_checks_the_side_and_width() -> void:
	var spot := WallHotspot.new()
	spot.width_yd = 6.0
	for side in ArenaData.Wall.size():
		spot.side = side
		assert_array(Array(spot.validate())).is_empty()
	spot.side = -1
	assert_array(Array(spot.validate())).has_size(1)
	spot.side = ArenaData.Wall.LEFT_SIDE
	spot.width_yd = -1.0
	assert_array(Array(spot.validate())).has_size(1)
