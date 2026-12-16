# Tests for scenes/match/arena_dressing.gd (issue #166): the arena art pass is
# visual only, scales with ArenaData and leaves the blockout walls alone.
extends GdUnitTestSuite

const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const STANDARD_11V11 := "res://data/arenas/standard_11v11.tres"
const MM := 0.001

var _field: Field


func before_test() -> void:
	_field = Field.new()


func after_test() -> void:
	if is_instance_valid(_field):
		_field.free()


func _build(path: String, dressed: bool = true) -> ArenaData:
	var arena: ArenaData = load(path)
	_field.arena = arena
	_field.dressing_enabled = dressed
	assert_bool(_field.build()).is_true()
	return arena


func _all(node: Node, out: Array[Node] = []) -> Array[Node]:
	for c in node.get_children():
		out.append(c)
		_all(c, out)
	return out


func test_dressing_is_added_by_default_and_can_be_switched_off() -> void:
	_build(CAPSULE_7V7)
	assert_object(_field.get_node_or_null("Built/Dressing")).is_not_null()
	_build(CAPSULE_7V7, false)
	assert_object(_field.get_node_or_null("Built/Dressing")).is_null()


func test_dressing_has_no_collision_of_any_kind() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		_build(path)
		for n in _all(_field.get_node("Built/Dressing")):
			assert_bool(n is CollisionObject3D or n is CollisionShape3D).is_false()


func test_walls_and_ground_are_identical_with_and_without_dressing() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		_build(path, false)
		var plain := _wall_signature()
		_build(path, true)
		assert_array(_wall_signature()).is_equal(plain)


func _wall_signature() -> Array:
	var sig: Array = []
	var ground: StaticBody3D = _field.get_node("Built/Ground")
	sig.append([ground.collision_layer, ((ground.get_child(0) as CollisionShape3D).shape as BoxShape3D).size])
	for wall in _field.get_node("Built/Walls").get_children():
		for seg in wall.get_children():
			var body := seg as StaticBody3D
			sig.append([body.name, body.position, body.collision_layer,
				((body.get_child(0) as CollisionShape3D).shape as BoxShape3D).size, body.get_meta(Field.WALL_MOVES_META)])
	return sig


func test_stands_sit_outside_the_walls_for_both_arenas() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		var arena := _build(path)
		var half_w := arena.total_width_m() / 2.0
		var half_l := arena.total_length_m() / 2.0
		var limit := Field.WALL_THICKNESS_M
		for tier in _field.get_node("Built/Dressing/Stands").get_children():
			var mi := tier as MeshInstance3D
			var size := (mi.mesh as BoxMesh).size
			var inner_x := absf(mi.position.x) - size.x / 2.0
			var inner_z := absf(mi.position.z) - size.z / 2.0
			# Side tiers start past the side walls, end tiers past the end walls.
			if mi.name.contains("Side"):
				assert_float(inner_x).is_greater_equal(half_w + limit - MM)
			else:
				assert_float(inner_z).is_greater_equal(half_l + limit - MM)


func test_dressing_scales_with_arena_size() -> void:
	_build(CAPSULE_7V7)
	var small: MultiMeshInstance3D = _field.get_node("Built/Dressing/Crowd")
	var small_count := small.multimesh.instance_count
	_build(STANDARD_11V11)
	var big: MultiMeshInstance3D = _field.get_node("Built/Dressing/Crowd")
	assert_int(big.multimesh.instance_count).is_greater(small_count)
	assert_int(small_count).is_greater(500)


func test_floodlight_towers_and_two_jumbotrons_exist() -> void:
	_build(CAPSULE_7V7)
	var d := _field.get_node("Built/Dressing")
	var towers := 0
	var lights := 0
	for n in _all(d):
		if n.name.begins_with("Tower_"):
			towers += 1
		if n is SpotLight3D:
			lights += 1
	assert_int(towers).is_equal(4)
	assert_int(lights).is_equal(4)
	assert_object(d.get_node_or_null("Jumbotron_Home/Screen")).is_not_null()
	assert_object(d.get_node_or_null("Jumbotron_Away/Screen")).is_not_null()


func test_murals_go_on_brick_walls_only() -> void:
	var arena: ArenaData = load(CAPSULE_7V7).duplicate()
	arena.wall_surfaces = PackedInt32Array([0, 2, 1, 2])
	# The chain-link sidelines invalidate the shipped hotspots (issue #516
	# validation); this fixture only cares about the dressing panels.
	arena.hotspots = []
	_field.arena = arena
	assert_bool(_field.build()).is_true()
	var panels := _field.get_node("Built/Dressing/WallPanels")
	# Concrete (brick) gets murals; padded and chain-link draw their own detail.
	var murals := panels.get_node_or_null("Panels_%d" % ArenaData.Wall.HOME_END)
	assert_object(murals).is_not_null()
	assert_int(murals.get_child_count()).is_greater(0)
	assert_object(panels.get_node_or_null("Panels_%d" % ArenaData.Wall.LEFT_SIDE)).is_null()
	assert_object(panels.get_node_or_null("Panels_%d" % ArenaData.Wall.AWAY_END)).is_null()
	assert_object(panels.get_node_or_null("Panels_%d" % ArenaData.Wall.RIGHT_SIDE)).is_null()
	# Neon trim on every solid wall, none on chain-link.
	assert_object(panels.get_node_or_null("Trim_%d" % ArenaData.Wall.LEFT_SIDE)).is_not_null()
	assert_object(panels.get_node_or_null("Trim_%d" % ArenaData.Wall.AWAY_END)).is_null()


func test_murals_stay_inside_the_wall_and_off_the_corners() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		var arena := _build(path)
		var half := Vector2(arena.total_width_m(), arena.total_length_m()) / 2.0
		var look := ArenaLook.default_look()
		var count := 0
		for n in _all(_field.get_node("Built/Dressing/WallPanels")):
			if not n.is_in_group(&"wall_murals"):
				continue
			count += 1
			var mural := n as MeshInstance3D
			var size := (mural.mesh as QuadMesh).size
			var p := mural.position
			assert_float(p.y - size.y / 2.0).is_greater_equal(0.0)
			assert_float(p.y + size.y / 2.0).is_less_equal(arena.wall_height_m)
			# Along the wall, clear of the corner gap.
			var along := absf(p.x) if absf(absf(p.z) - half.y) < 0.1 else absf(p.z)
			var half_len := half.x if absf(absf(p.z) - half.y) < 0.1 else half.y
			assert_float(along + size.x / 2.0).is_less_equal(half_len - look.mural_corner_gap_m + MM)
		assert_int(count).is_greater(0)


func test_floodlights_use_the_look_and_carry_a_flare() -> void:
	_build(CAPSULE_7V7)
	var look := ArenaLook.default_look()
	var flares := 0
	for n in _all(_field.get_node("Built/Dressing")):
		if n is SpotLight3D:
			assert_float((n as SpotLight3D).light_energy).is_equal_approx(look.floodlight_energy, MM)
		if n.name == &"Flare" and n is MeshInstance3D:
			flares += 1
			assert_bool((n as MeshInstance3D).material_override is ShaderMaterial).is_true()
	assert_int(flares).is_equal(4)


func test_draw_call_budget() -> void:
	_build(CAPSULE_7V7)
	var meshes := 0
	for n in _all(_field.get_node("Built/Dressing")):
		if n is MeshInstance3D or n is MultiMeshInstance3D:
			meshes += 1
	# Steam Deck budget guard: the dressing must stay a few dozen draws.
	assert_int(meshes).is_less(90)


# ---- jumbotron model (issue #218) ---------------------------------------------

## Issue #218 budget per board; the baked model is 5,800.
const BOARD_MAX_TRIS := 6000


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		n += idx.size() / 3 if not idx.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func test_jumbotrons_use_the_scoreboard_model_within_budget() -> void:
	_build(CAPSULE_7V7)
	for side in ["Home", "Away"]:
		var model := _field.get_node("Built/Dressing/Jumbotron_%s/Model" % side)
		assert_str(model.scene_file_path).is_equal("res://assets/arenas/jumbotron.glb")
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		assert_int(meshes.size()).is_equal(1)
		var mi := meshes[0] as MeshInstance3D
		assert_bool(mi.mesh is BoxMesh).is_false()
		assert_int(_tris(mi.mesh)).is_less_equal(BOARD_MAX_TRIS)
		var box := mi.get_aabb()
		assert_float(box.size.x).is_equal_approx(ArenaDressing.BOARD_MODEL_WIDTH_M, 0.05)
		assert_float(box.position.y).is_equal_approx(0.0, 0.01)


func test_jumbotrons_add_no_physics() -> void:
	_build(STANDARD_11V11)
	for side in ["Home", "Away"]:
		var board := _field.get_node("Built/Dressing/Jumbotron_%s" % side)
		assert_array(board.find_children("*", "CollisionObject3D", true, false)).is_empty()
		assert_array(board.find_children("*", "CollisionShape3D", true, false)).is_empty()


func test_jumbotrons_stand_behind_the_ends_and_face_the_field() -> void:
	var arena := _build(CAPSULE_7V7)
	var d := _field.get_node("Built/Dressing") as ArenaDressing
	var half_len := arena.total_length_m() / 2.0
	for side in ["Home", "Away"]:
		var board := d.get_node("Jumbotron_%s" % side) as Node3D
		var screen := board.get_node("Screen") as Node3D
		# Behind the end wall, on top of the stands, never inside the play area.
		assert_float(absf(board.position.z)).is_greater(half_len + Field.WALL_THICKNESS_M)
		assert_float(board.position.y).is_equal_approx(d.stands_height_m(), MM)
		# The screen's front (+Z of the quad) points back toward midfield.
		var facing := (board.transform.basis * screen.transform.basis * Vector3.BACK).normalized()
		assert_float(facing.z * signf(board.position.z)).is_less(-0.99)


func test_jumbotrons_shrink_on_a_narrow_arena_and_still_face_the_field() -> void:
	var arena: ArenaData = load(CAPSULE_7V7).duplicate()
	arena.field_width_yd = 15.0
	arena.props = []  # the capsule's cones stand on the wide apron
	_field.arena = arena
	assert_bool(_field.build()).is_true()
	var d := _field.get_node("Built/Dressing")
	for side in ["Home", "Away"]:
		var board := d.get_node("Jumbotron_%s" % side) as Node3D
		assert_float(board.scale.x).is_less(1.0)
		var screen := board.get_node("Screen") as Node3D
		var facing := (board.transform.basis * screen.transform.basis * Vector3.BACK).normalized()
		assert_float(facing.z * signf(board.position.z)).is_less(-0.99)
