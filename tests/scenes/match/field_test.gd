# Tests for scenes/match/field.gd: the blockout field built from ArenaData.
extends GdUnitTestSuite

const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
const STANDARD_11V11 := "res://data/arenas/standard_11v11.tres"
const MM := 0.001

var _field: Field


func before_test() -> void:
	_field = Field.new()


func after_test() -> void:
	if is_instance_valid(_field):
		if _field.is_inside_tree():
			_field.get_parent().remove_child(_field)
		_field.free()


func _build(arena_path: String) -> ArenaData:
	var arena: ArenaData = load(arena_path)
	_field.arena = arena
	assert_bool(_field.build()).is_true()
	return arena


## The capsule with fixed first-down lines on an 80 yd field: the system decision
## 0011 gave the capsule before #278, still supported by ArenaData.
func _build_fixed_line_arena() -> ArenaData:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.field_length_yd = 80.0
	arena.first_down_distance_yd = 0.0
	arena.first_down_lines_yd = PackedFloat32Array([20.0, 40.0, 60.0])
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
	# GDD 04: 50 + 2 x 8 yd long, 32 + 2 x 1 yd wide.
	assert_float(size.z).is_equal_approx(60.350, MM)
	assert_float(size.x).is_equal_approx(31.090, MM)


func test_walls_enclose_the_play_area_at_data_height() -> void:
	var arena := _build(CAPSULE_7V7)
	var half_w := arena.total_width_m() / 2.0
	var half_l := arena.total_length_m() / 2.0
	var t := Field.WALL_THICKNESS_M
	var home: Node3D = _field.get_node("Built/Walls/HomeEnd/Middle")
	var right: Node3D = _field.get_node("Built/Walls/RightSide/Middle")
	# Inner faces sit exactly on the edge of the play area.
	assert_float(home.position.z + t / 2.0).is_equal_approx(-half_l, MM)
	assert_float(right.position.x + t / 2.0).is_equal_approx(-half_w, MM)
	assert_float((_field.get_node("Built/Walls/AwayEnd/Middle") as Node3D).position.z - t / 2.0).is_equal_approx(half_l, MM)
	assert_float((_field.get_node("Built/Walls/LeftSide/Middle") as Node3D).position.x - t / 2.0).is_equal_approx(half_w, MM)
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


func test_one_first_down_marker_hidden_until_set() -> void:
	var arena := _build_fixed_line_arena()
	assert_array(Array(_field.painted_first_down_yards())).is_equal([20.0, 40.0, 60.0])
	assert_int(_lines_in_group(_field, &"first_down_lines").size()).is_equal(1)
	assert_bool(_field.first_down_marker.visible).is_false()
	_field.set_active_first_down_yd(40.0)
	assert_bool(_field.first_down_marker.visible).is_true()
	assert_float(_field.first_down_marker.position.z).is_equal_approx(
		-arena.field_length_m() / 2.0 + ArenaData.yd_to_m(40.0), MM)
	assert_float(_field.first_down_marker.position.y).is_greater(0.0)
	_field.set_active_first_down_yd(60.0)
	assert_float(_field.first_down_marker.position.z).is_equal_approx(
		-arena.field_length_m() / 2.0 + ArenaData.yd_to_m(60.0), MM)
	assert_int(_lines_in_group(_field, &"first_down_lines").size()).is_equal(1)


func test_capsule_paints_no_fixed_lines_and_keeps_one_marker() -> void:
	# #278: 15 yd to gain from the line of scrimmage, so nothing fixed to paint.
	_build(CAPSULE_7V7)
	assert_array(Array(_field.painted_first_down_yards())).is_empty()
	assert_int(_lines_in_group(_field, &"first_down_lines").size()).is_equal(1)
	assert_bool(_field.first_down_marker.visible).is_false()
	_field.set_active_first_down_yd(25.0)
	assert_bool(_field.first_down_marker.visible).is_true()


func test_first_down_marker_hides_at_goal_to_go() -> void:
	var arena := _build(CAPSULE_7V7)
	_field.set_active_first_down_yd(40.0)
	_field.set_active_first_down_yd(arena.field_length_yd)
	assert_bool(_field.first_down_marker.visible).is_false()
	_field.set_active_first_down_yd(40.0)
	_field.set_active_first_down_yd(-1.0)
	assert_bool(_field.first_down_marker.visible).is_false()


func test_11v11_has_no_fixed_lines_only_yard_lines() -> void:
	var arena := _build(STANDARD_11V11)
	# Decision 0011: 10 to go from the line of scrimmage, so nothing fixed to paint.
	assert_bool(arena.uses_fixed_lines()).is_false()
	assert_array(Array(_field.painted_first_down_yards())).is_empty()
	assert_int(_lines_in_group(_field, &"first_down_lines").size()).is_equal(1)
	assert_array(Array(_field.yard_marker_yards())).is_equal([10.0, 20.0, 30.0, 40.0, 50.0, 60.0, 70.0, 80.0, 90.0])


func test_capsule_white_yard_lines_stay_under_first_down_lines() -> void:
	var arena := _build(CAPSULE_7V7)
	assert_array(Array(_field.yard_marker_yards())).is_equal([10.0, 20.0, 30.0, 40.0])
	var markers := _lines_in_group(_field, &"yard_markers")
	assert_int(markers.size()).is_equal(4)
	for node: Node3D in markers:
		var yards: float = node.get_meta(&"yards_from_home_goal")
		assert_float(node.position.z).is_equal_approx(-arena.field_length_m() / 2.0 + ArenaData.yd_to_m(yards), MM)


func _lines_in_group(root: Node, group: StringName) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node in root.get_node("Built/Lines").get_children():
		if node.is_in_group(group):
			out.append(node as Node3D)
	return out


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
	# The chain-link sidelines invalidate the shipped hotspots (issue #516
	# validation); this fixture only cares about the surface rules.
	arena.hotspots = []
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


# Span of a segment along its wall axis, and the coordinate of its inner face.
func _span(seg: Node3D, along_x: bool) -> Vector2:
	var half := _box(seg) / 2.0
	var c := seg.position
	return Vector2(c.x - half.x, c.x + half.x) if along_x else Vector2(c.z - half.z, c.z + half.z)


func test_every_segment_has_the_right_span_and_inner_face() -> void:
	var arena := _build(CAPSULE_7V7)
	var hw := arena.total_width_m() / 2.0
	var hl := arena.total_length_m() / 2.0
	var c := arena.corner_no_wall_moves_m
	var t := Field.WALL_THICKNESS_M
	# End walls run along X; corners also cover the wall thickness outward.
	for wall: String in ["HomeEnd", "AwayEnd"]:
		var sign := -1.0 if wall == "HomeEnd" else 1.0
		var spans := {
			"CornerA": Vector2(-hw - t, -hw + c),
			"Middle": Vector2(-hw + c, hw - c),
			"CornerB": Vector2(hw - c, hw + t),
		}
		for seg_name: String in spans:
			var seg: Node3D = _field.get_node("Built/Walls/%s/%s" % [wall, seg_name])
			var span := _span(seg, true)
			assert_float(span.x).is_equal_approx(spans[seg_name].x, MM)
			assert_float(span.y).is_equal_approx(spans[seg_name].y, MM)
			# Inner face on the end of the play area.
			assert_float(seg.position.z - sign * t / 2.0).is_equal_approx(sign * hl, MM)
	# Sidelines run along Z between the end walls.
	for wall: String in ["LeftSide", "RightSide"]:
		# Facing downfield (+Z), left is +X in Godot's right-handed axes.
		var sign := 1.0 if wall == "LeftSide" else -1.0
		var spans := {
			"CornerA": Vector2(-hl, -hl + c),
			"Middle": Vector2(-hl + c, hl - c),
			"CornerB": Vector2(hl - c, hl),
		}
		for seg_name: String in spans:
			var seg: Node3D = _field.get_node("Built/Walls/%s/%s" % [wall, seg_name])
			var span := _span(seg, false)
			assert_float(span.x).is_equal_approx(spans[seg_name].x, MM)
			assert_float(span.y).is_equal_approx(spans[seg_name].y, MM)
			assert_float(seg.position.x - sign * t / 2.0).is_equal_approx(sign * hw, MM)


func _ray(from: Vector3, to: Vector3) -> Object:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := _field.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider")


func test_raycasts_hit_corners_middles_and_no_gaps() -> void:
	# In the tree, so _ready() builds it and the physics server sees it.
	add_child(_field)
	await await_idle_frame()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var arena := _field.arena
	var hw := arena.total_width_m() / 2.0
	var hl := arena.total_length_m() / 2.0
	var c := arena.corner_no_wall_moves_m
	var y := 1.0
	# Toward the right sideline (-X), 1.9 m and 2.1 m from the home corner.
	var near := _ray(Vector3(0, y, -hl + c - 0.1), Vector3(-hw - 1.0, y, -hl + c - 0.1))
	var far := _ray(Vector3(0, y, -hl + c + 0.1), Vector3(-hw - 1.0, y, -hl + c + 0.1))
	assert_str(String((near as Node).get_parent().name)).is_equal("RightSide")
	assert_str(String((near as Node).name)).is_equal("CornerA")
	assert_bool(Field.allows_wall_moves(near)).is_false()
	assert_str(String((far as Node).name)).is_equal("Middle")
	assert_bool(Field.allows_wall_moves(far)).is_true()
	# Straight into each corner on the diagonal: something blocks it (no gap).
	for corner: Vector3 in [Vector3(-hw, y, -hl), Vector3(hw, y, -hl), Vector3(-hw, y, hl), Vector3(hw, y, hl)]:
		var hit := _ray(Vector3(0, y, 0), corner * 1.05)
		assert_object(hit).is_not_null()
		assert_bool((hit as Node).is_in_group(Field.NO_WALL_MOVES_GROUP)).is_true()
	# Nothing above the walls.
	assert_object(_ray(Vector3(0, arena.wall_height_m + 0.1, 0), Vector3(-hw - 1.0, arena.wall_height_m + 0.1, 0))).is_null()
	# The ground is at y = 0.
	var down := PhysicsRayQueryParameters3D.create(Vector3(0, 5, 0), Vector3(0, -5, 0))
	var ground_hit := _field.get_world_3d().direct_space_state.intersect_ray(down)
	assert_float((ground_hit["position"] as Vector3).y).is_equal_approx(0.0, MM)


func test_freed_collider_is_not_a_wall() -> void:
	_build(CAPSULE_7V7)
	var seg: Node = _field.get_node("Built/Walls/HomeEnd/Middle")
	seg.get_parent().remove_child(seg)
	seg.free()
	assert_int(Field.surface_of(seg)).is_equal(Field.NOT_A_WALL)
	assert_bool(Field.allows_wall_moves(seg)).is_false()


func test_left_and_right_match_godot_handedness() -> void:
	_build(CAPSULE_7V7)
	# Facing downfield (+Z) with +Y up, Godot's right-hand vector is -X.
	var facing_downfield := Basis.looking_at(Vector3.BACK, Vector3.UP)
	var right_dir := facing_downfield.x
	var right: Node3D = _field.get_node("Built/Walls/RightSide/Middle")
	var left: Node3D = _field.get_node("Built/Walls/LeftSide/Middle")
	assert_float(right.position.dot(right_dir)).is_greater(0.0)
	assert_float(left.position.dot(right_dir)).is_less(0.0)


func test_wall_mask_hits_walls_only() -> void:
	add_child(_field)
	await await_idle_frame()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hw := _field.arena.total_width_m() / 2.0
	var query := PhysicsRayQueryParameters3D.create(Vector3(0, 1, 0), Vector3(hw + 1.0, 1, 0), Field.WALL_COLLISION_MASK)
	var hit := _field.get_world_3d().direct_space_state.intersect_ray(query)
	assert_int(Field.surface_of(hit.get("collider"))).is_not_equal(Field.NOT_A_WALL)
	# Straight down, the mask ignores the ground.
	var down := PhysicsRayQueryParameters3D.create(Vector3(0, 5, 0), Vector3(0, -5, 0), Field.WALL_COLLISION_MASK)
	assert_dict(_field.get_world_3d().direct_space_state.intersect_ray(down)).is_empty()


func test_field_surface_decals_do_not_change_arena_size() -> void:
	var arena: ArenaData = Field.DEFAULT_ARENA
	var decals := FieldSurface.build_decals(arena)
	assert_object(decals.get_node_or_null("RaccoonLogo")).is_not_null()
	assert_int(decals.get_child_count()).is_greater(1)
	for d in decals.get_children():
		assert_float(absf(d.position.x)).is_less(arena.total_width_m() / 2.0)
		assert_float(absf(d.position.z)).is_less(arena.total_length_m() / 2.0)
	decals.free()


func test_one_blue_scrimmage_marker_hidden_until_set() -> void:
	var arena := _build_fixed_line_arena()
	assert_int(_lines_in_group(_field, &"scrimmage_lines").size()).is_equal(1)
	assert_bool(_field.scrimmage_marker.visible).is_false()
	_field.set_line_of_scrimmage_yd(35.0)
	assert_bool(_field.scrimmage_marker.visible).is_true()
	assert_float(_field.scrimmage_marker.position.z).is_equal_approx(
		-arena.field_length_m() / 2.0 + ArenaData.yd_to_m(35.0), MM)
	_field.set_line_of_scrimmage_yd(50.0)
	assert_float(_field.scrimmage_marker.position.z).is_equal_approx(
		-arena.field_length_m() / 2.0 + ArenaData.yd_to_m(50.0), MM)
	# Outside the field (a try) hides it again.
	_field.set_line_of_scrimmage_yd(-1.0)
	assert_bool(_field.scrimmage_marker.visible).is_false()


func test_scrimmage_marker_is_blue_and_does_not_share_a_height_with_the_yellow_line() -> void:
	_build_fixed_line_arena()
	var mat := _field.scrimmage_marker.material_override as StandardMaterial3D
	assert_object(mat).is_not_null()
	assert_float(mat.albedo_color.b).is_greater(mat.albedo_color.r)
	assert_float(_field.scrimmage_marker.position.y).is_not_equal(_field.first_down_marker.position.y)
	assert_float(_field.scrimmage_marker.position.y).is_greater(0.0)


# --- Wall hotspots (issue #516) ---

func _hotspot_panels() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in _field.get_node("Built/Hotspots").get_children():
		out.append(node as MeshInstance3D)
	return out


func test_hotspot_panels_are_drawn_on_both_sidelines() -> void:
	var arena := _build(CAPSULE_7V7)
	var panels := _hotspot_panels()
	assert_int(panels.size()).is_equal(2)
	var hw := arena.total_width_m() / 2.0
	for panel in panels:
		var i: int = panel.get_meta(&"hotspot_index")
		var span := arena.hotspot_span_m(arena.hotspots[i])
		var quad := panel.mesh as QuadMesh
		assert_float(quad.size.x).is_equal_approx(absf(span.y - span.x), MM)
		# On a sideline inner face, just off the wall to avoid z-fighting.
		assert_float(absf(panel.position.x)).is_equal_approx(hw - Field.HOTSPOT_FACE_OFFSET_M, MM)
		# Centered on midfield (world z 0), inside the wall's height.
		assert_float(absf(panel.position.z)).is_less(0.001)
		assert_float(panel.position.y).is_greater(Field.HOTSPOT_BAND_LIFT_M)
		assert_float(panel.position.y + Field.HOTSPOT_BAND_HEIGHT_M / 2.0).is_less(arena.wall_height_m)
		# The quad normal points inward: rotated a quarter turn on the sidelines.
		assert_float(absf(absf(panel.rotation.y) - PI / 2.0)).is_less(0.001)
	# One panel per side: the left sideline is +X (facing downfield), right is -X.
	assert_float(panels[0].position.x).is_greater(0.0)
	assert_float(panels[1].position.x).is_less(0.0)


func test_hotspot_panels_glow_without_text() -> void:
	_build(CAPSULE_7V7)
	for panel in _hotspot_panels():
		var mat := panel.material_override as StandardMaterial3D
		assert_object(mat).is_not_null()
		assert_bool(mat.emission_enabled).is_true()
		assert_float(mat.emission_energy_multiplier).is_greater(1.0)


func test_hotspot_spans_are_stamped_on_the_wall_bodies() -> void:
	var arena := _build(CAPSULE_7V7)
	var seg: Node = _field.get_node("Built/Walls/LeftSide/Middle")
	assert_int(seg.get_meta(WallHotspot.AXIS_META)).is_equal(2)
	var spans: PackedFloat32Array = seg.get_meta(WallHotspot.SPANS_META)
	assert_int(spans.size()).is_equal(2)
	var span := arena.hotspot_span_m(arena.hotspots[0])
	var hl := arena.total_length_m() / 2.0
	assert_float(spans[0]).is_equal_approx(-hl + span.x, MM)
	assert_float(spans[1]).is_equal_approx(-hl + span.y, MM)
	assert_bool(WallHotspot.contact_at(seg, Vector3(0, 1.0, 0.0))).is_true()
	assert_bool(WallHotspot.contact_at(seg, Vector3(0, 1.0, hl - 1.0))).is_false()
	# Every sideline segment carries the spans, but a corner contact never
	# matches: validation keeps the spans out of the corner zones.
	var corner: Node = _field.get_node("Built/Walls/LeftSide/CornerA")
	assert_array(Array(corner.get_meta(WallHotspot.SPANS_META) as PackedFloat32Array)).is_equal(
			Array(seg.get_meta(WallHotspot.SPANS_META) as PackedFloat32Array))
	assert_bool(WallHotspot.contact_at(corner, Vector3(0, 1.0, -hl + arena.corner_no_wall_moves_m / 2.0))).is_false()


func test_an_arena_without_hotspots_stamps_nothing_and_draws_nothing() -> void:
	var arena: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	arena.hotspots = []
	_field.arena = arena
	assert_bool(_field.build()).is_true()
	assert_object(_field.get_node_or_null("Built/Hotspots")).is_null()
	for seg in _segments():
		assert_object(seg.get_meta(WallHotspot.SPANS_META, null)).is_null()
	# An invalid hotspot blocks the whole build, like any bad arena data. A fresh
	# spot, not the loaded one: mutating a loaded sub-resource would leak into
	# every other test.
	var bad: ArenaData = (load(CAPSULE_7V7) as ArenaData).duplicate()
	var spot := WallHotspot.new()
	spot.side = ArenaData.Wall.LEFT_SIDE
	spot.center_yd = 1.0
	spot.width_yd = 6.0
	bad.hotspots = [spot]
	_field.arena = bad
	assert_bool(_field.build()).is_false()


# ---- wall look (issue #799) -----------------------------------------------------

func test_wall_look_keeps_collision_at_full_thickness_and_height() -> void:
	var arena: ArenaData = load(CAPSULE_7V7).duplicate()
	arena.wall_surfaces = PackedInt32Array([0, 2, 1, 2])
	arena.hotspots = []
	_field.arena = arena
	assert_bool(_field.build()).is_true()
	var look := ArenaLook.default_look()
	for wall_name in ["HomeEnd", "AwayEnd", "LeftSide", "RightSide"]:
		var group := _field.get_node("Built/Walls/%s" % wall_name)
		var surface: int = group.get_meta(&"surface")
		for seg in group.get_children():
			var box := ((seg as StaticBody3D).get_child(0) as CollisionShape3D).shape as BoxShape3D
			var visual := (seg.get_node("Mesh") as MeshInstance3D)
			var bm := visual.mesh as BoxMesh
			# Collision never changes with the look.
			assert_float(box.size.y).is_equal_approx(arena.wall_height_m, MM)
			assert_float(minf(box.size.x, box.size.z)).is_equal_approx(Field.WALL_THICKNESS_M, MM)
			assert_float(bm.size.y).is_equal_approx(box.size.y, MM)
			assert_bool(visual.material_override is ShaderMaterial).is_true()
			if surface == ArenaData.WallSurface.CHAINLINK:
				# A thin see-through fence, centred in the full-width collision box.
				assert_float(minf(bm.size.x, bm.size.z)).is_equal_approx(look.chainlink_mesh_thickness_m, MM)
				assert_float(maxf(bm.size.x, bm.size.z)).is_equal_approx(maxf(box.size.x, box.size.z), MM)
			else:
				assert_vector(bm.size).is_equal_approx(box.size, Vector3.ONE * MM)


func test_each_surface_gets_its_own_wall_material() -> void:
	var arena: ArenaData = load(CAPSULE_7V7).duplicate()
	arena.wall_surfaces = PackedInt32Array([0, 2, 1, 2])
	arena.hotspots = []
	_field.arena = arena
	assert_bool(_field.build()).is_true()
	var brick := (_field.get_node("Built/Walls/HomeEnd/Middle/Mesh") as MeshInstance3D).material_override as ShaderMaterial
	var padded := (_field.get_node("Built/Walls/LeftSide/Middle/Mesh") as MeshInstance3D).material_override as ShaderMaterial
	var chain := (_field.get_node("Built/Walls/AwayEnd/Middle/Mesh") as MeshInstance3D).material_override as ShaderMaterial
	assert_object(brick.shader).is_same(WallLook.WALL_SHADER)
	assert_int(brick.get_shader_parameter("style")).is_equal(WallLook.STYLE_BRICK)
	assert_object(padded.shader).is_same(WallLook.WALL_SHADER)
	assert_int(padded.get_shader_parameter("style")).is_equal(WallLook.STYLE_PADDED)
	assert_object(chain.shader).is_same(WallLook.CHAIN_LINK_SHADER)
	# Segments of one surface share a material (one per surface per build).
	var corner := (_field.get_node("Built/Walls/HomeEnd/CornerA/Mesh") as MeshInstance3D).material_override
	assert_object(corner).is_same(brick)
