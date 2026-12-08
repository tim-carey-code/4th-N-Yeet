# Tests for the shipping container prop (issue #220): the model fits its budget
# and size, and the containers ArenaDressing places sit behind the side stands,
# outside the walls, with no physics.
extends GdUnitTestSuite

const MODEL := "res://assets/arenas/shipping_container.glb"
const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const STANDARD_11V11 := "res://data/arenas/standard_11v11.tres"
## Issue #220 budget.
const MAX_TRIS := 3000
const MAX_TEXTURE_PX := 1024

var _field: Field


func before_test() -> void:
	_field = Field.new()


func after_test() -> void:
	if is_instance_valid(_field):
		_field.free()


func _model_mesh() -> Mesh:
	var inst: Node = auto_free((load(MODEL) as PackedScene).instantiate())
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


func _containers(path: String) -> MultiMeshInstance3D:
	_field.arena = load(path)
	assert_bool(_field.build()).is_true()
	return _field.get_node("Built/Dressing/Containers") as MultiMeshInstance3D


func test_model_fits_the_triangle_budget() -> void:
	assert_int(_tris(_model_mesh())).is_less_equal(MAX_TRIS)


func test_model_is_container_sized_with_origin_at_the_bottom() -> void:
	var box := _model_mesh().get_aabb()
	assert_vector(box.size).is_equal_approx(ArenaDressing.CONTAINER_SIZE, Vector3.ONE * 0.05)
	assert_float(box.position.y).is_equal_approx(0.0, 0.02)
	assert_float(box.get_center().x).is_equal_approx(0.0, 0.05)
	assert_float(box.get_center().z).is_equal_approx(0.0, 0.05)


func test_model_textures_are_at_most_1024_px() -> void:
	var mat := _model_mesh().surface_get_material(0) as BaseMaterial3D
	assert_object(mat).is_not_null()
	assert_object(mat.albedo_texture).is_not_null()
	for tex: Texture2D in [mat.albedo_texture, mat.normal_texture, mat.roughness_texture, mat.metallic_texture]:
		if tex != null:
			assert_int(tex.get_width()).is_less_equal(MAX_TEXTURE_PX)
			assert_int(tex.get_height()).is_less_equal(MAX_TEXTURE_PX)


func test_model_has_no_physics() -> void:
	var inst: Node = auto_free((load(MODEL) as PackedScene).instantiate())
	assert_array(inst.find_children("*", "CollisionObject3D", true, false)).is_empty()
	assert_array(inst.find_children("*", "CollisionShape3D", true, false)).is_empty()


func test_containers_are_placed_with_the_model_and_capped() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		var node := _containers(path)
		assert_object(node).is_not_null()
		var count := node.multimesh.instance_count
		assert_int(count).is_greater(0)
		assert_int(count).is_less_equal(ArenaDressing.CONTAINER_MAX)
		assert_int(_tris(node.multimesh.mesh)).is_less_equal(MAX_TRIS)


func test_containers_sit_behind_the_side_stands() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		var node := _containers(path)
		var arena: ArenaData = _field.arena
		var dressing := _field.get_node("Built/Dressing") as ArenaDressing
		var stands_back := arena.total_width_m() / 2.0 + dressing.stands_extent_m()
		var half_l := arena.total_length_m() / 2.0
		var model_box := AABB(Vector3(-ArenaDressing.CONTAINER_SIZE.x / 2.0, 0, -ArenaDressing.CONTAINER_SIZE.z / 2.0),
			ArenaDressing.CONTAINER_SIZE)
		assert_int(dressing.container_transforms.size()).is_equal(node.multimesh.instance_count)
		for xf in dressing.container_transforms:
			var box: AABB = xf * model_box
			# Nearest face is past the back of the stands (so well outside the walls).
			var inner_x := minf(absf(box.position.x), absf(box.end.x))
			assert_float(inner_x).is_greater(stands_back)
			assert_bool(signf(box.position.x) == signf(box.end.x)).is_true()
			assert_float(box.position.y).is_greater_equal(-0.001)
			# They stay along the sides, never wrapping past the end walls.
			assert_float(absf(box.get_center().z)).is_less(half_l)


func test_containers_add_no_physics_nodes() -> void:
	var node := _containers(CAPSULE_7V7)
	assert_array(node.find_children("*", "CollisionObject3D", true, false)).is_empty()
	assert_array(node.find_children("*", "CollisionShape3D", true, false)).is_empty()
	assert_int(node.get_child_count()).is_equal(0)
