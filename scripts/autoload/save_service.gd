extends Node
## Save games (autoload "SaveService").
##
## Saves are JSON files in user://saves/, one per slot, versioned, with
## migrations (docs/gdd/14-godot-technical-architecture.md). The slot count
## comes from data/settings/save_config.tres (docs/gdd/09: 3 franchise slots).
## Steam Cloud can sync user://saves/ through Steam's Auto-Cloud settings, so
## nothing here depends on Steam.
##
## File layout: { "version": int, "saved_at": unix seconds, "data": {...} }.
## The data must be JSON-safe: Dictionary (String keys), Array, String,
## StringName, int, float, bool or null. Anything else (Vector3, Object, Color)
## is refused by save_slot() rather than silently turned into a string.
## JSON has one number type, so on load any whole-number float becomes an int;
## a float field that reads back as int still assigns to a typed float.
##
## Writes are safe against a crash: the new file is written next to the old one
## and swapped in, and the previous save is kept as a .bak that load_slot()
## falls back to if the main file is missing or unreadable.
##
## Migrations: when the save format changes, bump FORMAT_VERSION and have the
## owner of the data call register_migration(old_version, fn) at startup, where
## fn takes the data at old_version and returns it at old_version + 1.

const CONFIG_PATH := "res://data/settings/save_config.tres"
const SAVE_DIR := "user://saves"
## Current save format. Bump it together with a registered migration.
const FORMAT_VERSION := 1
const EventsBus := preload("res://scripts/autoload/events.gd")

var config_path: String = CONFIG_PATH
var save_dir: String = SAVE_DIR
## The bus to emit on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## Lets tests pretend the game is at a newer format.
var format_version: int = FORMAT_VERSION

var _slot_count := 0
## from_version -> Callable(Dictionary) -> Dictionary
var _migrations: Dictionary = {}


func _ready() -> void:
	load_config()


## Reads the slot count from the config resource.
func load_config() -> void:
	_slot_count = 0
	var cfg: SaveConfig = null
	if ResourceLoader.exists(config_path):
		cfg = load(config_path) as SaveConfig
	if cfg == null:
		push_error("SaveService: missing or invalid config at %s" % config_path)
		return
	_slot_count = cfg.slot_count


func get_slot_count() -> int:
	return _slot_count


func is_valid_slot(slot: int) -> bool:
	return slot >= 0 and slot < _slot_count


func slot_exists(slot: int) -> bool:
	return is_valid_slot(slot) and (
		FileAccess.file_exists(_path(slot)) or FileAccess.file_exists(_backup_path(slot)))


## Writes data to a slot. Returns OK or an error; emits Events.save_completed
## or Events.save_failed either way.
func save_slot(slot: int, data: Dictionary) -> Error:
	var err := _write(slot, data)
	if err == OK:
		_bus().save_completed.emit(slot)
	else:
		_bus().save_failed.emit(slot, err)
	return err


## Returns the slot's data at the current format, or an empty dictionary if
## the slot is empty, unreadable, from a newer game version, or a migration is
## missing. Falls back to the .bak file if the main one can't be read.
func load_slot(slot: int) -> Dictionary:
	if not is_valid_slot(slot):
		push_error("SaveService: no slot %d" % slot)
		return {}
	var envelope := _read(_path(slot))
	if envelope.is_empty():
		envelope = _read(_backup_path(slot))
		if not envelope.is_empty():
			push_warning("SaveService: slot %d main file unreadable, loaded the backup" % slot)
	if envelope.is_empty():
		return {}
	return _migrate(slot, int(envelope["version"]), envelope["data"])


## Summary of every slot for a load screen: one entry per slot, in order, with
## "slot", "exists", and for existing slots "version" and "saved_at".
func list_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in _slot_count:
		var info := {"slot": slot, "exists": false}
		var envelope := _read(_path(slot))
		if envelope.is_empty():
			envelope = _read(_backup_path(slot))
		if not envelope.is_empty():
			info["exists"] = true
			info["version"] = int(envelope["version"])
			info["saved_at"] = int(envelope.get("saved_at", 0))
		out.append(info)
	return out


## Removes a slot and its backup. Returns OK if the slot is now empty.
func delete_slot(slot: int) -> Error:
	if not is_valid_slot(slot):
		return ERR_INVALID_PARAMETER
	for path in [_path(slot), _backup_path(slot), _temp_path(slot)]:
		if FileAccess.file_exists(path):
			var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if err != OK:
				return err
	return OK


## fn(data: Dictionary) -> Dictionary turns from_version data into
## from_version + 1 data.
func register_migration(from_version: int, fn: Callable) -> void:
	if _migrations.has(from_version):
		push_warning("SaveService: replacing migration from version %d" % from_version)
	_migrations[from_version] = fn


## True if every value is something JSON keeps (see the class doc).
static func is_json_safe(value: Variant) -> bool:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING, TYPE_STRING_NAME:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for item: Variant in value:
				if not is_json_safe(item):
					return false
			return true
		TYPE_DICTIONARY:
			for key: Variant in value:
				if typeof(key) != TYPE_STRING and typeof(key) != TYPE_STRING_NAME:
					return false
				if not is_json_safe(value[key]):
					return false
			return true
	return false


func _write(slot: int, data: Dictionary) -> Error:
	if not is_valid_slot(slot):
		push_error("SaveService: no slot %d" % slot)
		return ERR_INVALID_PARAMETER
	if not is_json_safe(data):
		push_error("SaveService: slot %d data has values JSON can't keep" % slot)
		return ERR_INVALID_DATA
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save_dir))
	if err != OK:
		return err
	var envelope := {
		"version": format_version,
		"saved_at": int(Time.get_unix_time_from_system()),
		"data": data,
	}
	var temp := _temp_path(slot)
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(envelope, "\t"))
	file.close()
	if file.get_error() != OK and file.get_error() != ERR_FILE_EOF:
		return file.get_error()
	# Swap in: current -> .bak, temp -> current.
	var main := ProjectSettings.globalize_path(_path(slot))
	var backup := ProjectSettings.globalize_path(_backup_path(slot))
	if FileAccess.file_exists(_path(slot)):
		if FileAccess.file_exists(_backup_path(slot)):
			DirAccess.remove_absolute(backup)
		err = DirAccess.rename_absolute(main, backup)
		if err != OK:
			return err
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), main)


## Parses a save file. Empty dictionary if missing or not a valid save.
func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		push_warning("SaveService: %s is not a valid save file" % path)
		return {}
	var envelope: Dictionary = json.data
	if typeof(envelope.get("version")) != TYPE_FLOAT or typeof(envelope.get("data")) != TYPE_DICTIONARY:
		push_warning("SaveService: %s is missing its version or data" % path)
		return {}
	envelope["data"] = _restore_ints(envelope["data"])
	return envelope


func _migrate(slot: int, version: int, data: Dictionary) -> Dictionary:
	if version > format_version:
		push_warning("SaveService: slot %d is from a newer version (%d)" % [slot, version])
		return {}
	while version < format_version:
		if not _migrations.has(version):
			push_error("SaveService: slot %d needs a migration from version %d" % [slot, version])
			return {}
		var result: Variant = (_migrations[version] as Callable).call(data)
		if typeof(result) != TYPE_DICTIONARY:
			push_error("SaveService: migration from version %d returned no data" % version)
			return {}
		data = result
		version += 1
	return data


static func _restore_ints(value: Variant) -> Variant:
	match typeof(value):
		TYPE_FLOAT:
			if is_finite(value) and value == floorf(value) and absf(value) < 9.0e15:
				return int(value)
			return value
		TYPE_ARRAY:
			var arr: Array = []
			for item: Variant in value:
				arr.append(_restore_ints(item))
			return arr
		TYPE_DICTIONARY:
			var dict: Dictionary = {}
			for key: Variant in value:
				dict[key] = _restore_ints(value[key])
			return dict
	return value


func _bus() -> EventsBus:
	return events if events != null else Events


func _path(slot: int) -> String:
	return save_dir.path_join("slot_%d.json" % slot)


func _backup_path(slot: int) -> String:
	return _path(slot) + ".bak"


func _temp_path(slot: int) -> String:
	return _path(slot) + ".tmp"
