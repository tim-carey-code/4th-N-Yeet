# Tests for PlayerStatTable and ArchetypeIcon (issue #380).
extends GdUnitTestSuite

const ORDER := ["name", "pos", "age", "type", "spd", "agi", "acc", "str", "stm", "jmp", "cth", "thp",
		"tha", "car", "elu", "brk", "wg", "blk", "tkl"]


func _player() -> PlayerData:
	var p := PlayerData.new()
	p.first_name = "Sam"
	p.last_name = "Rivers"
	p.jersey = 12
	p.age = 27
	p.offense_position = &"WR"
	p.defense_position = &"CB"
	p.speed = 91
	p.tackling = 55
	return p


func test_columns_are_in_the_issues_order() -> void:
	var ids: Array = PlayerStatTable.columns(false).map(func(c: Dictionary) -> String: return String(c["id"]))
	assert_array(ids).is_equal(ORDER)


func test_the_depth_chart_adds_role_first_and_overall_last() -> void:
	var ids: Array = PlayerStatTable.columns(true).map(func(c: Dictionary) -> String: return String(c["id"]))
	assert_array(ids).is_equal(["role"] + ORDER + ["ovr"])


func test_every_stat_column_is_a_real_rating_and_no_rating_is_shown_twice() -> void:
	var seen := {}
	for column in PlayerStatTable.COLUMNS:
		var rating := PlayerStatTable.rating_of(column)
		if rating == &"":
			continue
		assert_bool(PlayerData.RATING_NAMES.has(rating)).is_true()
		assert_bool(seen.has(rating)).is_false()
		seen[rating] = true
	assert_int(seen.size()).is_equal(15)


func test_cells_show_the_players_values() -> void:
	var p := _player()
	var by_id := {}
	for column in PlayerStatTable.COLUMNS:
		by_id[column["id"]] = column
	assert_str(PlayerStatTable.cell_text(p, by_id[&"name"], -1)).is_equal("#12 Sam Rivers")
	assert_str(PlayerStatTable.cell_text(p, by_id[&"age"], -1)).is_equal("27")
	assert_str(PlayerStatTable.cell_text(p, by_id[&"spd"], -1)).is_equal("91")
	assert_str(PlayerStatTable.cell_text(p, by_id[&"tkl"], -1)).is_equal("55")
	assert_str(PlayerStatTable.cell_text(p, by_id[&"type"], -1)).is_empty()


func test_position_follows_the_side() -> void:
	var p := _player()
	assert_str(PlayerStatTable.position_text(p, Formation.Side.OFFENSE)).is_equal("WR")
	assert_str(PlayerStatTable.position_text(p, Formation.Side.DEFENSE)).is_equal("CB")
	assert_str(PlayerStatTable.position_text(p, -1)).is_equal("WR/CB")


func test_every_column_header_is_translated_and_short() -> void:
	TranslationServer.set_locale("en")
	for column in PlayerStatTable.columns(true):
		var key: StringName = column["key"]
		var text := String(TranslationServer.translate(key))
		assert_str(text).is_not_equal(String(key))
		assert_int(text.length()).is_less_equal(4)
		assert_float(column["ratio"]).is_greater(0.0)


func test_every_archetype_has_a_drawing_inside_the_unit_square() -> void:
	for id in PlayerData.Archetype.values():
		var shapes := ArchetypeIcon.shapes_for(id)
		assert_array(shapes).override_failure_message("archetype %d has no icon" % id).is_not_empty()
		for shape in shapes:
			assert_int((shape["points"] as PackedVector2Array).size()).is_greater_equal(2)
			for point: Vector2 in shape["points"]:
				assert_float(point.x).is_between(-0.001, 1.001)
				assert_float(point.y).is_between(-0.001, 1.001)


func test_archetype_icons_are_distinct_and_unknown_ones_draw_nothing() -> void:
	var seen := {}
	for id in PlayerData.Archetype.values():
		var key := str(ArchetypeIcon.shapes_for(id).map(func(s: Dictionary) -> Array: return [s["fill"], s["points"]]))
		assert_bool(seen.has(key)).is_false()
		seen[key] = true
	assert_array(ArchetypeIcon.shapes_for(99)).is_empty()


func test_the_icon_draws_without_errors_at_any_size() -> void:
	for id in PlayerData.Archetype.values():
		var icon := auto_free(ArchetypeIcon.new()) as ArchetypeIcon
		icon.archetype = id
		icon.size = Vector2(14, 14)
		add_child(icon)
		icon.size = Vector2(0, 0)
		icon.queue_redraw()
		await get_tree().process_frame
