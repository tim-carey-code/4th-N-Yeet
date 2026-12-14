extends Node
## Player options (autoload "GameSettings").
##
## Every option has a section, a key and a default from a SettingsDefaults
## resource in data/settings/. The player's changes are saved to a config file
## in user:// (docs/gdd/12-pause-menu-and-options.md). Systems read options with
## get_value() and react to Events.setting_changed, so a change applies at once.
##
## Every change is saved to disk on its own (CEO decision on PR #13). Changes
## that come close together, like a slider being dragged, are written once,
## save_delay seconds after the last one. Unsaved changes are also flushed on
## quit; call flush() before a manual get_tree().quit() to be sure.
##
## Only keys that have a default can be set. A value of the wrong type, or
## outside the limits in the defaults file, is rejected by set_value() and
## ignored when the file is loaded (the default is used instead), as are keys
## that no longer exist after an update. An unreadable file, or one written by
## a newer version of the game, means all defaults.
##
## Startup order: GameSettings loads in its own _ready(), before the autoloads
## after it exist, so they miss that settings_reloaded. Read the values you use
## in your own _ready(), then listen to Events.setting_changed.

const DEFAULTS_PATH := "res://data/settings/default_settings.tres"
const SETTINGS_PATH := "user://settings.cfg"
## Bumped when the file layout changes, so a later load can migrate it.
const FILE_VERSION := 1
const META_SECTION := "_meta"
const EventsBus := preload("res://scripts/autoload/events.gd")
## Seconds to wait after the last change before writing. Engine timing, not a
## game rule, so it lives here rather than in data/.
const SAVE_DELAY := 0.5

var defaults_path: String = DEFAULTS_PATH
var settings_path: String = SETTINGS_PATH
## The bus to emit on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## 0 or less writes on every change. Outside the scene tree (tests that build
## this node alone) changes are always written at once.
var save_delay: float = SAVE_DELAY

var _defaults: Dictionary = {}
## section -> { key -> limit rule }, see SettingsDefaults.limits.
var _limits: Dictionary = {}
## Player overrides only: section -> { key -> value }.
var _values: Dictionary = {}
var _dirty := false
var _suppress_apply := false
var _save_timer: Timer


func _ready() -> void:
	load_settings()
	# Video settings go onto the real window (issue #447). Only here, not in
	# load_settings(), so tests that build this node alone never touch a window.
	DisplayApplier.apply(self)
	AdvancedVideoApplier.apply(self)
	_bus().setting_changed.connect(_on_setting_changed)
	_bus().settings_reloaded.connect(DisplayApplier.apply.bind(self))
	_bus().settings_reloaded.connect(AdvancedVideoApplier.apply.bind(self))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		flush()


func _on_setting_changed(section: StringName, _key: StringName, _value: Variant) -> void:
	if _suppress_apply:
		return
	if section == DisplayApplier.SECTION:
		DisplayApplier.apply(self)
	elif section == AdvancedVideoApplier.SECTION:
		AdvancedVideoApplier.apply(self)


## Writes pending changes now, if there are any.
func flush() -> void:
	if _save_timer != null:
		_save_timer.stop()
	if _dirty:
		save_settings()


## Loads defaults and the player's saved file. Missing file means all defaults.
func load_settings() -> void:
	_load_defaults()
	_values.clear()
	_dirty = false
	var file := ConfigFile.new()
	var err := file.load(settings_path)
	if err == OK and int(file.get_value(META_SECTION, "version", 0)) > FILE_VERSION:
		push_warning("GameSettings: %s is from a newer version (%s), using defaults" % [
			settings_path, file.get_value(META_SECTION, "version")])
	elif err == OK:
		for section: String in file.get_sections():
			if section == META_SECTION:
				continue
			for key: String in file.get_section_keys(section):
				_store(StringName(section), StringName(key), file.get_value(section, key))
	elif err != ERR_FILE_NOT_FOUND:
		push_warning("GameSettings: could not read %s (error %d), using defaults" % [settings_path, err])
	_bus().settings_reloaded.emit()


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
## for an unknown key, a value of the wrong type or one outside its limits.
## The change is saved to disk shortly after (see save_delay).
func set_value(section: StringName, key: StringName, value: Variant) -> bool:
	if not has_setting(section, key):
		push_error("GameSettings: unknown setting %s/%s" % [section, key])
		return false
	var before: Variant = get_value(section, key)
	if not _store(section, key, value):
		push_error("GameSettings: %s/%s does not accept %s (%s)" % [
			section, key, var_to_str(value), type_string(typeof(value))])
		return false
	var after: Variant = get_value(section, key)
	if before != after:
		_dirty = true
		_bus().setting_changed.emit(section, key, after)
		_schedule_save()
	return true


## Puts every setting in a section back to its default.
func set_values_bulk(section: StringName, updates: Dictionary) -> void:
	_suppress_apply = true
	for key: StringName in updates:
		set_value(section, key, updates[key])
	_suppress_apply = false
	if section == DisplayApplier.SECTION:
		DisplayApplier.apply(self)
	elif section == AdvancedVideoApplier.SECTION:
		AdvancedVideoApplier.apply(self)


func reset_section(section: StringName) -> void:
	if not _defaults.has(section):
		push_error("GameSettings: unknown section %s" % section)
		return
	_suppress_apply = true
	for key: StringName in _defaults[section]:
		set_value(section, key, _defaults[section][key])
	_suppress_apply = false
	if section == DisplayApplier.SECTION:
		DisplayApplier.apply(self)
	elif section == AdvancedVideoApplier.SECTION:
		AdvancedVideoApplier.apply(self)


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


## Returns the limit rule for a setting, or an empty dictionary if it has none.
func get_limits(section: StringName, key: StringName) -> Dictionary:
	if _limits.has(section) and (_limits[section] as Dictionary).has(key):
		return _limits[section][key]
	return {}


func _schedule_save() -> void:
	if save_delay <= 0.0 or not is_inside_tree():
		save_settings()
		return
	if _save_timer == null:
		_save_timer = Timer.new()
		_save_timer.one_shot = true
		_save_timer.timeout.connect(flush)
		add_child(_save_timer)
	_save_timer.start(save_delay)


func _bus() -> EventsBus:
	return events if events != null else Events


func _load_defaults() -> void:
	_defaults.clear()
	_limits.clear()
	var res: SettingsDefaults = null
	if ResourceLoader.exists(defaults_path):
		res = load(defaults_path) as SettingsDefaults
	if res == null:
		push_error("GameSettings: missing or invalid defaults at %s" % defaults_path)
		return
	_defaults = _string_name_keys(res.values)
	_limits = _string_name_keys(res.limits)
	for section: StringName in _limits:
		for key: StringName in _limits[section]:
			if not has_setting(section, key):
				push_error("GameSettings: limit for unknown setting %s/%s" % [section, key])
			elif not _within_limits(section, key, _defaults[section][key]):
				push_error("GameSettings: default for %s/%s is outside its limits" % [section, key])


static func _string_name_keys(src: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for section: Variant in src:
		var keys: Dictionary = {}
		var inner: Dictionary = src[section]
		for key: Variant in inner:
			keys[StringName(str(key))] = inner[key]
		out[StringName(str(section))] = keys
	return out


func _within_limits(section: StringName, key: StringName, value: Variant) -> bool:
	if typeof(value) == TYPE_FLOAT and not is_finite(value):
		return false
	var rule := get_limits(section, key)
	if rule.has("options"):
		for option: Variant in rule["options"]:
			if option is String or option is StringName:
				if (value is String or value is StringName) and str(option) == str(value):
					return true
			elif typeof(option) == typeof(value) and option == value:
				return true
		return false
	if rule.has("min") and value < rule["min"]:
		return false
	if rule.has("max") and value > rule["max"]:
		return false
	return true


## Stores a value if the key exists and its type fits the default. Values equal
## to the default are not stored, so a changed default reaches every player.
func _store(section: StringName, key: StringName, value: Variant) -> bool:
	if not has_setting(section, key):
		return false
	var default_value: Variant = _defaults[section][key]
	var typed: Variant = _coerce(value, typeof(default_value))
	if typed == null or not _within_limits(section, key, typed):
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

