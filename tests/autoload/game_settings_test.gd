# Tests for the GameSettings autoload (scripts/autoload/game_settings.gd).
# Each test uses its own GameSettings node, defaults file and settings file in
# user://, so it never touches the player's real settings.
extends GdUnitTestSuite

const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const DEFAULTS_FILE := "user://test_settings_defaults.tres"
const SETTINGS_FILE := "user://test_settings.cfg"

var _settings: Node
var _changes: Array = []


func before_test() -> void:
	var defaults := SettingsDefaults.new()
	defaults.values = {
		"audio": {"master_volume": 1.0, "music_volume": 0.8},
		"gameplay": {"difficulty": &"pro", "quarter_minutes": 3, "yeet_meter": true},
	}
	ResourceSaver.save(defaults, DEFAULTS_FILE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	_changes.clear()
	Events.setting_changed.connect(_on_setting_changed)
	_settings = _make_settings()


func after_test() -> void:
	Events.setting_changed.disconnect(_on_setting_changed)
	_settings.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DEFAULTS_FILE))


func _make_settings() -> Node:
	var node: Node = GameSettingsScript.new()
	node.defaults_path = DEFAULTS_FILE
	node.settings_path = SETTINGS_FILE
	node.load_settings()
	return node


func _on_setting_changed(section: StringName, key: StringName, value: Variant) -> void:
	_changes.append([section, key, value])


func test_returns_defaults_with_no_file() -> void:
	assert_float(_settings.get_value(&"audio", &"music_volume")).is_equal(0.8)
	assert_str(_settings.get_value(&"gameplay", &"difficulty")).is_equal("pro")
	assert_bool(_settings.get_value(&"gameplay", &"yeet_meter")).is_true()


func test_set_value_changes_value_and_emits() -> void:
	assert_bool(_settings.set_value(&"audio", &"music_volume", 0.5)).is_true()
	assert_float(_settings.get_value(&"audio", &"music_volume")).is_equal(0.5)
	assert_array(_changes).is_equal([[&"audio", &"music_volume", 0.5]])
	assert_bool(_settings.has_unsaved_changes()).is_true()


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
	var file := ConfigFile.new()
	file.set_value("audio", "music_volume", 0.3)
	file.set_value("audio", "removed_in_an_update", 1.0)
	file.set_value("old_section", "thing", 1)
	file.set_value("gameplay", "yeet_meter", "corrupt")
	file.save(SETTINGS_FILE)

	var reloaded := _make_settings()
	assert_float(reloaded.get_value(&"audio", &"music_volume")).is_equal(0.3)
	assert_bool(reloaded.get_value(&"gameplay", &"yeet_meter")).is_true()
	assert_bool(reloaded.has_setting(&"old_section", &"thing")).is_false()
	reloaded.free()


func test_reset_section_restores_defaults_and_emits() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.1)
	_settings.set_value(&"gameplay", &"quarter_minutes", 7)
	_changes.clear()
	_settings.reset_section(&"audio")
	assert_float(_settings.get_value(&"audio", &"music_volume")).is_equal(0.8)
	assert_int(_settings.get_value(&"gameplay", &"quarter_minutes")).is_equal(7)
	assert_array(_changes).is_equal([[&"audio", &"music_volume", 0.8]])


func test_reset_all_restores_every_default() -> void:
	_settings.set_value(&"audio", &"music_volume", 0.1)
	_settings.set_value(&"gameplay", &"yeet_meter", false)
	_settings.reset_all()
	assert_float(_settings.get_value(&"audio", &"music_volume")).is_equal(0.8)
	assert_bool(_settings.get_value(&"gameplay", &"yeet_meter")).is_true()


func test_lists_sections_and_keys() -> void:
	assert_array(_settings.get_sections()).contains_exactly_in_any_order([&"audio", &"gameplay"])
	assert_array(_settings.get_keys(&"audio")).contains_exactly_in_any_order([&"master_volume", &"music_volume"])


func test_shipped_defaults_load() -> void:
	var defaults := load(GameSettingsScript.DEFAULTS_PATH) as SettingsDefaults
	assert_object(defaults).is_not_null()
	for bus in ["master", "music", "sfx", "announcer", "crowd", "ui"]:
		assert_bool((defaults.values["audio"] as Dictionary).has(bus + "_volume")).is_true()
