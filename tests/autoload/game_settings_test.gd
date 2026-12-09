# Tests for the GameSettings autoload (scripts/autoload/game_settings.gd).
# Each test uses its own GameSettings node, Events bus, defaults file and
# settings file in user://, so it never touches the real settings or the real
# Events autoload (and so never reaches services that listen to it).
extends GdUnitTestSuite

const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const DEFAULTS_FILE := "user://test_settings_defaults.tres"
const SETTINGS_FILE := "user://test_settings.cfg"

var _settings: Node
var _bus: Node
var _changes: Array = []
var _reloads := 0


func before_test() -> void:
	var defaults := SettingsDefaults.new()
	defaults.values = {
		&"audio": {&"master_volume": 1.0, &"music_volume": 0.8},
		&"gameplay": {&"difficulty": &"pro", &"quarter_minutes": 3, &"yeet_meter": true},
	}
	defaults.limits = {
		&"audio": {&"master_volume": {"min": 0.0, "max": 1.0}, &"music_volume": {"min": 0.0, "max": 1.0}},
		&"gameplay": {&"difficulty": {"options": [&"rookie", &"pro", &"legend"]}, &"quarter_minutes": {"min": 2, "max": 5}},
	}
	ResourceSaver.save(defaults, DEFAULTS_FILE)
	_remove(SETTINGS_FILE)
	_changes.clear()
	_reloads = 0
	_bus = EventsScript.new()
	_bus.setting_changed.connect(_on_setting_changed)
	_bus.settings_reloaded.connect(_on_settings_reloaded)
	_settings = _make_settings()


func after_test() -> void:
	_settings.free()
	_bus.free()
	_remove(SETTINGS_FILE)
	_remove(DEFAULTS_FILE)


func _remove(path: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _make_settings(defaults_path := DEFAULTS_FILE) -> Node:
	var node: Node = GameSettingsScript.new()
	node.events = _bus
	node.defaults_path = defaults_path
	node.settings_path = SETTINGS_FILE
	node.load_settings()
	return node


func _write_cfg(entries: Dictionary) -> void:
	var file := ConfigFile.new()
	for section: String in entries:
		for key: String in entries[section]:
			file.set_value(section, key, entries[section][key])
	file.save(SETTINGS_FILE)


func _on_setting_changed(section: StringName, key: StringName, value: Variant) -> void:
	_changes.append([section, key, value])


func _on_settings_reloaded() -> void:
	_reloads += 1


func test_returns_defaults_with_no_file() -> void:
	assert_float(_settings.get_value(&"audio", &"music_volume")).is_equal(0.8)
	assert_str(_settings.get_value(&"gameplay", &"difficulty")).is_equal("pro")
	assert_bool(_settings.get_value(&"gameplay", &"yeet_meter")).is_true()


func test_load_emits_settings_reloaded_not_setting_changed() -> void:
	assert_int(_reloads).is_equal(1)
	_write_cfg({"audio": {"music_volume": 0.3}})
	_settings.load_settings()
	assert_int(_reloads).is_equal(2)
	assert_array(_changes).is_empty()


func test_set_value_changes_value_and_emits() -> void:
	assert_bool(_settings.set_value(&"audio", &"music_volume", 0.5)).is_true()
	assert_float(_settings.get_value(&"audio", &"music_volume")).is_equal(0.5)
	assert_array(_changes).is_equal([[&"audio", &"music_volume", 0.5]])


func test_setting_the_same_value_does_not_emit() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.8)
	assert_array(_changes).is_empty()
	assert_bool(_settings.has_unsaved_changes()).is_false()


func test_unknown_key_is_rejected() -> void:
	assert_bool(_settings.has_setting(&"audio", &"nope")).is_false()
	assert_bool(_settings.set_value(&"audio", &"nope", 1.0)).is_false()
	assert_array(_changes).is_empty()


func test_wrong_type_is_rejected() -> void:
	assert_bool(_settings.set_value(&"gameplay", &"yeet_meter", "yes")).is_false()
	assert_bool(_settings.get_value(&"gameplay", &"yeet_meter")).is_true()


func test_int_is_accepted_for_a_float_setting() -> void:
	assert_bool(_settings.set_value(&"audio", &"master_volume", 0)).is_true()
	assert_that(typeof(_settings.get_value(&"audio", &"master_volume"))).is_equal(TYPE_FLOAT)


func test_non_whole_float_is_rejected_for_an_int_setting() -> void:
	assert_bool(_settings.set_value(&"gameplay", &"quarter_minutes", 4.5)).is_false()
	assert_bool(_settings.set_value(&"gameplay", &"quarter_minutes", 4.0)).is_true()
	assert_that(_settings.get_value(&"gameplay", &"quarter_minutes")).is_equal(4)


func test_string_is_accepted_for_a_string_name_setting() -> void:
	assert_bool(_settings.set_value(&"gameplay", &"difficulty", "legend")).is_true()
	assert_that(typeof(_settings.get_value(&"gameplay", &"difficulty"))).is_equal(TYPE_STRING_NAME)


func test_out_of_range_numbers_are_rejected() -> void:
	for bad: float in [50.0, -1.0, 1.01, NAN, INF, -INF]:
		assert_bool(_settings.set_value(&"audio", &"master_volume", bad)).is_false()
	assert_bool(_settings.set_value(&"gameplay", &"quarter_minutes", 1)).is_false()
	assert_bool(_settings.set_value(&"gameplay", &"quarter_minutes", 6)).is_false()
	assert_float(_settings.get_value(&"audio", &"master_volume")).is_equal(1.0)
	assert_int(_settings.get_value(&"gameplay", &"quarter_minutes")).is_equal(3)
	assert_array(_changes).is_empty()


func test_limits_are_inclusive() -> void:
	assert_bool(_settings.set_value(&"audio", &"master_volume", 0.0)).is_true()
	assert_bool(_settings.set_value(&"gameplay", &"quarter_minutes", 5)).is_true()
	assert_bool(_settings.set_value(&"gameplay", &"quarter_minutes", 2)).is_true()


func test_value_not_in_options_is_rejected() -> void:
	assert_bool(_settings.set_value(&"gameplay", &"difficulty", &"godlike")).is_false()
	assert_str(_settings.get_value(&"gameplay", &"difficulty")).is_equal("pro")


func test_load_replaces_out_of_range_values_with_defaults() -> void:
	_write_cfg({
		"audio": {"master_volume": 50.0, "music_volume": NAN},
		"gameplay": {"quarter_minutes": -2, "difficulty": "godlike"},
	})
	var reloaded := _make_settings()
	assert_float(reloaded.get_value(&"audio", &"master_volume")).is_equal(1.0)
	assert_float(reloaded.get_value(&"audio", &"music_volume")).is_equal(0.8)
	assert_int(reloaded.get_value(&"gameplay", &"quarter_minutes")).is_equal(3)
	assert_str(reloaded.get_value(&"gameplay", &"difficulty")).is_equal("pro")
	reloaded.free()


func test_every_change_is_saved_without_calling_save() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.25)
	assert_bool(_settings.has_unsaved_changes()).is_false()
	var reloaded := _make_settings()
	assert_float(reloaded.get_value(&"audio", &"music_volume")).is_equal(0.25)
	reloaded.free()


func test_quick_changes_in_the_tree_are_written_once_after_the_delay() -> void:
	var node: Node = auto_free(GameSettingsScript.new())
	node.events = _bus
	node.defaults_path = DEFAULTS_FILE
	node.settings_path = SETTINGS_FILE
	node.save_delay = 0.2
	add_child(node)
	for v: float in [0.1, 0.2, 0.3]:
		node.set_value(&"audio", &"music_volume", v)
	# Nothing written yet: the slider is still moving.
	assert_bool(FileAccess.file_exists(SETTINGS_FILE)).is_false()
	assert_bool(node.has_unsaved_changes()).is_true()
	await await_millis(400)
	assert_bool(node.has_unsaved_changes()).is_false()
	var file := ConfigFile.new()
	assert_int(file.load(SETTINGS_FILE)).is_equal(OK)
	assert_float(file.get_value("audio", "music_volume")).is_equal(0.3)


func test_flush_writes_pending_changes_at_once() -> void:
	var node: Node = auto_free(GameSettingsScript.new())
	node.events = _bus
	node.defaults_path = DEFAULTS_FILE
	node.settings_path = SETTINGS_FILE
	node.save_delay = 60.0
	add_child(node)
	node.set_value(&"audio", &"music_volume", 0.6)
	assert_bool(FileAccess.file_exists(SETTINGS_FILE)).is_false()
	node.flush()
	assert_bool(node.has_unsaved_changes()).is_false()
	var file := ConfigFile.new()
	assert_int(file.load(SETTINGS_FILE)).is_equal(OK)
	assert_float(file.get_value("audio", "music_volume")).is_equal(0.6)


func test_values_survive_save_and_load() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.25)
	_settings.set_value(&"gameplay", &"quarter_minutes", 5)
	_settings.set_value(&"gameplay", &"difficulty", &"legend")
	assert_int(_settings.save_settings()).is_equal(OK)
	assert_bool(_settings.has_unsaved_changes()).is_false()

	var reloaded := _make_settings()
	assert_float(reloaded.get_value(&"audio", &"music_volume")).is_equal(0.25)
	assert_int(reloaded.get_value(&"gameplay", &"quarter_minutes")).is_equal(5)
	assert_str(reloaded.get_value(&"gameplay", &"difficulty")).is_equal("legend")
	reloaded.free()


func test_file_has_a_version_and_only_changed_values() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.25)
	_settings.save_settings()
	var file := ConfigFile.new()
	assert_int(file.load(SETTINGS_FILE)).is_equal(OK)
	assert_int(file.get_value("_meta", "version")).is_equal(GameSettingsScript.FILE_VERSION)
	assert_float(file.get_value("audio", "music_volume")).is_equal(0.25)
	assert_bool(file.has_section_key("audio", "master_volume")).is_false()


func test_load_ignores_unknown_keys_and_wrong_types() -> void:
	_write_cfg({
		"audio": {"music_volume": 0.3, "removed_in_an_update": 1.0},
		"old_section": {"thing": 1},
		"gameplay": {"yeet_meter": "corrupt"},
	})
	var reloaded := _make_settings()
	assert_float(reloaded.get_value(&"audio", &"music_volume")).is_equal(0.3)
	assert_bool(reloaded.get_value(&"gameplay", &"yeet_meter")).is_true()
	assert_bool(reloaded.has_setting(&"old_section", &"thing")).is_false()
	reloaded.free()


func test_corrupt_file_falls_back_to_defaults() -> void:
	var file := FileAccess.open(SETTINGS_FILE, FileAccess.WRITE)
	file.store_string("this is [not a config file\n\u0001\u0002 = = =\n[audio\nmusic_volume=")
	file.close()
	_reloads = 0
	var reloaded := _make_settings()
	assert_int(_reloads).is_equal(1)
	assert_float(reloaded.get_value(&"audio", &"music_volume")).is_equal(0.8)
	assert_bool(reloaded.get_value(&"gameplay", &"yeet_meter")).is_true()
	# The game can still change and save settings afterwards.
	assert_bool(reloaded.set_value(&"audio", &"music_volume", 0.4)).is_true()
	assert_int(reloaded.save_settings()).is_equal(OK)
	reloaded.free()


func test_file_from_a_newer_version_uses_defaults() -> void:
	_write_cfg({
		"_meta": {"version": GameSettingsScript.FILE_VERSION + 1},
		"audio": {"music_volume": 0.3},
	})
	var reloaded := _make_settings()
	assert_float(reloaded.get_value(&"audio", &"music_volume")).is_equal(0.8)
	reloaded.free()


func test_missing_defaults_file_does_not_crash() -> void:
	var broken := _make_settings("user://no_such_defaults.tres")
	assert_array(broken.get_sections()).is_empty()
	assert_bool(broken.set_value(&"audio", &"music_volume", 0.5)).is_false()
	broken.free()


func test_save_to_unwritable_path_returns_an_error() -> void:
	_settings.settings_path = "user://no_such_folder/settings.cfg"
	_settings.set_value(&"audio", &"music_volume", 0.5)
	assert_int(_settings.save_settings()).is_not_equal(OK)
	assert_bool(_settings.has_unsaved_changes()).is_true()


func test_reset_section_restores_defaults_and_emits() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.1)
	_settings.set_value(&"gameplay", &"quarter_minutes", 4)
	_changes.clear()
	_settings.reset_section(&"audio")
	assert_float(_settings.get_value(&"audio", &"music_volume")).is_equal(0.8)
	assert_int(_settings.get_value(&"gameplay", &"quarter_minutes")).is_equal(4)
	assert_array(_changes).is_equal([[&"audio", &"music_volume", 0.8]])
	assert_int(_reloads).is_equal(1)


func test_reset_all_restores_every_default() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.1)
	_settings.set_value(&"gameplay", &"yeet_meter", false)
	_settings.reset_all()
	assert_float(_settings.get_value(&"audio", &"music_volume")).is_equal(0.8)
	assert_bool(_settings.get_value(&"gameplay", &"yeet_meter")).is_true()


func test_lists_sections_and_keys() -> void:
	assert_array(_settings.get_sections()).contains_exactly_in_any_order([&"audio", &"gameplay"])
	assert_array(_settings.get_keys(&"audio")).contains_exactly_in_any_order([&"master_volume", &"music_volume"])


func test_shipped_defaults_load_and_fit_their_limits() -> void:
	var defaults := load(GameSettingsScript.DEFAULTS_PATH) as SettingsDefaults
	assert_object(defaults).is_not_null()
	for bus in ["master", "music", "sfx", "announcer", "crowd", "ui"]:
		var key := StringName(bus + "_volume")
		assert_bool(defaults.values[&"audio"].has(key)).is_true()
		var rule: Dictionary = defaults.limits[&"audio"][key]
		assert_float(defaults.values[&"audio"][key]).is_between(rule["min"], rule["max"])


func test_shipped_defaults_limit_quarter_length_to_2_to_5_minutes() -> void:
	# Pins data/settings/default_settings.tres to the GDD (docs/gdd/03, issue #60).
	var shipped := load("res://data/settings/default_settings.tres") as SettingsDefaults
	assert_int(shipped.values[&"gameplay"][&"quarter_minutes"]).is_equal(3)
	assert_dict(shipped.limits[&"gameplay"][&"quarter_minutes"]).is_equal({"min": 2, "max": 5})


func test_shipped_camera_defaults_and_round_trip() -> void:
	var shipped := load("res://data/settings/default_settings.tres") as SettingsDefaults
	assert_str(String(shipped.values[&"camera"][&"distance"])).is_equal("standard")
	assert_str(String(shipped.values[&"camera"][&"follow_mode"])).is_equal("field")
	var node: Node = auto_free(GameSettingsScript.new())
	node.events = _bus
	node.defaults_path = GameSettingsScript.DEFAULTS_PATH
	node.settings_path = SETTINGS_FILE
	node.load_settings()
	assert_bool(node.set_value(&"camera", &"distance", &"wide")).is_true()
	assert_bool(node.set_value(&"camera", &"follow_mode", &"sideways")).is_false()
	assert_int(node.save_settings()).is_equal(OK)
	node.load_settings()
	assert_str(String(node.get_value(&"camera", &"distance"))).is_equal("wide")
	assert_str(String(node.get_value(&"camera", &"follow_mode"))).is_equal("field")
