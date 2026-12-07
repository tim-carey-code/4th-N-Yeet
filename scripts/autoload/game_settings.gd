extends Node
## Player options (autoload "GameSettings").
##
## Every option has a section, a key and a default from a SettingsDefaults
## resource in data/settings/. The player's changes are saved to a config file
## in user:// (docs/gdd/12-pause-menu-and-options.md). Systems read options with
## get_value() and react to Events.setting_changed, so a change applies at once.
##
## Only keys that have a default can be set. Values of the wrong type, and keys
## that no longer exist after an update, are ignored when the file is loaded.

const DEFAULTS_PATH := "res://data/settings/default_settings.tres"
const SETTINGS_PATH := "user://settings.cfg"
## Bumped when the file layout changes, so a later load can migrate it.
const FILE_VERSION := 1
const META_SECTION := "_meta"

var defaults_path: String = DEFAULTS_PATH
var settings_path: String = SETTINGS_PATH

var _defaults: Dictionary = {}
## Player overrides only: section -> { key -> value }.
var _values: Dictionary = {}
var _dirty := false


func _ready() -> void:
	load_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _dirty:
			save_settings()


## Loads defaults and the player's saved file. Missing file means all defaults.
func load_settings() -> void:
	_load_defaults()
	_values.clear()
	_dirty = false
	var file := ConfigFile.new()
	var err := file.load(settings_path)
	if err == OK:
		for section: String in file.get_sections():
			if section == META_SECTION:
				continue
			for key: String in file.get_section_keys(section):
				_store(StringName(section), StringName(key), file.get_value(section, key))
	elif err != ERR_FILE_NOT_FOUND:
		push_warning("GameSettings: could not read %s (error %d), using defaults" % [settings_path, err])
	Events.settings_reloaded.emit()


## Writes the player's changes to disk. Returns OK or the file error.
func save_settings() -> Error:
	var file := ConfigFile.new()
	file.set_value(META_SECTION, "version", FILE_VERSION)
	for section: StringName in _values:
		var keys: Dictionary = _values[section]
		for key: StringName in keys:
			file.set_value(section, key, keys[key])
	var err := file.save(settings_path)
	if err == OK:
		_dirty = false
	else:
		push_error("GameSettings: could not save %s (error %d)" % [settings_path, err])
	return err


func has_setting(section: StringName, key: StringName) -> bool:
	return _defaults.has(section) and (_defaults[section] as Dictionary).has(key)


## The player's value, or the default. Unknown keys log an error and return null.
func get_value(section: StringName, key: StringName) -> Variant:
	if not has_setting(section, key):
		push_error("GameSettings: unknown setting %s/%s" % [section, key])
		return null
	if _values.has(section) and (_values[section] as Dictionary).has(key):
		return _values[section][key]
	return _defaults[section][key]


func get_default(section: StringName, key: StringName) -> Variant:
	if not has_setting(section, key):
		push_error("GameSettings: unknown setting %s/%s" % [section, key])
		return null
	return _defaults[section][key]


## Sets a value and emits Events.setting_changed if it changed. Returns false
## for an unknown key or a value of the wrong type. Call save_settings() when
## the player leaves the options screen; unsaved changes are also saved on quit.
func set_value(section: StringName, key: StringName, value: Variant) -> bool:
	if not has_setting(section, key):
		push_error("GameSettings: unknown setting %s/%s" % [section, key])
		return false
	var before: Variant = get_value(section, key)
	if not _store(section, key, value):
		push_error("GameSettings: %s/%s expects %s, got %s" % [
			section, key, type_string(typeof(_defaults[section][key])), type_string(typeof(value))])
		return false
	var after: Variant = get_value(section, key)
	if before != after:
		_dirty = true
		Events.setting_changed.emit(section, key, after)
	return true


## Puts every setting in a section back to its default.
func reset_section(section: StringName) -> void:
	if not _defaults.has(section):
		push_error("GameSettings: unknown section %s" % section)
		return
	for key: StringName in _defaults[section]:
		set_value(section, key, _defaults[section][key])


func reset_all() -> void:
	for section: StringName in _defaults:
		reset_section(section)


func get_sections() -> Array[StringName]:
	var out: Array[StringName] = []
	for section: StringName in _defaults:
		out.append(section)
	return out


func get_keys(section: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if _defaults.has(section):
		for key: StringName in _defaults[section]:
			out.append(key)
	return out


func has_unsaved_changes() -> bool:
	return _dirty


func _load_defaults() -> void:
	_defaults.clear()
	var res := load(defaults_path) as SettingsDefaults
	if res == null:
		push_error("GameSettings: missing or invalid defaults at %s" % defaults_path)
		return
	for section: Variant in res.values:
		var keys: Dictionary = {}
		var src: Dictionary = res.values[section]
		for key: Variant in src:
			keys[StringName(str(key))] = src[key]
		_defaults[StringName(str(section))] = keys


## Stores a value if the key exists and its type fits the default. Values equal
## to the default are not stored, so a changed default reaches every player.
func _store(section: StringName, key: StringName, value: Variant) -> bool:
	if not has_setting(section, key):
		return false
	var default_value: Variant = _defaults[section][key]
	var typed: Variant = _coerce(value, typeof(default_value))
	if typed == null:
		return false
	if not _values.has(section):
		_values[section] = {}
	if typed == default_value:
		(_values[section] as Dictionary).erase(key)
	else:
		_values[section][key] = typed
	return true


## Accepts int for float settings (and whole floats for int ones); rejects the rest.
func _coerce(value: Variant, wanted: int) -> Variant:
	var have := typeof(value)
	if have == wanted:
		return value
	if wanted == TYPE_FLOAT and have == TYPE_INT:
		return float(value)
	if wanted == TYPE_INT and have == TYPE_FLOAT and is_equal_approx(value, roundf(value)):
		return int(value)
	if wanted == TYPE_STRING_NAME and have == TYPE_STRING:
		return StringName(value)
	if wanted == TYPE_STRING and have == TYPE_STRING_NAME:
		return String(value)
	return null

