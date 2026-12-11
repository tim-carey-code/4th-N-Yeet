# Tests for scenes/match/arena_skyline.gd (issue #455): the dusk city backdrop is
# visual only, sits beyond the stands, scales with ArenaData and the match's
# Environment shows a sky instead of a flat colour.
extends GdUnitTestSuite

const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const STANDARD_11V11 := "res://data/arenas/standard_11v11.tres"
const MATCH_SCENE := "res://scenes/match/match.tscn"


func _make(path: String) -> ArenaSkyline:
	var s := ArenaSkyline.create(load(path))
	auto_free(s)
	return s


func _all(node: Node, out: Array[Node] = []) -> Array[Node]:
	for c in node.get_children():
		out.append(c)
		_all(c, out)
	return out


func test_backdrop_is_visual_only() -> void:
	var s := _make(CAPSULE_7V7)
	for n in _all(s):
		assert_bool(n is CollisionObject3D or n is CollisionShape3D or n is Light3D).is_false()


func test_buildings_stand_beyond_the_stands() -> void:
	for path in [CAPSULE_7V7, STANDARD_11V11]:
		var arena: ArenaData = load(path)
		var s := _make(path)
		var half := maxf(arena.total_width_m(), arena.total_length_m()) / 2.0
		assert_float(s.ring_inner_radius_m).is_greater(half + 100.0)
		assert_int(s.building_transforms.size()).is_greater(40)
		for t in s.building_transforms:
			var flat := Vector2(t.origin.x, t.origin.z).length()
			assert_float(flat).is_greater_equal(s.ring_inner_radius_m - 0.01)


func test_buildings_are_drawn_in_one_multimesh() -> void:
	var s := _make(CAPSULE_7V7)
	var mm := s.get_node("Buildings") as MultiMeshInstance3D
	assert_int(mm.multimesh.instance_count).is_equal(s.building_transforms.size())


func test_sea_side_is_left_open_for_the_pier() -> void:
	var s := _make(CAPSULE_7V7)
	var sea := deg_to_rad(ArenaSkyline.SEA_ANGLE_DEG)
	for t in s.building_transforms:
		var a := atan2(t.origin.z, t.origin.x)
		assert_float(absf(angle_difference(a, sea))).is_greater(deg_to_rad(ArenaSkyline.SEA_HALF_WIDTH_DEG) * 0.8)
	assert_object(s.get_node_or_null("FerrisWheel")).is_not_null()
	assert_object(s.get_node_or_null("PierLights")).is_not_null()


func test_invalid_arena_builds_nothing() -> void:
	var s := ArenaSkyline.create(null)
	auto_free(s)
	assert_int(s.get_child_count()).is_equal(0)


func test_field_adds_the_backdrop_with_the_dressing_only() -> void:
	var field := Field.new()
	auto_free(field)
	field.arena = load(CAPSULE_7V7)
	assert_bool(field.build()).is_true()
	assert_object(field.get_node_or_null("Built/Skyline")).is_not_null()
	field.dressing_enabled = false
	assert_bool(field.build()).is_true()
	assert_object(field.get_node_or_null("Built/Skyline")).is_null()


func test_match_environment_uses_the_dusk_sky() -> void:
	var m := (load(MATCH_SCENE) as PackedScene).instantiate()
	auto_free(m)
	var env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	assert_int(env.background_mode).is_equal(Environment.BG_SKY)
	assert_object(env.sky.sky_material).is_not_null()
	assert_bool(env.fog_enabled).is_true()
	assert_float(env.fog_sky_affect).is_equal(0.0)
