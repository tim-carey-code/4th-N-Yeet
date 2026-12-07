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
