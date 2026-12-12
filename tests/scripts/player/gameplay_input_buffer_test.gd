# Tests for GameplayInputBuffer.consume (issue #438).
extends GdUnitTestSuite


func after_test() -> void:
	Input.action_release(&"jump")


func test_consume_drops_the_press_edge_and_the_remembered_action_but_not_the_hold() -> void:
	var buffer := GameplayInputBuffer.new()
	Input.action_press(&"jump")
	buffer.sample(0, [&"jump"] as Array[StringName])
	buffer.remember(&"jump", 0.2)
	assert_bool(buffer.pressed(&"jump")).is_true()
	buffer.consume(&"jump")
	assert_bool(buffer.pressed(&"jump")).is_false()
	assert_str(String(buffer.action)).is_empty()
	assert_bool(buffer.held(&"jump")).is_true()
	# Still held next frame: no new press edge until it is released.
	buffer.sample(0, [&"jump"] as Array[StringName])
	assert_bool(buffer.pressed(&"jump")).is_false()


func test_consume_leaves_a_different_remembered_action_alone() -> void:
	var buffer := GameplayInputBuffer.new()
	buffer.remember(&"spin", 0.2)
	buffer.consume(&"jump")
	assert_str(String(buffer.action)).is_equal("spin")
