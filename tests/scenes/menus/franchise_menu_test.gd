# Tests for the Franchise screens (issue #195): the Main Menu entry, the slot
# picker (new, continue, delete with confirm), a new run, the hub tabs, Heat on
# the schedule, playing a game in the real match scene (Heat, no rematch,
# result and autosave on GAME_END, coming back to the hub) and text sizes at
# 1280x800 and 1280x720. Uses its own SaveService and save folder.
extends GdUnitTestSuite

const SaveServiceScript := preload("res://scripts/autoload/save_service.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const MENU_SCENE := preload("res://scenes/menus/franchise_menu.tscn")
const MAIN_MENU_SCENE := preload("res://scenes/menus/main_menu.tscn")
const CONFIG_FILE := "user://test_franchise_menu_config.tres"
const SAVE_DIR := "user://test_franchise_menu_saves"
const Phase := MatchStateMachine.Phase

var _service: Node
var _bus: Node
var _menu: FranchiseMenu


func before_test() -> void:
	var cfg := SaveConfig.new()
	cfg.slot_count = 3
	ResourceSaver.save(cfg, CONFIG_FILE)
	_clear_dir()
	_bus = EventsScript.new()
	_service = SaveServiceScript.new()
	_service.events = _bus
	_service.config_path = CONFIG_FILE
	_service.save_dir = SAVE_DIR
	_service.load_config()
	FranchiseMenu.resume_slot = -1


func after_test() -> void:
	if is_instance_valid(_menu):
		_menu.free()
	_service.free()
	_bus.free()
	_clear_dir()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CONFIG_FILE))
	FranchiseMenu.resume_slot = -1
	get_tree().paused = false


func _clear_dir() -> void:
	var dir := ProjectSettings.globalize_path(SAVE_DIR)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func _open() -> FranchiseMenu:
	_menu = MENU_SCENE.instantiate() as FranchiseMenu
	_menu.save_service = _service
	_menu.new_run_seed = 9
	_menu.main_menu_handler = func() -> void: pass
	add_child(_menu)
	await get_tree().process_frame
	return _menu


func _press(path: String) -> void:
	var btn := _menu.find_child(path, true, false) as Button
	assert_object(btn).override_failure_message("no button %s" % path).is_not_null()
	btn.pressed.emit()


func _texts() -> String:
	return " | ".join(_menu.visible_texts())


func _start_run() -> void:
	_press("New0")
	_press("Start")
	assert_int(_menu.view).is_equal(FranchiseMenu.View.HUB)


func _finish_draft() -> void:
	var guard := 0
	while _menu.session.state.active_draft() != null and guard < 20:
		guard += 1
		var board := _menu.session.state.active_draft().unpicked()
		_menu.draft_pick(board[0].id)


func test_main_menu_has_a_franchise_entry() -> void:
	var menu := auto_free(MAIN_MENU_SCENE.instantiate()) as MainMenu
	var opened := [0]
	menu.franchise_handler = func() -> void: opened[0] += 1
	add_child(menu)
	await get_tree().process_frame
	assert_str(menu.get_franchise_button().text).is_equal("FRANCHISE")
	menu.get_franchise_button().pressed.emit()
	assert_int(opened[0]).is_equal(1)


func test_main_menu_hides_continue_when_there_is_no_valid_franchise() -> void:
	assert_int(_service.save_slot(0, {"other_mode": true})).is_equal(OK)
	var menu := auto_free(MAIN_MENU_SCENE.instantiate()) as MainMenu
	menu.save_service = _service
	add_child(menu)
	assert_bool(menu.get_continue_franchise_button().visible).is_false()


func test_main_menu_continue_opens_the_latest_valid_franchise_in_its_hub() -> void:
	var session := FranchiseSession.new(_service)
	assert_bool(session.new_run(0, "bandits", &"pro", 1)).is_true()
	assert_bool(session.new_run(1, "wreckers", &"pro", 2)).is_true()
	session.state.season = 2
	assert_int(session.save()).is_equal(OK)
	assert_int(_service.save_slot(2, {"other_mode": true})).is_equal(OK)
	_set_saved_at(0, 100)
	_set_saved_at(1, 200)
	_set_saved_at(2, 300)
	var menu := auto_free(MAIN_MENU_SCENE.instantiate()) as MainMenu
	menu.save_service = _service
	menu.franchise_handler = func() -> void:
		_menu = MENU_SCENE.instantiate() as FranchiseMenu
		_menu.save_service = _service
		add_child(_menu)
	var viewport := auto_free(SubViewport.new()) as SubViewport
	viewport.size = Vector2i(1280, 800)
	add_child(viewport)
	viewport.add_child(menu)
	await get_tree().process_frame
	var resume := menu.get_continue_franchise_button()
	assert_bool(resume.visible).is_true()
	assert_str(resume.text).contains("CONTINUE FRANCHISE").contains("Wreckers").contains("Season 2").contains("0-0-0")
	assert_bool(Rect2(Vector2.ZERO, Vector2(viewport.size)).encloses(resume.get_global_rect())).is_true()
	assert_int(resume.get_theme_font_size(&"font_size")).is_greater_equal(9)
	resume.pressed.emit()
	assert_int(_menu.view).is_equal(FranchiseMenu.View.HUB)
	assert_int(_menu.session.slot).is_equal(1)
	assert_int(_menu.session.state.season).is_equal(2)


func _set_saved_at(slot: int, stamp: int) -> void:
	var path := SAVE_DIR.path_join("slot_%d.json" % slot)
	var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	envelope["saved_at"] = stamp
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(envelope))


func test_slot_picker_lists_three_empty_slots_and_focuses_a_button() -> void:
	await _open()
	assert_int(_menu.view).is_equal(FranchiseMenu.View.SLOTS)
	assert_int(_menu.get_content().get_child_count()).is_equal(3)
	assert_str(_texts()).contains("Slot 1 · Empty")
	assert_str(_texts()).contains("Slot 3 · Empty")
	var focus := get_viewport().gui_get_focus_owner()
	assert_object(focus).is_not_null()
	assert_bool(_menu.is_ancestor_of(focus)).is_true()


func test_new_run_starts_in_the_street_draft_and_is_saved() -> void:
	await _open()
	_press("New0")
	assert_int(_menu.view).is_equal(FranchiseMenu.View.NEW_RUN)
	_menu.step_new_team(1)
	assert_str(_texts()).contains("Bandits")
	_press("Start")
	assert_int(_menu.view).is_equal(FranchiseMenu.View.HUB)
	assert_int(_menu.tab).is_equal(FranchiseMenu.Tab.DRAFT)
	assert_str(_texts()).contains("STREET DRAFT")
	assert_str(_menu.session.state.user_team).is_equal("bandits")
	assert_bool(_service.slot_exists(0)).is_true()


func test_continue_and_delete_with_confirm() -> void:
	await _open()
	_start_run()
	_menu.open_slots()
	assert_str(_texts()).contains("Wreckers · Season 1 · Preseason")
	_press("Delete0")
	assert_bool(_service.slot_exists(0)).is_true()
	assert_str(_texts()).contains("CONFIRM DELETE")
	_press("Delete0")
	assert_bool(_service.slot_exists(0)).is_false()
	assert_str(_texts()).contains("Slot 1 · Empty")


func test_new_on_a_used_slot_asks_before_overwriting() -> void:
	await _open()
	_start_run()
	_menu.open_slots()
	_press("New0")
	assert_int(_menu.view).is_equal(FranchiseMenu.View.SLOTS)
	assert_str(_texts()).contains("OVERWRITE SAVE?")
	_press("New0")
	assert_int(_menu.view).is_equal(FranchiseMenu.View.NEW_RUN)


func test_draft_board_sorts_every_column_in_both_directions_without_potential() -> void:
	await _open()
	_start_run()
	var draft := _menu.session.state.active_draft()
	var ada := _sort_prospect(100, "Ada", 21, PlayerData.Archetype.SPEEDSTER, 70)
	var beau := _sort_prospect(101, "Beau", 22, PlayerData.Archetype.ANCHOR, 60)
	var cal := _sort_prospect(102, "Cal", 20, PlayerData.Archetype.FIELD_GENERAL, 80)
	draft.pool = [beau, cal, ada]
	_menu.refresh()
	var expected_descending := [[102, 100, 101], [101, 100, 102], [100, 102, 101], [102, 101, 100]]
	for descending: Array in expected_descending:
		assert_array(_draft_row_ids()).contains_exactly(descending)
		_press("DraftSortDirection")
		var ascending := descending.duplicate()
		ascending.reverse()
		assert_array(_draft_row_ids()).contains_exactly(ascending)
		# Swap hidden potential while keeping all visible sort keys fixed.
		var previous := ada.potential
		ada.potential = cal.potential
		cal.potential = previous
		_menu.refresh()
		assert_array(_draft_row_ids()).contains_exactly(ascending)
		_press("DraftSortDirection")
		var criterion := _menu.find_child("DraftSortCriterion", true, false) as OptionRow
		criterion.stepped.emit(1, true)
	# These different underlying ratings fall in the exact same visible range.
	ada.ratings["speed"] = _menu.session.tuning.rating_floor
	beau.ratings["speed"] = ada.ratings["speed"] + 1
	ada.potential = 74
	beau.potential = 99
	_menu.refresh()
	assert_array(_draft_row_ids()).contains_exactly([102, 100, 101])


func test_draft_row_shows_a_letter_range_as_soon_as_it_is_scouted() -> void:
	await _open()
	_start_run()
	var p := _menu.session.state.active_draft().unpicked()[0]
	p.potential = 76
	var row_name := "Prospect%d" % p.id
	var row := _menu.find_child(row_name, true, false)
	assert_str((row.find_child("pot", true, false) as Label).text).is_equal("?")
	assert_bool(_menu.draft_scout(p.id)).is_true()
	row = _menu.find_child(row_name, true, false)
	assert_str((row.find_child("pot", true, false) as Label).text).is_equal("C-B")


func test_draft_portrait_follows_selection_and_stays_visible_next_to_the_board() -> void:
	await _open()
	_start_run()
	var draft := _menu.session.state.active_draft()
	draft.pool = [
		_sort_prospect(100, "Ace", 21, PlayerData.Archetype.BRUISER, 80),
		_sort_prospect(101, "Bam", 22, PlayerData.Archetype.SPEEDSTER, 70),
	]
	var short := draft.pool[0]
	short.height_in = PlayerData.HEIGHT_MIN_IN
	short.weight_lb = PlayerData.WEIGHT_MAX_LB
	short.skin_tone = PlayerData.SKIN_TONES.size() - 1
	short.hair_style = PlayerData.HairStyle.AFRO
	short.hair_color = 1
	short.wears_helmet = false
	short.jersey = 74
	var tall := draft.pool[1]
	tall.height_in = PlayerData.HEIGHT_MAX_IN
	tall.weight_lb = PlayerData.WEIGHT_MIN_LB
	tall.wears_helmet = true
	tall.jersey = 9
	_menu.refresh()

	var panel := _menu.find_child("DraftPreview", true, false) as PanelContainer
	var portrait := panel.find_child("Portrait", true, false) as PlayerPortrait
	var measurements := panel.find_child("Measurements", true, false) as Label
	var short_row := _menu.find_child("Preview100", true, false) as Button
	short_row.grab_focus()
	assert_str(measurements.text).is_equal("5′6″ · 330 lb")
	assert_int(portrait.skin_tone).is_equal(short.skin_tone)
	assert_int(portrait.hair_style).is_equal(short.hair_style)
	assert_int(portrait.hair_color).is_equal(short.hair_color)
	assert_int(portrait.jersey).is_equal(74)
	assert_bool(portrait.wears_helmet).is_false()
	for dimensions in [Vector2i(1280, 800), Vector2i(1280, 720)]:
		get_tree().root.size = dimensions
		await get_tree().process_frame
		await get_tree().process_frame
		assert_bool(_menu.get_viewport_rect().encloses(panel.get_global_rect())).is_true()
		assert_bool(_menu.get_viewport_rect().encloses(short_row.get_global_rect())).is_true()
		assert_float(panel.global_position.x).is_greater(short_row.get_global_rect().end.x)

	short_row.grab_focus()
	_gui_action(&"ui_down")
	assert_str(String(get_viewport().gui_get_focus_owner().name)).is_equal("Preview101")
	assert_str(measurements.text).is_equal("6′10″ · 160 lb")
	assert_int(portrait.jersey).is_equal(9)
	assert_bool(portrait.wears_helmet).is_false()  # no helmets (#793): the portrait ignores the flag

	_press("DraftSortDirection")
	assert_str(measurements.text).is_equal("6′10″ · 160 lb")
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	assert_bool(panel.is_visible_in_tree()).is_false()


func test_draft_combine_follows_focus_without_revealing_hidden_potential() -> void:
	await _open()
	_start_run()
	var draft := _menu.session.state.active_draft()
	var burner := _sort_prospect(100, "Ace", 21, PlayerData.Archetype.SPEEDSTER, 99)
	burner.ratings["acceleration"] = 99
	var unbadged := _sort_prospect(101, "Bam", 22, PlayerData.Archetype.BRUISER, 70)
	draft.pool = [unbadged, burner]
	_menu.refresh()

	var results := _menu.find_child("CombineResults", true, false) as GridContainer
	var badge := _menu.find_child("CombineBadge", true, false) as Label
	(_menu.find_child("Preview100", true, false) as Button).grab_focus()
	var seed_val := _menu.session.state.seed_value
	var expected := DraftCombine.evaluate(burner, seed_val)
	assert_str(_combine_text()).is_equal("\n".join([
		"40 YD %.2fs" % expected["forty_s"],
		"VERTICAL %.1f″" % expected["vertical_in"],
		"SHUTTLE %.2fs" % expected["shuttle_s"],
		"BENCH %d" % expected["bench_reps"],
	]))
	assert_str(badge.text).is_equal("BURNER")
	assert_bool(badge.is_visible_in_tree()).is_true()
	var panel := _menu.find_child("DraftPreview", true, false) as PanelContainer
	for dimensions in [Vector2i(1280, 800), Vector2i(1280, 720)]:
		get_tree().root.size = dimensions
		await get_tree().process_frame
		await get_tree().process_frame
		assert_bool(_menu.get_viewport_rect().encloses(panel.get_global_rect())).is_true()
		var labels: Array[Label] = [badge]
		for block in results.get_children():
			labels.append(block.get_node(^"Value") as Label)
			labels.append(block.get_node(^"Caption") as Label)
		for label in labels:
			var font_size := label.get_theme_font_size(&"font_size")
			assert_int(font_size).is_greater_equal(9)
			var font := label.get_theme_font(&"font")
			assert_float(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) \
				.is_less_equal(label.size.x)
	var visible_before := _texts()
	var order_before := _draft_row_ids()
	burner.potential = 60
	_menu.refresh()
	assert_str(_texts()).is_equal(visible_before)
	assert_array(_draft_row_ids()).contains_exactly(order_before)
	await get_tree().process_frame
	await get_tree().process_frame

	_gui_action(&"ui_down")
	assert_str(String(get_viewport().gui_get_focus_owner().name)).is_equal("Preview101")
	assert_str(_combine_text()).contains("40 YD %.2fs" % DraftCombine.evaluate(unbadged, seed_val)["forty_s"])
	assert_str(badge.text).is_equal("")
	assert_bool(badge.is_visible_in_tree()).is_false()
	_gui_action(&"ui_up")
	assert_str(badge.text).is_equal("BURNER")
	assert_bool(badge.is_visible_in_tree()).is_true()


func _format_combine(combine: Dictionary) -> String:
	return "\n".join([
		"40 YD %.2fs" % combine["forty_s"],
		"VERTICAL %.1f″" % combine["vertical_in"],
		"SHUTTLE %.2fs" % combine["shuttle_s"],
		"BENCH %d" % combine["bench_reps"],
	])


func test_draft_combine_uses_saved_state_seed_and_survives_reload() -> void:
	await _open()
	_menu.new_run_seed = 4242
	_start_run()
	assert_int(_menu.session.state.seed_value).is_equal(4242)
	var prospect: FranchiseProspects.Prospect = null
	for candidate in _menu.session.state.active_draft().unpicked():
		if _format_combine(DraftCombine.evaluate(candidate, 4242)) != _format_combine(DraftCombine.evaluate(candidate, 1)):
			prospect = candidate
			break
	assert_object(prospect).override_failure_message("need a prospect whose seed 4242 combine differs from default seed 1").is_not_null()
	var prospect_id := prospect.id
	var expected_saved := _format_combine(DraftCombine.evaluate(prospect, 4242))
	var default_seed_text := _format_combine(DraftCombine.evaluate(prospect, 1))
	assert_str(expected_saved).is_not_equal(default_seed_text)

	(_menu.find_child("Preview%d" % prospect_id, true, false) as Button).grab_focus()
	var badge := _menu.find_child("CombineBadge", true, false) as Label
	var results_before := _combine_text()
	var badge_text_before := badge.text
	var badge_visible_before := badge.is_visible_in_tree()
	assert_str(results_before).is_equal(expected_saved)
	assert_str(results_before).is_not_equal(default_seed_text)

	# Full save/load round-trip through SaveService + FranchiseState deserialization + fresh menu rebuild.
	assert_int(_menu.session.save()).is_equal(OK)
	_menu.free()
	FranchiseMenu.resume_slot = 0
	await _open()
	assert_int(_menu.view).is_equal(FranchiseMenu.View.HUB)
	assert_int(_menu.session.state.seed_value).is_equal(4242)
	_menu.show_tab(FranchiseMenu.Tab.DRAFT)
	assert_int(_menu.tab).is_equal(FranchiseMenu.Tab.DRAFT)

	(_menu.find_child("Preview%d" % prospect_id, true, false) as Button).grab_focus()
	var reloaded_badge := _menu.find_child("CombineBadge", true, false) as Label
	assert_str(_combine_text()).is_equal(results_before)
	assert_str(reloaded_badge.text).is_equal(badge_text_before)
	assert_bool(reloaded_badge.is_visible_in_tree()).is_equal(badge_visible_before)

	# Mutating hidden potential on the reloaded prospect never alters displayed combine output.
	var reloaded_prospect: FranchiseProspects.Prospect = null
	for candidate in _menu.session.state.active_draft().unpicked():
		if candidate.id == prospect_id:
			reloaded_prospect = candidate
			break
	assert_object(reloaded_prospect).is_not_null()
	reloaded_prospect.potential = 99 if reloaded_prospect.potential != 99 else 60
	_menu.refresh()
	assert_str(_combine_text()).is_equal(results_before)
	assert_str(reloaded_badge.text).is_equal(badge_text_before)
	assert_bool(reloaded_badge.is_visible_in_tree()).is_equal(badge_visible_before)


func test_portrait_draws_helmet_and_every_hair_style_at_extreme_builds() -> void:
	var portrait := auto_free(PlayerPortrait.new()) as PlayerPortrait
	portrait.size = PlayerPortrait.CANVAS
	var draws := [0]
	portrait.draw.connect(func() -> void: draws[0] += 1)
	add_child(portrait)
	await get_tree().process_frame
	for style in PlayerData.HairStyle.values():
		var before: int = draws[0]
		portrait.set_player(66, 330, 7, style, 0, false, 72)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_int(draws[0]).is_greater(before)
	var before: int = draws[0]
	portrait.set_player(82, 160, 0, PlayerData.HairStyle.BALD, 5, true, 7)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(draws[0]).is_greater(before)


func _sort_prospect(id: int, first_name: String, age: int, archetype: int,
		visible_rating: int) -> FranchiseProspects.Prospect:
	var p := FranchiseProspects.Prospect.new()
	p.id = id
	p.first_name = first_name
	p.age = age
	p.archetype = archetype
	p.ratings = {"speed": visible_rating}
	p.potential = visible_rating
	return p


func _draft_row_ids() -> Array[int]:
	var ids: Array[int] = []
	for row in _menu.get_draft_room().get_board().get_children():
		var label := String(row.name)
		if label.begins_with("Prospect") and not row.is_queued_for_deletion():
			ids.append(int(label.trim_prefix("Prospect")))
	assert_array(ids).contains_exactly(_menu.draft_row_ids())
	return ids


## The four combine blocks' values, top to bottom, joined by newlines.
func _combine_text() -> String:
	var grid := _menu.find_child("CombineResults", true, false) as GridContainer
	var out := PackedStringArray()
	for block in grid.get_children():
		out.append("%s %s" % [(block.get_node(^"Caption") as Label).text, (block.get_node(^"Value") as Label).text])
	return "\n".join(out)


func test_draft_then_schedule_shows_heat_and_opponent_bonus() -> void:
	await _open()
	_start_run()
	_finish_draft()
	assert_object(_menu.session.state.active_draft()).is_null()
	_menu.show_tab(FranchiseMenu.Tab.SCHEDULE)
	var texts := _texts()
	assert_str(texts).contains("Preseason")
	assert_str(texts).contains("Heat 30 (Pro)")
	assert_str(texts).contains("Opponent +0 OVR")
	assert_str(texts).contains("Week 7")
	assert_object(_menu.find_child("Play", true, false)).is_not_null()
	assert_object(_menu.find_child("SimMine", true, false)).is_not_null()


func test_roster_tab_raises_a_rating_and_respecs() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var s := _menu.session.state
	s.progress.unspent_points = 2
	s.progress.level = 3
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	var before := s.roster[0].get_rating(&"speed")
	_press("Raise_speed")
	assert_int(s.roster[0].get_rating(&"speed")).is_equal(before + 1)
	assert_int(s.progress.unspent_points).is_equal(1)
	_press("Respec")
	_press("ConfirmYes")
	assert_int(s.roster[0].get_rating(&"speed")).is_equal(before)
	assert_int(s.progress.unspent_points).is_equal(2)
	assert_int(s.progress.level).is_equal(2)
	# Autosaved: a fresh load sees the respec.
	var loaded := FranchiseSession.new(_service)
	loaded.load_run(0)
	assert_int(loaded.state.progress.level).is_equal(2)


func test_roster_drops_the_bottom_rating_dump_but_keeps_every_rating_reachable() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var s := _menu.session.state
	s.progress.unspent_points = 5
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	# The grouped readout is gone.
	for group in FranchiseMenu.RATING_GROUPS:
		assert_object(_menu.find_child("Group_%s" % group["id"], true, false)).is_null()
	var texts := _texts()
	assert_str(texts).not_contains("ATHLETIC")
	assert_str(texts).not_contains("LINE & DEFENSE")
	# Every rating can still be raised, from one compact grid.
	var grid := _menu.find_child("Upgrades", true, false) as GridContainer
	assert_object(grid).is_not_null()
	assert_int(grid.get_child_count()).is_equal(PlayerData.RATING_NAMES.size())
	for r in PlayerData.RATING_NAMES:
		assert_object(grid.get_node_or_null("Raise_%s" % r)).is_not_null()
	# The ratings the table has no column for are listed once, in a single line.
	for r in PlayerData.RATING_NAMES:
		if not PlayerStatTable.shows_rating(r):
			assert_str(texts).contains("%s %d" % [TranslationServer.translate(StringName("FR_RATING_%s" % String(r).to_upper())), s.roster[0].get_rating(r)])
	assert_str(texts).contains("Unspent team points 5")
	assert_str(texts).contains("Avg %d" % FranchiseSession.player_average(s.roster[0]))


func test_upgrade_grid_and_respec_show_only_when_they_can_be_used() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var s := _menu.session.state
	s.progress.unspent_points = 0
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	assert_object(_menu.find_child("Upgrades", true, false)).is_null()
	assert_object(_menu.find_child("Respec", true, false)).is_null()
	s.progress.unspent_points = 3
	s.progress.level = 3
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	assert_object(_menu.find_child("Upgrades", true, false)).is_not_null()
	assert_object(_menu.find_child("Respec", true, false)).is_null()
	_press("Raise_speed")
	assert_object(_menu.find_child("Respec", true, false)).is_not_null()


func test_upgrade_grid_fits_at_both_sizes_with_readable_buttons() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.session.state.progress.unspent_points = 9
	for size in [Vector2i(1280, 800), Vector2i(1280, 720)]:
		get_tree().root.size = size
		await get_tree().process_frame
		_menu.show_tab(FranchiseMenu.Tab.ROSTER)
		await get_tree().process_frame
		await get_tree().process_frame
		var grid := _menu.find_child("Upgrades", true, false) as GridContainer
		assert_bool(_menu.get_viewport_rect().size.x >= grid.get_global_rect().end.x).is_true()
		for button: Button in grid.get_children():
			assert_int(button.get_theme_font_size(&"font_size")).is_greater_equal(9)


func test_archetype_icons_take_the_mouse_for_the_hover_box_and_pass_clicks_on() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	var icon := _menu.find_child("Select0", true, false).get_node("Cells/type") as ArchetypeIcon
	assert_int(icon.mouse_filter).is_equal(Control.MOUSE_FILTER_PASS)
	assert_str(icon.tooltip_text).is_not_empty()
	# The rest of the row's cells still ignore the mouse.
	assert_int((_menu.find_child("Select0", true, false).get_node("Cells/spd") as Control).mouse_filter) \
			.is_equal(Control.MOUSE_FILTER_IGNORE)
	_menu.show_tab(FranchiseMenu.Tab.DEPTH)
	var depth_icon := _menu.find_child("DepthSlot0", true, false).get_node("Cells/type") as ArchetypeIcon
	assert_int(depth_icon.mouse_filter).is_equal(Control.MOUSE_FILTER_PASS)
	assert_str(depth_icon.tooltip_text).is_not_empty()


func test_the_hover_box_is_opaque_readable_and_names_the_archetype() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	var icon := _menu.find_child("Select0", true, false).get_node("Cells/type") as ArchetypeIcon
	var tip := icon._make_custom_tooltip(icon.tooltip_text) as PanelContainer
	assert_object(tip).is_not_null()
	var box := tip.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_float(box.bg_color.a).is_equal(1.0)
	var label := tip.get_child(0) as Label
	assert_str(label.text).is_equal(icon.tooltip_text)
	assert_str(label.text).is_equal(String(TranslationServer.translate(
			StringName("FR_ARCH_%d" % _menu.session.state.roster[0].archetype))))
	assert_int(label.get_theme_font_size(&"font_size")).is_greater_equal(9)
	tip.free()
	# A see-through background colour is forced opaque.
	icon.tip_background = Color(1, 1, 1, 0.2)
	var faint := icon._make_custom_tooltip("Anchor") as PanelContainer
	assert_float((faint.get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color.a).is_equal(1.0)
	faint.free()


func test_a_click_on_the_archetype_icon_still_selects_the_row() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	await get_tree().process_frame
	await get_tree().process_frame
	var row := _menu.find_child("Select1", true, false) as Button
	var icon := row.get_node("Cells/type") as Control
	var at := icon.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		get_viewport().push_input(click)
	await get_tree().process_frame
	assert_int(_menu.selected_player).is_equal(1)


func test_cut_waits_for_confirm_and_cancels_cleanly() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var s := _menu.session.state
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	var size_before := s.roster.size()
	var name_before := s.roster[s.roster.size() - 1].display_name()
	var last := size_before - 1
	_press("Cut%d" % last)
	assert_int(s.roster.size()).is_equal(size_before)
	assert_str(_texts()).contains("Confirm cut %s?" % name_before)
	_press("ConfirmCancel")
	assert_int(s.roster.size()).is_equal(size_before)
	assert_object(_menu.find_child("ConfirmRow", true, false)).is_null()
	_press("Cut%d" % last)
	_press("ConfirmYes")
	assert_int(s.roster.size()).is_equal(size_before - 1)
	assert_object(_menu.find_child("ConfirmRow", true, false)).is_null()


func test_respec_waits_for_confirm_and_cancels_cleanly() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var s := _menu.session.state
	s.progress.unspent_points = 2
	s.progress.level = 3
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	_press("Raise_speed")
	var raised := s.roster[0].get_rating(&"speed")
	_press("Respec")
	assert_int(s.progress.level).is_equal(3)
	assert_str(_texts()).contains("for 1 level?")
	_press("ConfirmCancel")
	assert_int(s.progress.level).is_equal(3)
	assert_int(s.roster[0].get_rating(&"speed")).is_equal(raised)
	_press("Respec")
	_press("ConfirmYes")
	assert_int(s.progress.level).is_equal(2)


func test_free_agents_tab_signs_a_player_and_blocks_a_full_roster() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var s := _menu.session.state
	_menu.show_tab(FranchiseMenu.Tab.FREE_AGENTS)
	assert_str(_texts()).contains("FREE AGENTS")
	assert_object(_menu.find_child("Sign0", true, false)).is_not_null()
	# Full roster (the Street Draft left it at the cap): Sign is disabled with a hint.
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	assert_bool((_menu.find_child("Sign0", true, false) as Button).disabled).is_true()
	assert_str(_texts()).contains("Roster is full")
	# Cut a bench player on the Roster tab: he shows up as a free agent.
	var before := s.free_agents.size()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	_press("Cut%d" % (s.roster.size() - 1))
	_press("ConfirmYes")
	var after_cut := s.free_agents.size()
	assert_int(after_cut).is_equal(mini(before + 1, s.tuning.free_agent_cap))
	_menu.show_tab(FranchiseMenu.Tab.FREE_AGENTS)
	assert_bool((_menu.find_child("Sign0", true, false) as Button).disabled).is_false()
	_press("Sign0")
	assert_int(s.roster.size()).is_equal(s.tuning.roster_cap)
	assert_int(s.free_agents.size()).is_equal(after_cut - 1)
	# Autosaved: a fresh load sees the signing.
	var loaded := FranchiseSession.new(_service)
	loaded.load_run(0)
	assert_int(loaded.state.free_agents.size()).is_equal(after_cut - 1)


func test_tabs_build_without_errors() -> void:
	await _open()
	_start_run()
	for t in FranchiseMenu.Tab.values():
		_menu.show_tab(t)
		if t == FranchiseMenu.Tab.DRAFT:
			assert_bool(_menu.in_draft_room()).is_true()
			assert_int(_menu.draft_row_ids().size()).is_greater(0)
		else:
			assert_bool(_menu.in_draft_room()).is_false()
			assert_int(_menu.get_content().get_child_count()).is_greater(0)
	assert_int(_menu.get_tabs().get_child_count()).is_equal(FranchiseMenu.Tab.size())


func test_playing_a_game_launches_the_match_and_records_the_result() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var launched: Array[Match] = []
	_menu.launch_handler = func(m: Match) -> void: launched.append(m)
	var g := _menu.session.next_user_game()
	var m := _menu.play_game(int(g["id"]))
	assert_int(launched.size()).is_equal(1)
	assert_bool(m.allow_rematch).is_false()
	assert_float(m.heat_d).is_equal_approx(_menu.session.state.heat_d(g), 0.0001)
	assert_int(m.human_team).is_equal(0 if g["home"] == "wreckers" else 1)
	assert_int(FranchiseMenu.resume_slot).is_equal(0)
	assert_int(m.team_rosters.size()).is_equal(2)
	var user_roster := m.team_rosters[m.human_team]
	assert_str(user_roster.players[0].display_name()).is_equal(_menu.session.state.roster[0].display_name())
	assert_int(m.franchise_opponent_bonus).is_equal(_menu.session.state.opponent_rating_bonus(g))
	assert_str(String(m.difficulty)).is_equal("pro")
	# Run it in the tree like the real launch would, with a test bus.
	m.events = auto_free(EventsScript.new())
	m.auto_start = false
	m.quarter_length_override_sec = 60.0
	add_child(m)
	auto_free(m)
	await get_tree().process_frame
	assert_bool(m.end_screen.get_rematch_button().visible).is_false()
	# Bodies carry the franchise players' ratings.
	var body: PlayerController = m.rosters[m.human_team][0]
	assert_object(body.player_data).is_not_null()
	assert_str(body.player_data.display_name()).is_equal(_menu.session.state.roster[0].display_name())
	m.start()
	m.rules.get_score(0)
	m.events.match_phase_changed.emit(Phase.GAME_END, Phase.WHISTLE, false)
	var played := _menu.session.state.game(int(g["id"]))
	assert_bool(played["played"]).is_true()
	assert_bool(played.has("box")).is_true()
	assert_bool(m.end_screen.get_quit_button().has_focus()).is_true()
	var loaded := FranchiseSession.new(_service)
	loaded.load_run(0)
	assert_bool(loaded.state.game(int(g["id"]))["played"]).is_true()


func test_resume_slot_opens_the_hub() -> void:
	await _open()
	_start_run()
	_menu.free()
	FranchiseMenu.resume_slot = 0
	await _open()
	assert_int(_menu.view).is_equal(FranchiseMenu.View.HUB)
	assert_int(FranchiseMenu.resume_slot).is_equal(-1)


func test_text_stays_readable_at_deck_and_720p() -> void:
	await _open()
	_start_run()
	for size in [Vector2i(1280, 800), Vector2i(1280, 720)]:
		get_tree().root.size = size
		await get_tree().process_frame
		_menu.show_tab(FranchiseMenu.Tab.SCHEDULE)
		assert_int(_menu.theme.default_font_size).is_greater_equal(_menu.tuning.min_font_px)
		assert_int(_menu.theme.default_font_size).is_greater_equal(9)


func test_depth_chart_fits_at_both_sizes_and_swaps_with_directional_focus() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	_press("OpenDepthChart")
	assert_int(_menu.tab).is_equal(FranchiseMenu.Tab.DEPTH)
	for size in [Vector2i(1280, 800), Vector2i(1280, 720)]:
		get_tree().root.size = size
		await get_tree().process_frame
		var chart := _menu.get_content()
		var viewport_rect := _menu.get_viewport_rect()
		assert_bool(viewport_rect.encloses(_menu.get_tabs().get_global_rect())).is_true()
		var row := chart.get_node("DepthSlot0") as Button
		var font := row.get_theme_font(&"font")
		var font_size := row.get_theme_font_size(&"font_size")
		assert_int(font_size).is_greater_equal(9)
		assert_float(font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) \
			.is_less(row.size.x - 20.0)
		assert_bool(viewport_rect.encloses(row.get_global_rect())).is_true()
		assert_str(_texts()).contains("OVR")
		assert_str(_texts()).contains("Bench")

	var side := get_viewport().gui_get_focus_owner()
	assert_str(String(side.name)).is_equal("DepthOffense")
	_gui_action(&"ui_right")
	assert_str(String(get_viewport().gui_get_focus_owner().name)).is_equal("DepthDefense")
	_gui_action(&"ui_accept")
	_gui_action(&"ui_down")
	assert_str(String(get_viewport().gui_get_focus_owner().name)).is_equal("DepthSlot0")
	var roster := _menu.session.depth_roster()
	var formation := _menu.session.depth_formation(Formation.Side.DEFENSE)
	var before := roster.depth_order(formation)
	_gui_action(&"ui_accept")
	assert_str(_texts()).contains("> ")
	_gui_action(&"ui_down")
	_gui_action(&"ui_accept")
	var after := _menu.session.depth_roster().depth_order(formation)
	assert_int(after[0]).is_equal(before[1])
	assert_int(after[1]).is_equal(before[0])
	assert_str(String(get_viewport().gui_get_focus_owner().name)).is_equal("DepthSlot1")


func test_roster_tab_shows_a_full_width_stat_table_in_the_issues_columns() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	var head := _menu.find_child("StatHeader", true, false)
	assert_object(head).is_not_null()
	var headers: Array[String] = []
	for cell in head.find_child("Cells", true, false).get_children():
		headers.append((cell as Label).text)
	assert_array(headers).is_equal(["NAME", "POS", "OVR", "AGE", "TYPE", "SPD", "AGI", "ACC", "STR", "STM", "JMP",
			"CTH", "THP", "THA", "CAR", "ELU", "BRK", "WG", "BLK", "TKL"])
	var s := _menu.session.state
	var first := _menu.find_child("Select0", true, false) as Button
	var cells := first.get_node("Cells")
	assert_int(cells.get_child_count()).is_equal(20)
	var player := _menu.session.depth_roster().players[0]
	var best := maxi(player.overall_offense(FranchiseMenu.OVERALL_WEIGHTS), player.overall_defense(FranchiseMenu.OVERALL_WEIGHTS))
	assert_str((cells.get_node("ovr") as Label).text).is_equal(str(best))
	assert_str((cells.get_node("name") as Label).text).is_equal("#%d %s" % [s.roster[0].jersey, s.roster[0].display_name().strip_edges()])
	assert_str((cells.get_node("spd") as Label).text).is_equal(str(s.roster[0].get_rating(&"speed")))
	assert_str((cells.get_node("tkl") as Label).text).is_equal(str(s.roster[0].get_rating(&"tackling")))
	# One row per player, each still a focusable select button, plus Cut.
	for i in s.roster.size():
		assert_object(_menu.find_child("Select%d" % i, true, false)).is_not_null()
		assert_object(_menu.find_child("Cut%d" % i, true, false)).is_not_null()


func test_roster_stat_table_shows_an_archetype_icon_with_its_name() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	var s := _menu.session.state
	var icon := _menu.find_child("Select0", true, false).get_node("Cells/type") as ArchetypeIcon
	assert_int(icon.archetype).is_equal(s.roster[0].archetype)
	assert_str(icon.tooltip_text).is_equal(String(TranslationServer.translate(StringName("FR_ARCH_%d" % s.roster[0].archetype))))
	# The row keeps the old summary as its tooltip, and a benched or final-season
	# player is still flagged in the detail line for a pad user.
	assert_str((_menu.find_child("Select0", true, false) as Button).tooltip_text).contains("Avg")


func test_roster_and_depth_tables_fit_the_screen_with_no_clipped_numbers() -> void:
	await _open()
	_start_run()
	_finish_draft()
	for size in [Vector2i(1280, 800), Vector2i(1280, 720)]:
		get_tree().root.size = size
		await get_tree().process_frame
		for tab in [FranchiseMenu.Tab.ROSTER, FranchiseMenu.Tab.DEPTH]:
			_menu.show_tab(tab)
			await get_tree().process_frame
			await get_tree().process_frame
			var viewport_rect := _menu.get_viewport_rect()
			var row := _menu.find_child("Select0" if tab == FranchiseMenu.Tab.ROSTER else "DepthSlot0", true, false) as Button
			assert_bool(viewport_rect.encloses(row.get_global_rect())).is_true()
			var head := _menu.find_child("StatHeader", true, false)
			for holder: Node in [head, row]:
				for cell in holder.find_child("Cells", true, false).get_children():
					if not cell is Label:
						continue
					var label := cell as Label
					var font_size := label.get_theme_font_size(&"font_size")
					assert_int(font_size).is_greater_equal(9)
					if cell.name == &"name":
						continue
					var wide := label.get_theme_font(&"font").get_string_size(label.text,
							HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
					assert_float(wide).override_failure_message("%s %s clipped at %s" % [cell.name, label.text, size]) \
							.is_less_equal(label.size.x + 1.0)
			# Header cells line up with the row's cells.
			var head_cells := head.find_child("Cells", true, false)
			var row_cells := row.get_node("Cells")
			for i in row_cells.get_child_count():
				var h := head_cells.get_child(i) as Control
				var r := row_cells.get_child(i) as Control
				assert_float(absf(h.global_position.x - r.global_position.x)).is_less(2.0)


func test_depth_table_adds_role_and_overall_and_marks_the_pick() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	_press("OpenDepthChart")
	var head_cells := _menu.find_child("StatHeader", true, false).find_child("Cells", true, false)
	assert_str((head_cells.get_child(0) as Label).text).is_equal("ROLE")
	assert_str((head_cells.get_child(3) as Label).text).is_equal("OVR")
	assert_str((head_cells.get_child(2) as Label).text).is_equal("POS")
	assert_str((head_cells.get_child(4) as Label).text).is_equal("AGE")
	var row := _menu.get_content().get_node("DepthSlot0") as Button
	assert_int(int((row.get_node("Cells/ovr") as Label).text)).is_greater(0)
	assert_str((row.get_node("Cells/role") as Label).text).not_contains("> ")
	_press("DepthSlot0")
	assert_str((_menu.get_content().get_node("DepthSlot0/Cells/role") as Label).text).starts_with("> ")


func test_offense_depth_chart_lists_starters_in_the_requested_role_order() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	_press("OpenDepthChart")
	var roles: Array[String] = []
	for row in _menu.get_content().get_children():
		if String(row.name).begins_with("DepthSlot"):
			roles.append((row.get_node("Cells/role") as Label).text.trim_prefix("> "))
	assert_array(roles.slice(0, 7)).is_equal(["QB", "HB", "C", "G", "SL", "WR1", "WR2"])
	for role in roles.slice(7):
		assert_str(role).is_equal("Bench")


func test_defense_depth_chart_shows_defensive_columns_instead_of_offense_only_ones() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	_press("OpenDepthChart")
	_press("DepthDefense")
	var headers: Array[String] = []
	for cell in _menu.find_child("StatHeader", true, false).find_child("Cells", true, false).get_children():
		headers.append((cell as Label).text)
	for shown in ["HIT", "COV", "RSH", "AWR", "OVR"]:
		assert_array(headers).contains([shown])
	for gone in ["THP", "THA", "CAR", "ELU", "BRK"]:
		assert_bool(headers.has(gone)).is_false()
	var row := _menu.get_content().get_node("DepthSlot0")
	assert_object(row.get_node("Cells/hit")).is_not_null()
	assert_bool(row.get_node("Cells").has_node("thp")).is_false()


func _gui_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)
	event = InputEventAction.new()
	event.action = action
	get_viewport().push_input(event)


func test_playoffs_tab_draws_the_bracket_and_trophy_room_lists_seasons() -> void:
	await _open()
	_start_run()
	var s := _menu.session.state
	_menu.show_tab(FranchiseMenu.Tab.PLAYOFFS)
	assert_str(_texts()).contains("The playoffs start after the regular season")
	s.seeds = ["wreckers", "bandits", "t3", "t4"]
	s.games.append_array(FranchiseSchedule.semifinals(s.seeds, s.games.size(), 9))
	s.phase = FranchiseState.Phase.PLAYOFFS
	assert_bool(s.record_result(s.games.size() - 2, 21, 7)).is_true()
	_menu.refresh()
	var bracket := _menu.get_content().get_node("Bracket")
	assert_object(bracket.get_node_or_null("BracketColumns/SemifinalColumn/Semifinal1")).is_not_null()
	assert_object(bracket.get_node_or_null("BracketColumns/SemifinalColumn/Semifinal2")).is_not_null()
	assert_object(bracket.get_node_or_null("BracketColumns/FinalColumn/Final")).is_not_null()
	assert_str(_texts()).contains("TBD")
	assert_str(_texts()).contains("21")
	_menu.show_tab(FranchiseMenu.Tab.TROPHY)
	assert_str(_texts()).contains("No finished seasons yet")
	s.history.append({"season": 1, "wins": 6, "losses": 1, "ties": 0, "finish": "champion",
		"champion": "wreckers", "seed": 1})
	_menu.refresh()
	assert_str(_texts()).contains("Titles: 1")
	assert_str(_texts()).contains("Season 1: 6-1-0")


func test_sim_mine_opens_quick_sim_watch_game_and_cancel_choices() -> void:
	await _open()
	_start_run()
	_finish_draft()
	_menu.show_tab(FranchiseMenu.Tab.SCHEDULE)
	var g := _menu.session.next_user_game()
	_press("SimMine")
	for btn_name in ["QuickSim", "WatchGame", "SimCancel"]:
		var btn := _menu.find_child(btn_name, true, false) as Button
		assert_object(btn).override_failure_message("missing %s" % btn_name).is_not_null()
		assert_int(btn.focus_mode).is_equal(Control.FOCUS_ALL)
	assert_bool((_menu.find_child("QuickSim", true, false) as Button).has_focus()).is_true()
	for size in [Vector2i(1280, 800), Vector2i(1280, 720)]:
		get_tree().root.size = size
		await get_tree().process_frame
		var viewport_rect := _menu.get_viewport_rect()
		for btn_name in ["QuickSim", "WatchGame", "SimCancel"]:
			var btn := _menu.find_child(btn_name, true, false) as Button
			assert_int(btn.get_theme_font_size(&"font_size")).is_greater_equal(9)
			assert_bool(viewport_rect.encloses(btn.get_global_rect())).is_true()
	_press("SimCancel")
	assert_object(_menu.find_child("QuickSim", true, false)).is_null()
	assert_object(_menu.find_child("WatchGame", true, false)).is_null()
	assert_object(_menu.find_child("SimCancel", true, false)).is_null()
	assert_object(_menu.find_child("SimMine", true, false)).is_not_null()
	assert_bool(bool(_menu.session.state.game(int(g["id"]))["played"])).is_false()


func test_watch_game_launches_cpu_match_and_records_result() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var launched: Array[Match] = []
	_menu.launch_handler = func(m: Match) -> void: launched.append(m)
	var g := _menu.session.next_user_game()
	_press("SimMine")
	_press("WatchGame")
	assert_int(launched.size()).is_equal(1)
	var m := launched[0]
	assert_int(m.human_team).is_equal(-1)
	assert_bool(m.allow_rematch).is_false()
	assert_float(m.heat_d).is_equal_approx(_menu.session.state.heat_d(g), 0.0001)
	assert_int(FranchiseMenu.resume_slot).is_equal(0)
	assert_int(m.team_rosters.size()).is_equal(2)
	assert_int(m.franchise_opponent_bonus).is_equal(_menu.session.state.opponent_rating_bonus(g))
	assert_str(String(m.difficulty)).is_equal("pro")
	m.events = auto_free(EventsScript.new())
	m.auto_start = false
	m.quarter_length_override_sec = 60.0
	add_child(m)
	auto_free(m)
	await get_tree().process_frame
	m.start()
	m.events.match_phase_changed.emit(Phase.GAME_END, Phase.WHISTLE, false)
	var played := _menu.session.state.game(int(g["id"]))
	assert_bool(bool(played["played"])).is_true()
	assert_bool(played.has("box")).is_true()
	var loaded := FranchiseSession.new(_service)
	loaded.load_run(0)
	assert_bool(bool(loaded.state.game(int(g["id"]))["played"])).is_true()


func test_quick_sim_resolves_user_game_immediately() -> void:
	await _open()
	_start_run()
	_finish_draft()
	var g := _menu.session.next_user_game()
	_press("SimMine")
	_press("QuickSim")
	assert_object(_menu.find_child("QuickSim", true, false)).is_null()
	assert_bool(bool(_menu.session.state.game(int(g["id"]))["played"])).is_true()


func test_slots_hub_tabs_and_depth_sides_wrap_around() -> void:
	await _open()
	var slots_first := _menu.find_child("New0", true, false) as Button
	var slots_back := _menu.find_child("Back", true, false) as Button
	assert_object(slots_first.get_node(slots_first.focus_neighbor_top)).is_same(slots_back)
	assert_object(slots_back.get_node(slots_back.focus_neighbor_bottom)).is_same(slots_first)
	_start_run()
	var tabs := _menu.get_tabs().get_children()
	var first := tabs[0] as Button
	var last := tabs[tabs.size() - 1] as Button
	assert_object(first.get_node(first.focus_neighbor_left)).is_same(last)
	assert_object(last.get_node(last.focus_neighbor_right)).is_same(first)
	# The draft room: down on a tab goes to the top of the board, up from there
	# to the Draft tab, and the board wraps top to bottom.
	assert_bool(_menu.in_draft_room()).is_true()
	var rows := _menu.get_draft_room().get_board().get_children()
	var top_row := rows[0].get_child(0) as Button
	var bottom_row := rows[rows.size() - 1].get_child(0) as Button
	var draft_tab := tabs[FranchiseMenu.Tab.DRAFT] as Button
	assert_object(first.get_node(first.focus_neighbor_bottom)).is_same(top_row)
	assert_object(top_row.get_node(top_row.focus_neighbor_top)).is_same(draft_tab)
	assert_object(first.get_node(first.focus_neighbor_top)).is_same(bottom_row)
	assert_object(bottom_row.get_node(bottom_row.focus_neighbor_bottom)).is_same(top_row)
	# Up on a tab goes to the bottom action; down on the bottom action to a tab.
	_menu.show_tab(FranchiseMenu.Tab.SCHEDULE)
	tabs = _menu.get_tabs().get_children()
	first = tabs[0] as Button
	var action := _menu.find_child("Actions", true, false).get_child(0) as Button
	assert_object(first.get_node(first.focus_neighbor_top)).is_same(action)
	assert_object(action.get_node(action.focus_neighbor_bottom)).is_same(first)


func test_the_current_tab_is_chrome_not_a_colour_override() -> void:
	await _open()
	_start_run()
	var current := _menu.get_tabs().get_child(int(_menu.tab)) as Button
	assert_bool(current.button_pressed).is_true()
	assert_bool(current.has_theme_color_override(&"font_color")).is_false()
	assert_bool(_menu.get_tabs().get_child(1).button_pressed).is_false()


func test_roster_tab_handles_empty_roster_mid_draft() -> void:
	await _open()
	_start_run()
	assert_int(_menu.session.state.roster.size()).is_equal(0)
	_menu.show_tab(FranchiseMenu.Tab.ROSTER)
	assert_str(_texts()).contains("Your roster is empty")
	assert_object(_menu.find_child("StatHeader", true, false)).is_null()
	_menu.show_tab(FranchiseMenu.Tab.DEPTH)
	assert_str(_texts()).contains("Draft players first")
	assert_object(_menu.find_child("StatHeader", true, false)).is_null()
	assert_int(_menu.selected_player).is_equal(0)


func test_free_agents_tab_waits_for_the_street_draft() -> void:
	await _open()
	_start_run()
	var s := _menu.session.state
	_menu.show_tab(FranchiseMenu.Tab.FREE_AGENTS)
	assert_str(_texts()).contains("Free agents open up once the draft is done")
	# Even with someone in the pool, Sign stays disabled until the draft ends.
	s.free_agents.append(FranchisePlayer.from_prospect(s.street_draft.unpicked()[0]))
	_menu.show_tab(FranchiseMenu.Tab.FREE_AGENTS)
	assert_bool((_menu.find_child("Sign0", true, false) as Button).disabled).is_true()


func test_draft_pick_keeps_focus_on_draft_board() -> void:
	await _open()
	_start_run()
	var first_id := _menu.draft_row_ids()[0]
	var row := _menu.find_child("Preview%d" % first_id, true, false) as Button
	row.grab_focus()
	_press(row.name)
	# The first A only arms the pick.
	assert_bool(_menu.session.state.active_draft().is_picked(first_id)).is_false()
	assert_int(_menu.get_draft_room().armed_id).is_equal(first_id)
	assert_array(_menu.get_draft_room().get_prompts().get_texts()).contains(["CONFIRM PICK"])
	_press(row.name)
	assert_bool(_menu.session.state.active_draft().is_picked(first_id)).is_true()
	var focus := get_viewport().gui_get_focus_owner() as Button
	assert_object(focus).is_not_null()
	assert_str(String(focus.name)).starts_with("Preview")


func test_moving_off_an_armed_row_disarms_it() -> void:
	await _open()
	_start_run()
	var ids := _menu.draft_row_ids()
	_press("Preview%d" % ids[0])
	assert_int(_menu.get_draft_room().armed_id).is_equal(ids[0])
	(_menu.find_child("Preview%d" % ids[1], true, false) as Button).grab_focus()
	assert_int(_menu.get_draft_room().armed_id).is_equal(-1)
	_press("Preview%d" % ids[1])
	assert_bool(_menu.session.state.active_draft().is_picked(ids[0])).is_false()
	assert_bool(_menu.session.state.active_draft().is_picked(ids[1])).is_false()


func test_leaving_draft_cancels_armed_pick() -> void:
	await _open()
	_start_run()
	var id := _menu.draft_row_ids()[0]
	var row_name := "Preview%d" % id
	var room := _menu.get_draft_room()
	_press(row_name)
	assert_int(room.armed_id).is_equal(id)
	_gui_action(&"ui_cancel")
	assert_int(_menu.tab).is_equal(FranchiseMenu.Tab.SCHEDULE)
	assert_int(room.armed_id).is_equal(-1)
	_menu.show_tab(FranchiseMenu.Tab.DRAFT)
	_press(row_name)
	assert_bool(_menu.session.state.active_draft().is_picked(id)).is_false()
	assert_int(room.armed_id).is_equal(id)
	# Browsing the tab strip also cancels a confirmation.
	(_menu.get_tabs().get_child(FranchiseMenu.Tab.DRAFT) as Button).grab_focus()
	assert_int(room.armed_id).is_equal(-1)
	assert_array(room.get_prompts().get_texts()).contains(["DRAFT"])


func test_draft_keyboard_tab_sorts_before_gui_focus_navigation() -> void:
	await _open()
	_start_run()
	var room := _menu.get_draft_room()
	var focus_name := get_viewport().gui_get_focus_owner().name
	_key_press(KEY_TAB)
	assert_int(room.sort).is_equal(FranchiseDraftRoom.Sort.AGE)
	assert_str(String(get_viewport().gui_get_focus_owner().name)).is_equal(String(focus_name))
	# Holding Tab must neither cycle the sort again nor move focus.
	var repeat := InputEventKey.new()
	repeat.keycode = KEY_TAB
	repeat.pressed = true
	repeat.echo = true
	get_viewport().push_input(repeat)
	assert_int(room.sort).is_equal(FranchiseDraftRoom.Sort.AGE)
	assert_str(String(get_viewport().gui_get_focus_owner().name)).is_equal(String(focus_name))


func test_empty_draft_filter_cannot_scout_hidden_prospect() -> void:
	await _open()
	_start_run()
	var s := _menu.session.state
	var p := s.active_draft().find_prospect(_menu.draft_row_ids()[0])
	# Model a board with only defensive prospects remaining.
	for prospect in s.active_draft().unpicked():
		prospect.archetype = PlayerData.Archetype.BALLHAWK
	var points := s.progress.scout_points
	var scouted := p.scouted_points
	_pad_press(JOY_BUTTON_RIGHT_SHOULDER)
	var room := _menu.get_draft_room()
	assert_array(_menu.draft_row_ids()).is_empty()
	assert_bool(room.get_inspector().visible).is_false()
	assert_int(room.preview_id).is_equal(-1)
	_pad_press(JOY_BUTTON_X)
	_key_press(KEY_R)
	assert_int(s.progress.scout_points).is_equal(points)
	assert_int(p.scouted_points).is_equal(scouted)
	_pad_press(JOY_BUTTON_LEFT_SHOULDER)
	assert_bool(room.get_inspector().visible).is_true()
	assert_int(room.preview_id).is_greater_equal(0)
	_pad_press(JOY_BUTTON_X)
	assert_int(s.progress.scout_points).is_equal(points - s.tuning.scout_cost_per_step)


func _key_press(key: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.pressed = true
	get_viewport().push_input(ev)
	ev = InputEventKey.new()
	ev.keycode = key
	get_viewport().push_input(ev)


func _pad_press(button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	get_viewport().push_input(ev)
	ev = InputEventJoypadButton.new()
	ev.button_index = button
	get_viewport().push_input(ev)


func test_draft_room_pad_shortcuts_scout_sort_filter_and_back() -> void:
	await _open()
	_start_run()
	var room := _menu.get_draft_room()
	var first_id := _menu.draft_row_ids()[0]
	(_menu.find_child("Preview%d" % first_id, true, false) as Button).grab_focus()
	var p := _menu.session.state.active_draft().find_prospect(first_id)
	var points := _menu.session.state.progress.scout_points
	_pad_press(JOY_BUTTON_X)
	assert_int(p.scouted_points).is_equal(1)
	assert_int(_menu.session.state.progress.scout_points).is_less(points)
	_pad_press(JOY_BUTTON_Y)
	assert_int(room.sort).is_equal(FranchiseDraftRoom.Sort.AGE)
	_pad_press(JOY_BUTTON_BACK)
	assert_bool(room.ascending).is_true()
	_pad_press(JOY_BUTTON_RIGHT_SHOULDER)
	assert_int(room.filter).is_equal(FranchiseDraftRoom.Filter.OFFENSE)
	for id in _menu.draft_row_ids():
		assert_bool(_menu.room_tuning.is_offense(_menu.session.state.active_draft().find_prospect(id).archetype)).is_true()
	_pad_press(JOY_BUTTON_RIGHT_SHOULDER)
	assert_int(room.filter).is_equal(FranchiseDraftRoom.Filter.DEFENSE)
	for id in _menu.draft_row_ids():
		assert_bool(_menu.room_tuning.is_defense(_menu.session.state.active_draft().find_prospect(id).archetype)).is_true()
	_pad_press(JOY_BUTTON_LEFT_SHOULDER)
	_pad_press(JOY_BUTTON_LEFT_SHOULDER)
	assert_int(room.filter).is_equal(FranchiseDraftRoom.Filter.ALL)
	assert_str(String(get_viewport().gui_get_focus_owner().name)).starts_with("Preview")
	_gui_action(&"ui_cancel")
	assert_int(_menu.tab).is_equal(FranchiseMenu.Tab.SCHEDULE)
	assert_bool(_menu.in_draft_room()).is_false()


func test_draft_room_pills_tiers_and_zones() -> void:
	await _open()
	_start_run()
	var tune := _menu.room_tuning
	assert_array(tune.validate()).is_empty()
	assert_object(tune.tier_color(tune.elite_min)).is_equal(tune.elite_color)
	assert_object(tune.tier_color(tune.good_min)).is_equal(tune.good_color)
	assert_object(tune.tier_color(tune.good_min - 1)).is_equal(tune.low_color)
	# Every pill has the same width, whatever its text.
	var widths := {}
	for row in _menu.get_draft_room().get_board().get_children():
		var pill := row.find_child("type", true, false).get_child(0) as Control
		widths[roundi(pill.custom_minimum_size.x)] = true
	assert_int(widths.size()).is_equal(1)
	for dimensions in [Vector2i(1280, 800), Vector2i(1280, 720)]:
		get_tree().root.size = dimensions
		await get_tree().process_frame
		await get_tree().process_frame
		var room := _menu.get_draft_room()
		var bar := room.find_child("BroadcastBar", true, false) as Control
		var list := room.find_child("ListPanel", true, false) as Control
		var card := room.get_inspector()
		for zone: Control in [bar, list, card, room.get_prompts()]:
			assert_bool(_menu.get_viewport_rect().encloses(zone.get_global_rect())).is_true()
		assert_float(bar.size.y / float(dimensions.y)).is_between(0.09, 0.16)
		assert_float(list.size.x / card.size.x).is_between(1.3, 1.9)
		_assert_min_font(room)


func _assert_min_font(node: Node) -> void:
	for child in node.get_children():
		if child is Label and (child as Label).is_visible_in_tree() and (child as Label).text != "":
			assert_int((child as Label).get_theme_font_size(&"font_size")).is_greater_equal(9)
		_assert_min_font(child)
