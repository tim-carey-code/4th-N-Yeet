# Tests for the floodlight tower model (issue #217): the placeholder pole and
# lamp boxes in ArenaDressing._build_towers() are replaced by
# assets/arenas/floodlight_tower.glb, inside the Steam Deck budget, with the
# spotlights kept and no physics added.
extends GdUnitTestSuite

const TOWER_GLB := "res://assets/arenas/floodlight_tower.glb"
const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
## Budget from issue #217.
const MAX_TRIS := 5000
const MAX_TEXTURE_PX := 1024

var _field: Field


func before_test() -> void:
	_field = Field.new()
	_field.arena = load(CAPSULE_7V7)
	assert_bool(_field.build()).is_true()


func after_test() -> void:
	if is_instance_valid(_field):
		_field.free()


func _towers() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in _field.get_node("Built/Dressing").get_children():
		if n.name.begins_with("Tower_"):
			out.append(n as Node3D)
	return out


func _model_mesh() -> MeshInstance3D:
	var model: Node = auto_free((load(TOWER_GLB) as PackedScene).instantiate())
	var found := model.find_children("*", "MeshInstance3D", true, false)
	assert_int(found.size()).is_equal(1)
	return found[0] as MeshInstance3D


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		n += idx.size() / 3 if not idx.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func test_tower_model_fits_the_triangle_budget() -> void:
	var mi := _model_mesh()
	assert_int(_tris(mi.mesh)).is_greater(1000)
	assert_int(_tris(mi.mesh)).is_less_equal(MAX_TRIS)


func test_tower_textures_are_at_most_1024_px() -> void:
	var mi := _model_mesh()
	var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
	assert_object(mat).is_not_null()
	assert_object(mat.albedo_texture).is_not_null()
	for tex: Texture2D in [mat.albedo_texture, mat.metallic_texture, mat.roughness_texture, mat.normal_texture]:
		if tex != null:
			assert_int(maxi(tex.get_width(), tex.get_height())).is_less_equal(MAX_TEXTURE_PX)


func test_tower_model_stands_on_its_origin_at_full_height() -> void:
	var box := _model_mesh().get_aabb()
	assert_float(box.position.y).is_equal_approx(0.0, 0.01)
	assert_float(box.size.y).is_equal_approx(ArenaDressing.TOWER_HEIGHT_M, 0.05)
	# Base centred on the origin in X and Z.
	assert_float(box.get_center().x).is_equal_approx(0.0, 0.05)
	assert_float(box.get_center().z).is_equal_approx(0.0, 0.05)
	# The lamp bank sits inside the model's height.
	assert_float(ArenaDressing.LAMP_BANK_Y_M).is_between(box.size.y * 0.75, box.size.y)


func test_every_tower_uses_the_model_and_keeps_its_spotlight() -> void:
	var towers := _towers()
	assert_int(towers.size()).is_equal(4)
	for tower in towers:
		var model := tower.get_node_or_null("Model")
		assert_object(model).is_not_null()
		assert_str(model.scene_file_path).is_equal(TOWER_GLB)
		var light := tower.get_node_or_null("Head/Light") as SpotLight3D
		assert_object(light).is_not_null()
		assert_bool(light.shadow_enabled).is_false()
		# The old placeholder boxes are gone.
		assert_object(tower.get_node_or_null("Pole")).is_null()
		assert_object(tower.get_node_or_null("Lamps")).is_null()
		for mi in tower.find_children("*", "MeshInstance3D", true, false):
			assert_bool((mi as MeshInstance3D).mesh is BoxMesh).is_false()


func test_lights_still_aim_down_at_midfield() -> void:
	for tower in _towers():
		var head := tower.get_node("Head") as Node3D
		var light := head.get_node("Light") as SpotLight3D
		# The field is not in the scene tree, so chain the local transforms.
		var xf := tower.transform * head.transform * light.transform
		var beam := -xf.basis.z.normalized()
		var to_center := (Vector3.ZERO - xf.origin).normalized()
		assert_float(beam.dot(to_center)).is_greater(0.99)


func test_towers_add_no_physics() -> void:
	for tower in _towers():
		for n in tower.find_children("*", "", true, false):
			assert_bool(n is CollisionObject3D or n is CollisionShape3D or n is CollisionPolygon3D).is_false()
