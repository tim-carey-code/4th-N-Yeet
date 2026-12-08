# Tests for the crowd spectator mesh (issue #219): the placeholder crowd boxes in
# scenes/match/arena_dressing.gd are replaced by assets/arenas/crowd_spectator.glb,
# still drawn from one MultiMesh, inside the triangle budget, with no physics.
extends GdUnitTestSuite

const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const STANDARD_11V11 := "res://data/arenas/standard_11v11.tres"
## Issue #219 budget: the mesh is drawn hundreds of times in one MultiMesh.
const MAX_TRIS := 600

var _field: Field


func before_test() -> void:
	_field = Field.new()


func after_test() -> void:
	if is_instance_valid(_field):
		_field.free()


func _crowd(path: String) -> MultiMeshInstance3D:
	_field.arena = load(path)
	_field.dressing_enabled = true
	assert_bool(_field.build()).is_true()
	return _field.get_node("Built/Dressing/Crowd") as MultiMeshInstance3D


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		n += idx.size() / 3 if not idx.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func test_spectator_mesh_loads_and_fits_the_budget() -> void:
	var mesh := ArenaDressing.crowd_mesh()
	assert_object(mesh).is_not_null()
	assert_int(mesh.get_surface_count()).is_equal(1)
	assert_int(_tris(mesh)).is_less_equal(MAX_TRIS)
	assert_int(_tris(mesh)).is_greater(100)


func test_spectator_stands_on_its_origin_at_fan_height() -> void:
	var box := ArenaDressing.crowd_mesh().get_aabb()
	assert_float(box.position.y).is_equal_approx(0.0, 0.01)
	assert_float(box.size.y).is_equal_approx(1.8, 0.05)
	assert_float(box.get_center().x).is_equal_approx(0.0, 0.05)
	assert_float(box.get_center().z).is_equal_approx(0.0, 0.05)


func test_spectator_has_baked_colours_and_a_hoodie_mask() -> void:
	var mesh := ArenaDressing.crowd_mesh()
	assert_int(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR).is_not_equal(0)
	var cols: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var masked := 0
	for c in cols:
		if c.a > 0.5:
			masked += 1
	# Some of the figure (the hoodie) recolours, the rest (skin, jeans, shoes) does not.
	assert_int(masked).is_greater(cols.size() / 10)
	assert_int(masked).is_less(cols.size() * 9 / 10)


func test_spectator_mesh_has_no_textures() -> void:
	var mat := ArenaDressing.crowd_mesh().surface_get_material(0)
	if mat is BaseMaterial3D:
		assert_object((mat as BaseMaterial3D).albedo_texture).is_null()


func test_crowd_is_one_multimesh_of_the_spectator() -> void:
	var crowd := _crowd(CAPSULE_7V7)
	var dressing := _field.get_node("Built/Dressing")
	assert_int(dressing.find_children("*", "MultiMeshInstance3D", true, false).filter(
		func(n: Node) -> bool: return n.name == "Crowd").size()).is_equal(1)
	assert_bool(crowd.multimesh.mesh is BoxMesh).is_false()
	assert_int(_tris(crowd.multimesh.mesh)).is_less_equal(MAX_TRIS)
	assert_bool(crowd.multimesh.use_custom_data).is_true()
	assert_bool(crowd.material_override is ShaderMaterial).is_true()
	assert_int(crowd.multimesh.instance_count).is_greater(500)


func test_crowd_adds_no_physics() -> void:
	var crowd := _crowd(STANDARD_11V11)
	assert_array(crowd.find_children("*", "CollisionObject3D", true, false)).is_empty()
	assert_array(crowd.find_children("*", "CollisionShape3D", true, false)).is_empty()
	assert_int(crowd.get_child_count()).is_equal(0)


func test_fans_stand_on_the_tiers_and_face_the_field() -> void:
	var crowd := _crowd(CAPSULE_7V7)
	var dressing := crowd.get_parent() as ArenaDressing
	assert_int(dressing.crowd_transforms.size()).is_equal(crowd.multimesh.instance_count)
	for xf in dressing.crowd_transforms:
		# Feet on a tier top (tiers rise in whole steps from the ground).
		assert_float(xf.origin.y).is_greater(0.0)
		# The mesh faces +Z; that direction must point back toward the field.
		var facing := (xf.basis * Vector3.BACK).normalized()
		var to_field := Vector3(-xf.origin.x, 0, -xf.origin.z).normalized()
		assert_float(facing.dot(to_field)).is_greater(0.0)
