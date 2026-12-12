# Tests for knockable street props (issue #557): arena data, sleeping, waking
# once on touch, settling, and never blocking a player.
extends GdUnitTestSuite

const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const CONE := "res://scenes/props/traffic_cone.tscn"

var _field: Field


func before_test() -> void:
	_field = Field.new()
	_field.arena = load(CAPSULE_7V7)
	_field.dressing_enabled = false
	add_child(_field)


func after_test() -> void:
	if is_instance_valid(_field):
		_field.free()


func _props() -> Array[StreetProp]:
	var out: Array[StreetProp] = []
	for n in _field.find_children("*", "RigidBody3D", true, false):
		if n is StreetProp:
			out.append(n)
	return out


func _runner_at(prop: StreetProp, velocity: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.set_collision_layer_value(Field.LAYER_PLAYER, true)
	body.velocity = velocity
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	body.add_child(shape)
	add_child(body)
	body.global_position = prop.global_position - velocity.normalized() * 1.5
	return auto_free(body)


func _wait_asleep(prop: StreetProp, frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		if prop.sleeping:
			return


func test_arena_lists_props_with_data_fields() -> void:
	var arena: ArenaData = load(CAPSULE_7V7)
	assert_int(arena.props.size()).is_greater(0)
	var data := arena.props[0]
	assert_object(data.scene).is_not_null()
	assert_float(data.mass).is_greater(0.0)
	assert_float(data.friction).is_between(0.0, 1.0)
	assert_float(data.bounce).is_between(0.0, 1.0)
	assert_bool(data.sleeping).is_true()
	assert_array(arena.validate()).is_empty()


func test_field_builds_the_props() -> void:
	var arena: ArenaData = load(CAPSULE_7V7)
	assert_int(_props().size()).is_equal(arena.props.size())


func test_props_stand_off_the_play_lanes() -> void:
	var arena: ArenaData = load(CAPSULE_7V7)
	for data in arena.props:
		assert_bool(arena.prop_in_play_lane(data.position)).is_false()


func test_validate_rejects_a_prop_on_a_play_lane() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	var data := PropData.new()
	data.scene = load(CONE)
	data.position = Vector2(0.0, 0.0)
	arena.props = [data]
	assert_bool(arena.validate().is_empty()).is_false()
	data.position = Vector2(15.0, 0.0)
	assert_array(arena.validate()).is_empty()
	# End zone: the back strip is allowed, the rest is a lane.
	data.position = Vector2(0.0, arena.total_length_m() / 2.0 - 0.5)
	assert_array(arena.validate()).is_empty()
	data.position = Vector2(0.0, arena.total_length_m() / 2.0 - 3.0)
	assert_bool(arena.validate().is_empty()).is_false()


func test_sleeping_prop_stays_still() -> void:
	var prop := _props()[0]
	for i in 5:
		await get_tree().physics_frame
	var start := prop.global_position
	for i in 90:
		await get_tree().physics_frame
	assert_bool(prop.sleeping).is_true()
	# The ground contact may nudge it under a millimeter on the first step.
	assert_float(prop.global_position.distance_to(start)).is_less(0.001)
	assert_int(prop.wake_count).is_equal(0)


func test_touch_wakes_it_once_then_it_settles_and_sleeps() -> void:
	var prop := _props()[0]
	await get_tree().physics_frame
	var runner := _runner_at(prop, Vector3(4.0, 0.0, 0.0))
	var knocks := [0]
	prop.knocked.connect(func(_p: StreetProp, _t: Node3D) -> void: knocks[0] += 1)
	var start := prop.global_position
	assert_bool(prop.touch(runner)).is_true()
	assert_bool(prop.sleeping).is_false()
	# A second touch while it is still moving does not wake it again.
	assert_bool(prop.touch(runner)).is_false()
	assert_int(prop.wake_count).is_equal(1)
	assert_int(knocks[0]).is_equal(1)
	await _wait_asleep(prop, 600)
	assert_bool(prop.sleeping).is_true()
	assert_float(prop.global_position.distance_to(start)).is_greater(0.05)
	# Once settled it can be knocked again, as a new wake.
	assert_bool(prop.touch(runner)).is_true()
	assert_int(prop.wake_count).is_equal(2)


func test_a_slow_touch_does_not_wake_it() -> void:
	var prop := _props()[0]
	var runner := _runner_at(prop, Vector3(0.1, 0.0, 0.0))
	assert_bool(prop.touch(runner)).is_false()
	assert_bool(prop.sleeping).is_true()


func test_shove_goes_away_from_the_toucher() -> void:
	var prop := _props()[0]
	await get_tree().physics_frame
	var runner := _runner_at(prop, Vector3(4.0, 0.0, 0.0))
	runner.global_position = prop.global_position - Vector3(1.0, 0.0, 0.0)
	var start := prop.global_position
	prop.touch(runner)
	for i in 6:
		await get_tree().physics_frame
	assert_float(prop.global_position.x - start.x).is_greater(0.05)


func test_prop_does_not_collide_with_players_or_ball() -> void:
	var prop := _props()[0]
	assert_bool(prop.get_collision_layer_value(Field.LAYER_PLAYER)).is_false()
	assert_bool(prop.get_collision_layer_value(Field.LAYER_BALL)).is_false()
	assert_bool(prop.get_collision_mask_value(Field.LAYER_PLAYER)).is_false()
	assert_bool(prop.get_collision_mask_value(Field.LAYER_BALL)).is_false()
	# Nothing on the player or ball layers collides with the prop's layer either.
	assert_bool(prop.get_collision_layer_value(StreetProp.LAYER_PROP)).is_true()


func test_a_runner_entering_the_sensor_wakes_the_prop() -> void:
	var prop := _props()[0]
	await get_tree().physics_frame
	var runner := _runner_at(prop, Vector3(4.0, 0.0, 0.0))
	runner.global_position = prop.global_position + Vector3(-0.3, 0.2, 0.0)
	for i in 10:
		await get_tree().physics_frame
	assert_int(prop.wake_count).is_equal(1)


func test_layer_constants_match_the_field() -> void:
	assert_int(StreetProp.LAYER_GROUND).is_equal(Field.LAYER_GROUND)
	assert_int(StreetProp.LAYER_PLAYER).is_equal(Field.LAYER_PLAYER)
	assert_int(StreetProp.LAYER_BALL).is_equal(Field.LAYER_BALL)
	assert_array(StreetProp.WALL_LAYERS).is_equal(Field.SURFACE_LAYERS)
