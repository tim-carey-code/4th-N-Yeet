# Tests for scenes/match/field.gd: the blockout field built from ArenaData.
extends GdUnitTestSuite

const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const STANDARD_11V11 := "res://data/arenas/standard_11v11.tres"
const MM := 0.001

var _field: Field


func before_test() -> void:
	_field = Field.new()


func after_test() -> void:
	_field.free()


func _build(arena_path: String) -> ArenaData:
	var arena: ArenaData = load(arena_path)
	_field.arena = arena
	assert_bool(_field.build()).is_true()
	return arena


func _box(body: Node) -> Vector3:
	return ((body.get_child(0) as CollisionShape3D).shape as BoxShape3D).size


func _segments() -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	for wall in _field.get_node("Built/Walls").get_children():
		for seg in wall.get_children():
			out.append(seg as StaticBody3D)
	return out


func test_scene_loads_and_builds_the_capsule() -> void:
	var scene: Field = (load("res://scenes/match/field.tscn") as PackedScene).instantiate()
	assert_object(scene.arena).is_not_null()
	assert_bool(scene.build()).is_true()
	assert_object(scene.get_node_or_null("Built/Ground")).is_not_null()
	scene.free()


func test_ground_matches_arena_size() -> void:
	var arena := _build(CAPSULE_7V7)
	var size := _box(_field.get_node("Built/Ground"))
	assert_float(size.x).is_equal_approx(arena.total_width_m(), MM)
	assert_float(size.z).is_equal_approx(arena.total_length_m(), MM)
	# GDD 04: 80 + 2 x 10 yd long, 40 + 2 x 1 yd wide.
	assert_float(size.z).is_equal_approx(91.44, MM)
	assert_float(size.x).is_equal_approx(38.405, MM)


func test_walls_enclose_the_play_area_at_data_height() -> void:
	var arena := _build(CAPSULE_7V7)
	var half_w := arena.total_width_m() / 2.0
	var half_l := arena.total_length_m() / 2.0
	var t := Field.WALL_THICKNESS_M
	var home: Node3D = _field.get_node("Built/Walls/HomeEnd/Middle")
	var left: Node3D = _field.get_node("Built/Walls/LeftSide/Middle")
	# Inner faces sit exactly on the edge of the play area.
	assert_float(home.position.z + t / 2.0).is_equal_approx(-half_l, MM)
	assert_float(left.position.x + t / 2.0).is_equal_approx(-half_w, MM)
	assert_float((_field.get_node("Built/Walls/AwayEnd/Middle") as Node3D).position.z - t / 2.0).is_equal_approx(half_l, MM)
	assert_float((_field.get_node("Built/Walls/RightSide/Middle") as Node3D).position.x - t / 2.0).is_equal_approx(half_w, MM)
	for seg in _segments():
		assert_float(_box(seg).y).is_equal_approx(arena.wall_height_m, MM)
	# Each wall's segments add up to its inside length (plus corner overlap on end walls).
	var home_len := 0.0
	for seg in _field.get_node("Built/Walls/HomeEnd").get_children():
		home_len += _box(seg).x
	assert_float(home_len).is_equal_approx(arena.total_width_m() + 2.0 * t, MM)
	var left_len := 0.0
	for seg in _field.get_node("Built/Walls/LeftSide").get_children():
		left_len += _box(seg).z
	assert_float(left_len).is_equal_approx(arena.total_length_m(), MM)


func test_swapping_in_11v11_resizes_the_field() -> void:
	_build(CAPSULE_7V7)
	var small := _box(_field.get_node("Built/Ground"))
	var big_arena := _build(STANDARD_11V11)
	var big := _box(_field.get_node("Built/Ground"))
	assert_float(big.z).is_equal_approx(big_arena.total_length_m(), MM)
	assert_float(big.x).is_equal_approx(big_arena.total_width_m(), MM)
	assert_float(big.z).is_greater(small.z)
	assert_float(big.x).is_greater(small.x)
	# The old build is gone: one Built node, one set of walls.
	assert_int(_field.get_children().size()).is_equal(1)
	assert_int(_segments().size()).is_equal(12)


func test_first_down_lines_painted_for_both_directions() -> void:
	var arena := _build(CAPSULE_7V7)
	# Own 30, opp 30, opp 10 for each team: 10, 30, 50, 70 yd from the home goal.
	assert_array(Array(_field.painted_first_down_yards())).is_equal([10.0, 30.0, 50.0, 70.0])
	var found: Array[float] = []
	for node in _field.get_node("Built/Lines").get_children():
		if node.is_in_group(&"first_down_lines"):
			var yards: float = node.get_meta(&"yards_from_home_goal")
			found.append(yards)
			assert_float((node as Node3D).position.z).is_equal_approx(
				-arena.field_length_m() / 2.0 + ArenaData.yd_to_m(yards), MM)
			assert_float((node as Node3D).position.y).is_greater(0.0)
	found.sort()
	assert_array(found).is_equal([10.0, 30.0, 50.0, 70.0])


func test_11v11_lines_follow_its_data() -> void:
	_build(STANDARD_11V11)
	assert_array(Array(_field.painted_first_down_yards())).is_equal([10.0, 30.0, 50.0, 70.0, 90.0])


func test_wall_surface_reads_from_physics_layer() -> void:
	_build(CAPSULE_7V7)
	assert_int(Field.surface_of(_field.get_node("Built/Walls/HomeEnd/Middle"))).is_equal(ArenaData.WallSurface.CONCRETE)
	assert_int(Field.surface_of(_field.get_node("Built/Walls/AwayEnd/CornerA"))).is_equal(ArenaData.WallSurface.CONCRETE)
	assert_int(Field.surface_of(_field.get_node("Built/Walls/LeftSide/Middle"))).is_equal(ArenaData.WallSurface.PADDED)
	assert_int(Field.surface_of(_field.get_node("Built/Ground"))).is_equal(Field.NOT_A_WALL)
	assert_int(Field.surface_of(null)).is_equal(Field.NOT_A_WALL)
	for seg in _segments():
		# Exactly one wall layer per segment, nothing else.
		assert_int(seg.collision_layer).is_equal(1 << (Field.SURFACE_LAYERS[Field.surface_of(seg)] - 1))


func test_chainlink_wall_blocks_wall_moves() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.wall_surfaces = PackedInt32Array([0, 1, 2, 2])
	_field.arena = arena
	assert_bool(_field.build()).is_true()
	var chain: Node = _field.get_node("Built/Walls/RightSide/Middle")
	assert_int(Field.surface_of(chain)).is_equal(ArenaData.WallSurface.CHAINLINK)
	assert_bool(Field.allows_wall_moves(chain)).is_false()
	assert_bool(Field.allows_wall_moves(_field.get_node("Built/Walls/AwayEnd/Middle"))).is_true()
	assert_bool(Field.allows_wall_moves(_field.get_node("Built/Walls/HomeEnd/Middle"))).is_true()


func test_corners_are_flagged_with_no_wall_moves() -> void:
	var arena := _build(CAPSULE_7V7)
	var c := arena.corner_no_wall_moves_m
	var corners := 0
	for seg in _segments():
		var is_corner := String(seg.name).begins_with("Corner")
		assert_bool(seg.is_in_group(Field.NO_WALL_MOVES_GROUP)).is_equal(is_corner)
		assert_bool(Field.allows_wall_moves(seg)).is_equal(not is_corner)
		if is_corner:
			corners += 1
	assert_int(corners).is_equal(8)
	# Sideline corners are exactly the corner distance; end-wall corners also cover the wall thickness.
	assert_float(_box(_field.get_node("Built/Walls/LeftSide/CornerA")).z).is_equal_approx(c, MM)
	assert_float(_box(_field.get_node("Built/Walls/HomeEnd/CornerB")).x).is_equal_approx(c + Field.WALL_THICKNESS_M, MM)
	# The corner segment starts exactly at the inside corner.
	var corner: Node3D = _field.get_node("Built/Walls/LeftSide/CornerA")
	assert_float(corner.position.z - c / 2.0).is_equal_approx(-arena.total_length_m() / 2.0, MM)


func test_ground_is_on_the_ground_layer_only() -> void:
	_build(CAPSULE_7V7)
	assert_int((_field.get_node("Built/Ground") as StaticBody3D).collision_layer).is_equal(1 << (Field.LAYER_GROUND - 1))


func test_invalid_arena_builds_nothing() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.wall_surfaces = PackedInt32Array([0, 0])
	_field.arena = arena
	assert_bool(_field.build()).is_false()
	assert_object(_field.get_node_or_null("Built")).is_null()
	_field.arena = null
	assert_bool(_field.build()).is_false()


func test_layer_constants_match_project_settings() -> void:
	var expected := {
		Field.LAYER_GROUND: "ground",
		Field.LAYER_WALL_CONCRETE: "wall_concrete",
		Field.LAYER_WALL_PADDED: "wall_padded",
		Field.LAYER_WALL_CHAINLINK: "wall_chainlink",
		Field.LAYER_PLAYER: "player",
		Field.LAYER_BALL: "ball",
	}
	for layer: int in expected:
		assert_str(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % layer, "")).is_equal(expected[layer])
