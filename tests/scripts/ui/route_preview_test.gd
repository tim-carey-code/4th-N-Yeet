# Tests for scripts/ui/route_preview.gd and route_preview_tuning.gd (issue #276):
# the pure path geometry and what the node draws, hides and rebuilds.
extends GdUnitTestSuite

const SETUP := preload("res://data/match/capsule_match.tres")
const LOS_YD := 40.0
const NEAR := 0.001

var _tuning: RoutePreviewTuning = preload("res://data/ui/route_preview_tuning.tres")


func _drawn_kinds() -> Array:
	return [PlayAssignment.Kind.ROUTE, PlayAssignment.Kind.CARRY, PlayAssignment.Kind.QB_DROP]


func _preview() -> RoutePreview:
	var node := auto_free(RoutePreview.new()) as RoutePreview
	add_child(node)
	return node


func _paths(play: Play, dir := 1) -> Array[RoutePreview.RoutePath]:
	return RoutePreview.build_paths(play, LOS_YD, dir, SETUP.arena, _tuning.height_m)


func test_the_tuning_is_valid_and_rejects_bad_values() -> void:
	assert_array(_tuning.validate()).is_empty()
	for key: String in ["height_m", "line_width_m", "arrow_length_m", "arrow_width_m"]:
		var bad := _tuning.duplicate() as RoutePreviewTuning
		bad.set(key, 0.0)
		assert_array(bad.validate()).is_not_empty()


func test_there_is_one_path_per_moving_assignment_and_none_for_blocks() -> void:
	assert_array(SETUP.offense_playbook).is_not_empty()
	for play: Play in SETUP.offense_playbook:
		var expected: Array[StringName] = []
		for a: PlayAssignment in play.assignments:
			if a.kind in _drawn_kinds() and not a.waypoints_yd.is_empty():
				expected.append(a.role)
		var drawn: Array[StringName] = []
		for path in _paths(play):
			drawn.append(path.role)
			assert_int(play.assignment_for(path.role).kind).is_not_equal(PlayAssignment.Kind.BLOCK)
		drawn.sort()
		expected.sort()
		assert_array(drawn).is_equal(expected)


func test_the_first_read_is_primary_and_a_carrier_is_the_run_path() -> void:
	var saw_primary := false
	var saw_run := false
	for play: Play in SETUP.offense_playbook:
		for path in _paths(play):
			var kind := play.assignment_for(path.role).kind
			if kind == PlayAssignment.Kind.CARRY:
				assert_int(path.rank).is_equal(RoutePreview.Rank.RUN)
				saw_run = true
			elif not play.read_order.is_empty() and path.role == play.read_order[0]:
				assert_int(path.rank).is_equal(RoutePreview.Rank.PRIMARY)
				saw_primary = true
			else:
				assert_int(path.rank).is_equal(RoutePreview.Rank.SECONDARY)
	assert_bool(saw_primary).is_true()
	assert_bool(saw_run).is_true()


func test_a_path_starts_at_the_players_spot_flat_above_the_turf() -> void:
	for play: Play in SETUP.offense_playbook:
		for dir in [1, -1]:
			for path in _paths(play, dir):
				var slot := play.formation.slot_for(path.role)
				var want := LiveBallPort.yd_to_world(
						Formation.to_field(slot.offset_yd, LOS_YD, dir, 0.0), SETUP.arena)
				assert_float(path.points[0].x).is_equal_approx(want.x, NEAR)
				assert_float(path.points[0].z).is_equal_approx(want.z, NEAR)
				assert_int(path.points.size()).is_greater(1)
				for p in path.points:
					assert_float(p.y).is_equal_approx(_tuning.height_m, NEAR)


func test_a_flipped_play_draws_mirrored_arrows() -> void:
	for play: Play in SETUP.offense_playbook:
		var original := _paths(play)
		var flipped := _paths(play.flipped())
		assert_int(flipped.size()).is_equal(original.size())
		for i in original.size():
			assert_int(flipped[i].points.size()).is_equal(original[i].points.size())
			for j in original[i].points.size():
				assert_float(flipped[i].points[j].x).is_equal_approx(-original[i].points[j].x, NEAR)
				assert_float(flipped[i].points[j].z).is_equal_approx(original[i].points[j].z, NEAR)


func test_the_node_builds_geometry_and_hides_when_told() -> void:
	var node := _preview()
	var play: Play = SETUP.offense_playbook[0]
	assert_bool(node.is_showing()).is_false()
	node.sync(play, LOS_YD, 1, SETUP.arena, true)
	assert_bool(node.is_showing()).is_true()
	assert_int(node.vertex_count()).is_greater(0)
	node.sync(play, LOS_YD, 1, SETUP.arena, false)
	assert_bool(node.visible).is_false()
	assert_bool(node.is_showing()).is_false()
	assert_int(node.vertex_count()).is_equal(0)
	assert_array(node.paths).is_empty()


func test_it_draws_nothing_without_a_play_an_arena_or_for_a_defensive_play() -> void:
	var node := _preview()
	node.sync(null, LOS_YD, 1, SETUP.arena, true)
	assert_bool(node.is_showing()).is_false()
	node.sync(SETUP.offense_playbook[0], LOS_YD, 1, null, true)
	assert_bool(node.is_showing()).is_false()
	node.sync(SETUP.defense_playbook[0], LOS_YD, 1, SETUP.arena, true)
	assert_bool(node.is_showing()).is_false()
	assert_int(node.vertex_count()).is_equal(0)


func test_it_rebuilds_only_when_the_play_or_the_spot_changes() -> void:
	var node := _preview()
	var play: Play = SETUP.offense_playbook[0]
	node.sync(play, LOS_YD, 1, SETUP.arena, true)
	var mesh := (node.find_child("Arrows", true, false) as MeshInstance3D).mesh
	node.sync(play, LOS_YD, 1, SETUP.arena, true)
	assert_object((node.find_child("Arrows", true, false) as MeshInstance3D).mesh).is_same(mesh)
	node.sync(play.flipped(), LOS_YD, 1, SETUP.arena, true)
	var flipped_mesh := (node.find_child("Arrows", true, false) as MeshInstance3D).mesh
	assert_object(flipped_mesh).is_not_same(mesh)
	node.sync(play.flipped(), LOS_YD + 10.0, 1, SETUP.arena, true)
	assert_object((node.find_child("Arrows", true, false) as MeshInstance3D).mesh).is_not_same(flipped_mesh)


func test_it_is_only_meshes_with_no_physics_nodes() -> void:
	var node := _preview()
	node.sync(SETUP.offense_playbook[0], LOS_YD, 1, SETUP.arena, true)
	assert_array(node.find_children("*", "CollisionObject3D", true, false)).is_empty()
	assert_array(node.find_children("*", "CollisionShape3D", true, false)).is_empty()
