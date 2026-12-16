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


func test_no_stadium_pieces_remain() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		_build(path)
		var d := _field.get_node("Built/Dressing")
		assert_object(d.get_node_or_null("Stands")).is_null()
		assert_object(d.get_node_or_null("Jumbotron_Home")).is_null()
		assert_object(d.get_node_or_null("Jumbotron_Away")).is_null()
		for n in _all(d):
			assert_bool(n.name.begins_with("Tier")).is_false()


func test_street_sits_outside_the_walls_for_both_arenas() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		var arena := _build(path)
		var half_w := arena.total_width_m() / 2.0
		var half_l := arena.total_length_m() / 2.0
		var street := _field.get_node("Built/Dressing/Street") as ArenaStreet
		assert_object(street).is_not_null()
		for key in ["FacadeSide-1", "FacadeSide+1"]:
			assert_float(absf((street.props[key] as Vector3).x)).is_greater(half_w + Field.WALL_THICKNESS_M)
		for hoop in ["Hoop-1", "Hoop+1"]:
			var pos: Vector3 = street.props[hoop]
			assert_float(absf(pos.z)).is_greater(half_l + Field.WALL_THICKNESS_M)


func test_street_has_the_playground_props() -> void:
	_build(CAPSULE_7V7)
	var street := _field.get_node("Built/Dressing/Street") as ArenaStreet
	for key in ["Hoop-1", "Hoop+1", "Dumpster", "FireBarrel"]:
		assert_bool(street.props.has(key)).is_true()
	assert_int(street.get_node("Playground").get_child_count()).is_equal(4)
	assert_object(street.get_node_or_null("CageFence/Posts")).is_not_null()
	assert_object(street.get_node_or_null("Ground/Asphalt")).is_not_null()


func test_onlookers_are_a_handful_not_a_stadium() -> void:
	_build(CAPSULE_7V7)
	var small := (_field.get_node("Built/Dressing/Crowd") as MultiMeshInstance3D).multimesh.instance_count
	_build(STANDARD_11V11)
	var big := (_field.get_node("Built/Dressing/Crowd") as MultiMeshInstance3D).multimesh.instance_count
	assert_int(small).is_between(10, 80)
	assert_int(big).is_between(10, 120)
	assert_int(big).is_greater_equal(small)


func test_light_masts_exist_with_a_spotlight_each() -> void:
	_build(CAPSULE_7V7)
	var d := _field.get_node("Built/Dressing")
	var masts := 0
	var lights := 0
	for n in _all(d):
		if n.name.begins_with("Tower_"):
			masts += 1
			assert_object(n.get_node_or_null("Model/Pole")).is_not_null()
		if n is SpotLight3D:
			lights += 1
	assert_int(masts).is_equal(4)
	assert_int(lights).is_equal(4)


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
