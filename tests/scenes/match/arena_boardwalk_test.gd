# Tests for the boardwalk buildings and props (issue #448): each model fits its
# triangle, size and texture budget, and ArenaBoardwalk puts them behind the end
# stands, outside the walls, with no physics.
extends GdUnitTestSuite

const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const STANDARD_11V11 := "res://data/arenas/standard_11v11.tres"
const MAX_TEXTURE_PX := 1024

var _field: Field


func before_test() -> void:
	_field = Field.new()


func after_test() -> void:
	if is_instance_valid(_field):
		_field.free()


func _model_mesh(model: String) -> Mesh:
	var inst: Node = auto_free((load("%s%s.glb" % [ArenaBoardwalk.DIR, model]) as PackedScene).instantiate())
	var found := inst.find_children("*", "MeshInstance3D", true, false)
	assert_int(found.size()).is_equal(1)
	return (found[0] as MeshInstance3D).mesh


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		n += idx.size() / 3 if not idx.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func _boardwalk(path: String) -> ArenaBoardwalk:
	_field.arena = load(path)
	assert_bool(_field.build()).is_true()
	return _field.get_node("Built/Dressing/Boardwalk") as ArenaBoardwalk


func test_models_fit_their_triangle_budgets() -> void:
	for model: String in ArenaBoardwalk.SIZES:
		assert_int(_tris(_model_mesh(model))).is_between(500, ArenaBoardwalk.MAX_TRIS[model])


func test_models_have_real_world_size_and_origin_at_the_bottom() -> void:
	for model: String in ArenaBoardwalk.SIZES:
		var box := _model_mesh(model).get_aabb()
		assert_vector(box.size).is_equal_approx(ArenaBoardwalk.SIZES[model], Vector3.ONE * 0.1)
		assert_float(box.position.y).is_equal_approx(0.0, 0.02)
		assert_float(box.get_center().x).is_equal_approx(0.0, 0.1)
		assert_float(box.get_center().z).is_equal_approx(0.0, 0.1)


func test_model_textures_are_at_most_1024_px() -> void:
	for model: String in ArenaBoardwalk.SIZES:
		var mesh := _model_mesh(model)
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as BaseMaterial3D
			assert_object(mat).is_not_null()
			assert_object(mat.albedo_texture).is_not_null()
			for tex: Texture2D in [mat.albedo_texture, mat.normal_texture, mat.roughness_texture, mat.metallic_texture]:
				if tex != null:
					assert_int(tex.get_width()).is_less_equal(MAX_TEXTURE_PX)
					assert_int(tex.get_height()).is_less_equal(MAX_TEXTURE_PX)


func test_one_of_each_model_per_end() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		var bw := _boardwalk(path)
		assert_int(bw.placements.size()).is_equal(ArenaBoardwalk.SIZES.size() * 2)
		for model: String in ArenaBoardwalk.SIZES:
			var ends: Array = []
			for p: Array in bw.placements:
				if p[0] == model:
					ends.append(signf((p[1] as Transform3D).origin.z))
			ends.sort()
			assert_array(ends).is_equal([-1.0, 1.0])


func test_props_sit_behind_the_end_stands_and_outside_the_walls() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		var bw := _boardwalk(path)
		var arena: ArenaData = _field.arena
		var dressing := _field.get_node("Built/Dressing") as ArenaDressing
		var stands_back := arena.total_length_m() / 2.0 + dressing.stands_extent_m()
		for p: Array in bw.placements:
			var xf: Transform3D = p[1]
			var size: Vector3 = ArenaBoardwalk.SIZES[p[0]]
			var box := xf * AABB(Vector3(-size.x / 2.0, 0, -size.z / 2.0), size)
			var near_z := minf(absf(box.position.z), absf(box.end.z))
			assert_float(near_z).is_greater_equal(stands_back)
			assert_bool(signf(box.position.z) == signf(box.end.z)).is_true()
			assert_float(box.position.y).is_greater_equal(-0.001)


func test_props_face_the_field() -> void:
	var bw := _boardwalk(CAPSULE_7V7)
	for p: Array in bw.placements:
		var xf: Transform3D = p[1]
		# Models face +Z, so the front points at the field when it points toward Z = 0.
		assert_float(xf.basis.z.z * -signf(xf.origin.z)).is_greater(0.99)


func test_props_stay_clear_of_the_jumbotron() -> void:
	var bw := _boardwalk(CAPSULE_7V7)
	for p: Array in bw.placements:
		var xf: Transform3D = p[1]
		var size: Vector3 = ArenaBoardwalk.SIZES[p[0]]
		var box := xf * AABB(Vector3(-size.x / 2.0, 0, -size.z / 2.0), size)
		var inner_x := minf(absf(box.position.x), absf(box.end.x))
		assert_float(inner_x).is_greater_equal(bw._board_half_w)


func test_string_lights_are_one_multimesh_with_no_real_lights() -> void:
	var bw := _boardwalk(CAPSULE_7V7)
	var bulbs := bw.get_node("Bulbs") as MultiMeshInstance3D
	# Hot dog stand and ticket booth, at both ends.
	assert_int(bulbs.multimesh.instance_count).is_equal(ArenaBoardwalk.BULB_COUNT * 4)
	assert_int(bw.bulb_positions.size()).is_equal(bulbs.multimesh.instance_count)
	assert_array(bw.find_children("*", "Light3D", true, false)).is_empty()
	for pos in bw.bulb_positions:
		assert_float(pos.y).is_greater(0.0)


func test_boardwalk_adds_no_physics_nodes() -> void:
	var bw := _boardwalk(CAPSULE_7V7)
	assert_array(bw.find_children("*", "CollisionObject3D", true, false)).is_empty()
	assert_array(bw.find_children("*", "CollisionShape3D", true, false)).is_empty()


func test_decks_are_flush_with_the_top_tier_and_behind_the_stands() -> void:
	var bw := _boardwalk(CAPSULE_7V7)
	var dressing := _field.get_node("Built/Dressing") as ArenaDressing
	var arena: ArenaData = _field.arena
	var back := arena.total_length_m() / 2.0 + dressing.stands_extent_m()
	assert_int(bw.decks.size()).is_equal(4)
	for d: Array in bw.decks:
		var size: Vector3 = d[1]
		var c: Vector3 = d[0]
		assert_float(size.y).is_equal_approx(dressing.stands_height_m(), 0.001)
		assert_float(absf(c.z) - size.z / 2.0).is_greater_equal(back - 0.001)
