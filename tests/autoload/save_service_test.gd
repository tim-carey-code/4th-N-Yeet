# Tests for the SaveService autoload (scripts/autoload/save_service.gd).
# Each test uses its own SaveService node, Events bus, config and save folder
# in user://, so it never touches real saves or the real Events autoload.
extends GdUnitTestSuite

const SaveServiceScript := preload("res://scripts/autoload/save_service.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const CONFIG_FILE := "user://test_save_config.tres"
const SAVE_DIR := "user://test_saves"

var _service: Node
var _bus: Node
var _completed: Array[int] = []
var _failed: Array = []


func before_test() -> void:
	var cfg := SaveConfig.new()
	cfg.slot_count = 3
	ResourceSaver.save(cfg, CONFIG_FILE)
	_clear_dir()
	_completed.clear()
	_failed.clear()
	_bus = EventsScript.new()
	_bus.save_completed.connect(func(slot: int) -> void: _completed.append(slot))
	_bus.save_failed.connect(func(slot: int, err: int) -> void: _failed.append([slot, err]))
	_service = _make_service()


func after_test() -> void:
	_service.free()
	_bus.free()
	_clear_dir()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CONFIG_FILE))


func _clear_dir() -> void:
	var dir := ProjectSettings.globalize_path(SAVE_DIR)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func _make_service() -> Node:
	var node: Node = SaveServiceScript.new()
	node.events = _bus
	node.config_path = CONFIG_FILE
	node.save_dir = SAVE_DIR
	node.load_config()
	return node


func _write_raw(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _sample() -> Dictionary:
	return {
		"team": "wreckers",
		"season": 2,
		"cash": 1250.5,
		"roster": [{"name": "A. Player", "speed": 84, "tags": ["fast", &"hands"]}],
		"flags": {"tutorial_done": true, "nothing": null},
	}


func test_slot_count_comes_from_config() -> void:
	assert_int(_service.get_slot_count()).is_equal(3)
	assert_bool(_service.is_valid_slot(2)).is_true()
	assert_bool(_service.is_valid_slot(3)).is_false()
	assert_bool(_service.is_valid_slot(-1)).is_false()


func test_shipped_config_has_three_slots() -> void:
	var cfg := load(SaveServiceScript.CONFIG_PATH) as SaveConfig
	assert_object(cfg).is_not_null()
	assert_int(cfg.slot_count).is_equal(3)


func test_save_and_load_round_trip_keeps_types() -> void:
	assert_int(_service.save_slot(1, _sample())).is_equal(OK)
	var fresh: Node = _make_service()
	var data: Dictionary = fresh.load_slot(1)
	fresh.free()
	assert_str(data["team"]).is_equal("wreckers")
	assert_that(typeof(data["season"])).is_equal(TYPE_INT)
	assert_int(data["season"]).is_equal(2)
	assert_float(data["cash"]).is_equal(1250.5)
	assert_int(data["roster"][0]["speed"]).is_equal(84)
	assert_array(data["roster"][0]["tags"]).is_equal(["fast", "hands"])
	assert_bool(data["flags"]["tutorial_done"]).is_true()
	assert_that(data["flags"]["nothing"]).is_null()


func test_save_emits_completed() -> void:
	_service.save_slot(0, _sample())
	assert_array(_completed).is_equal([0])
	assert_array(_failed).is_empty()


func test_file_has_version_and_time() -> void:
	_service.save_slot(0, _sample())
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_DIR + "/slot_0.json"))
	assert_int(int(parsed["version"])).is_equal(SaveServiceScript.FORMAT_VERSION)
	assert_int(int(parsed["saved_at"])).is_greater(0)


func test_invalid_slot_fails_and_emits_failed() -> void:
	assert_int(_service.save_slot(3, _sample())).is_equal(ERR_INVALID_PARAMETER)
	assert_array(_failed).is_equal([[3, ERR_INVALID_PARAMETER]])
	assert_dict(_service.load_slot(-1)).is_empty()


func test_data_json_cannot_keep_is_refused() -> void:
	for bad: Dictionary in [{"pos": Vector3.ONE}, {"obj": Node.new()}, {1: "int key"}, {"x": NAN}]:
		assert_int(_service.save_slot(0, bad)).is_equal(ERR_INVALID_DATA)
		if bad.has("obj"):
			bad["obj"].free()
	assert_bool(_service.slot_exists(0)).is_false()


func test_empty_slot_loads_empty() -> void:
	assert_bool(_service.slot_exists(2)).is_false()
	assert_dict(_service.load_slot(2)).is_empty()


func test_second_save_keeps_a_backup() -> void:
	_service.save_slot(0, {"season": 1})
	_service.save_slot(0, {"season": 2})
	assert_bool(FileAccess.file_exists(SAVE_DIR + "/slot_0.json.bak")).is_true()
	assert_bool(FileAccess.file_exists(SAVE_DIR + "/slot_0.json.tmp")).is_false()
	assert_int(_service.load_slot(0)["season"]).is_equal(2)


func test_corrupt_main_file_falls_back_to_backup() -> void:
	_service.save_slot(0, {"season": 1})
	_service.save_slot(0, {"season": 2})
	_write_raw(SAVE_DIR + "/slot_0.json", "{ this is not json")
	assert_int(_service.load_slot(0)["season"]).is_equal(1)


func test_corrupt_file_with_no_backup_loads_empty() -> void:
	_write_raw(SAVE_DIR + "/slot_1.json", "\u0000\u0001 garbage")
	assert_dict(_service.load_slot(1)).is_empty()
	_write_raw(SAVE_DIR + "/slot_1.json", "[1, 2, 3]")
	assert_dict(_service.load_slot(1)).is_empty()
	_write_raw(SAVE_DIR + "/slot_1.json", "{\"data\": {}}")
	assert_dict(_service.load_slot(1)).is_empty()


func test_list_slots_reports_every_slot() -> void:
	_service.save_slot(1, _sample())
	var slots: Array[Dictionary] = _service.list_slots()
	assert_int(slots.size()).is_equal(3)
	assert_bool(slots[0]["exists"]).is_false()
	assert_bool(slots[1]["exists"]).is_true()
	assert_int(slots[1]["version"]).is_equal(SaveServiceScript.FORMAT_VERSION)
	assert_int(slots[1]["saved_at"]).is_greater(0)
	assert_bool(slots[2]["exists"]).is_false()


func test_delete_slot_removes_file_and_backup() -> void:
	_service.save_slot(2, {"a": 1})
	_service.save_slot(2, {"a": 2})
	assert_int(_service.delete_slot(2)).is_equal(OK)
	assert_bool(_service.slot_exists(2)).is_false()
	assert_dict(_service.load_slot(2)).is_empty()


func test_migrations_run_in_order() -> void:
	_service.save_slot(0, {"season": 4})
	var newer: Node = _make_service()
	newer.format_version = 3
	newer.register_migration(1, func(d: Dictionary) -> Dictionary:
		d["season_number"] = d["season"]
		d.erase("season")
		return d)
	newer.register_migration(2, func(d: Dictionary) -> Dictionary:
		d["season_number"] += 1
		return d)
	var data: Dictionary = newer.load_slot(0)
	assert_dict(data).is_equal({"season_number": 5})
	newer.free()


func test_missing_migration_loads_empty() -> void:
	_service.save_slot(0, {"season": 4})
	var newer: Node = _make_service()
	newer.format_version = 2
	assert_dict(newer.load_slot(0)).is_empty()
	newer.free()


func test_save_from_a_newer_version_is_not_loaded() -> void:
	var newer: Node = _make_service()
	newer.format_version = SaveServiceScript.FORMAT_VERSION + 1
	newer.save_slot(0, {"season": 9})
	newer.free()
	assert_dict(_service.load_slot(0)).is_empty()


func test_missing_config_means_no_slots() -> void:
	var broken: Node = SaveServiceScript.new()
	broken.events = _bus
	broken.config_path = "user://no_such_config.tres"
	broken.save_dir = SAVE_DIR
	broken.load_config()
	assert_int(broken.get_slot_count()).is_equal(0)
	assert_int(broken.save_slot(0, {})).is_equal(ERR_INVALID_PARAMETER)
	broken.free()


# --- Save robustness (Lead Engineer review on PR #45) ---

func _main_path(slot: int) -> String:
	return SAVE_DIR.path_join("slot_%d.json" % slot)


func _file_text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func test_corrupt_main_never_overwrites_a_good_backup() -> void:
	_service.save_slot(0, {"season": 1})
	_service.save_slot(0, {"season": 2})
	_write_raw(_main_path(0), "{trunc")
	assert_int(_service.load_slot(0)["season"]).is_equal(1)
	assert_int(_service.save_slot(0, {"season": 3})).is_equal(OK)
	# The good backup survived; the corrupt file was set aside, not rotated in.
	assert_str(_file_text(_main_path(0) + ".bak")).contains("\"season\": 1")
	assert_str(_file_text(_main_path(0) + ".corrupt")).is_equal("{trunc")
	assert_int(_service.load_slot(0)["season"]).is_equal(3)


func test_newer_version_save_is_never_overwritten() -> void:
	var newer: Node = _make_service()
	newer.format_version = SaveServiceScript.FORMAT_VERSION + 1
	newer.save_slot(0, {"season": 9})
	newer.free()
	var before := _file_text(_main_path(0))
	_completed.clear()
	assert_int(_service.save_slot(0, {"season": 1})).is_equal(ERR_ALREADY_EXISTS)
	assert_int(_service.save_slot(0, {"season": 1})).is_equal(ERR_ALREADY_EXISTS)
	assert_str(_file_text(_main_path(0))).is_equal(before)
	assert_bool(FileAccess.file_exists(_main_path(0) + ".bak")).is_false()
	assert_array(_completed).is_empty()
	assert_array(_failed).has_size(2)


func test_newer_version_in_backup_also_blocks_overwrite() -> void:
	var newer: Node = _make_service()
	newer.format_version = SaveServiceScript.FORMAT_VERSION + 1
	newer.save_slot(0, {"season": 9})
	newer.free()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(_main_path(0)),
		ProjectSettings.globalize_path(_main_path(0) + ".bak"))
	assert_int(_service.save_slot(0, {"season": 1})).is_equal(ERR_ALREADY_EXISTS)


func test_slot_status_covers_every_case() -> void:
	var S := SaveServiceScript.SlotStatus
	assert_int(_service.get_slot_status(0)).is_equal(S.EMPTY)
	_service.save_slot(0, {"season": 1})
	assert_int(_service.get_slot_status(0)).is_equal(S.OK)
	_write_raw(_main_path(1), "not json")
	assert_int(_service.get_slot_status(1)).is_equal(S.CORRUPT)
	var newer: Node = _make_service()
	newer.format_version = SaveServiceScript.FORMAT_VERSION + 1
	newer.save_slot(2, {"season": 9})
	assert_int(_service.get_slot_status(2)).is_equal(S.NEWER)
	# Seen from a build one version ahead with no migration, slot 0 needs one.
	assert_int(newer.get_slot_status(0)).is_equal(S.NEEDS_MIGRATION)
	newer.register_migration(SaveServiceScript.FORMAT_VERSION, func(d: Dictionary) -> Dictionary: return d)
	assert_int(newer.get_slot_status(0)).is_equal(S.OK)
	newer.free()
	var statuses: Array = _service.list_slots().map(func(e: Dictionary) -> int: return e["status"])
	assert_array(statuses).is_equal([S.OK, S.CORRUPT, S.NEWER])


func test_failed_write_keeps_the_previous_save() -> void:
	_service.save_slot(0, {"season": 1})
	# A folder where the temp file goes makes opening it for writing fail.
	var tmp := ProjectSettings.globalize_path(_main_path(0) + ".tmp")
	DirAccess.make_dir_absolute(tmp)
	assert_int(_service.save_slot(0, {"season": 2})).is_not_equal(OK)
	DirAccess.remove_absolute(tmp)
	assert_int(_service.load_slot(0)["season"]).is_equal(1)
	assert_bool(DirAccess.dir_exists_absolute(tmp) or FileAccess.file_exists(_main_path(0) + ".tmp")).is_false()
	assert_array(_failed).has_size(1)


func test_newer_save_with_a_changed_layout_is_never_overwritten() -> void:
	# A future format may not have "data"; only its version tells us it's newer.
	var text := '{"version": %d, "payload": {"season": 9}}' % (SaveServiceScript.FORMAT_VERSION + 1)
	_write_raw(_main_path(0), text)
	assert_int(_service.get_slot_status(0)).is_equal(SaveServiceScript.SlotStatus.NEWER)
	assert_int(_service.save_slot(0, {"season": 1})).is_equal(ERR_ALREADY_EXISTS)
	assert_str(_file_text(_main_path(0))).is_equal(text)


func test_newer_backup_marks_the_slot_newer() -> void:
	var newer: Node = _make_service()
	newer.format_version = SaveServiceScript.FORMAT_VERSION + 1
	newer.save_slot(0, {"season": 9})
	newer.free()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(_main_path(0)),
		ProjectSettings.globalize_path(_main_path(0) + ".bak"))
	_service.format_version = SaveServiceScript.FORMAT_VERSION
	_write_raw(_main_path(0), '{"version": 1, "saved_at": 0, "data": {"season": 1}}')
	# Main loads, but the slot can't be saved over, so a load screen must say so.
	assert_int(_service.get_slot_status(0)).is_equal(SaveServiceScript.SlotStatus.NEWER)


func test_list_slots_exists_matches_files_on_disk() -> void:
	_write_raw(_main_path(1), "not json")
	var slots: Array[Dictionary] = _service.list_slots()
	assert_bool(slots[1]["exists"]).is_true()
	assert_int(slots[1]["status"]).is_equal(SaveServiceScript.SlotStatus.CORRUPT)
	assert_bool(slots[0]["exists"]).is_false()
