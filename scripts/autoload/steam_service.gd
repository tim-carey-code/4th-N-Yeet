extends Node
## Steam features behind one safe API (autoload "SteamService").
##
## Wraps the GodotSteam addon (docs/gdd/14 and 15). With no addon, no Steam
## client, or a failed Steam start, is_available() is false and every call here
## does nothing and returns false/empty, so the game runs the same from Godot's
## editor, a plain download, or Steam. No other system should touch the "Steam"
## singleton; ask this service.
##
## - Achievements: unlock_achievement(). Which achievements exist is a design
##   decision that is not made yet, so ids are plain strings from the caller.
## - Steam Cloud: saves stay plain files in user://saves/ and Steam's Auto-Cloud
##   syncs them (see SaveService), so there is no upload call; is_cloud_enabled()
##   tells the settings screen whether the player has Cloud on.
## - Steam Deck: is_steam_deck() and is_big_picture() for Deck-only defaults.
## - On-screen keyboard: show_keyboard() opens Steam's, which the Deck Verified
##   checklist needs wherever a player types. The result arrives through
##   keyboard_submitted / keyboard_dismissed.
##
## The backend is an Object with GodotSteam's method names. Tests pass a fake;
## the real one is Engine.get_singleton("Steam"). Every call checks the method
## exists first, so a GodotSteam version that renamed one does not crash.

signal availability_changed(available: bool)
## The player confirmed the on-screen keyboard; text is what they typed.
signal keyboard_submitted(text: String)
## The player closed the on-screen keyboard without confirming.
signal keyboard_dismissed

const CONFIG_PATH := "res://data/steam/steam_config.tres"

var config_path: String = CONFIG_PATH
## Set before _ready() (tests) to use a fake instead of the Steam singleton.
var backend: Object = null

var _config: SteamConfig
var _available := false
var _retry_left := 0.0


func _ready() -> void:
	_load_config()
	if backend == null and Engine.has_singleton(_config.singleton_name):
		backend = Engine.get_singleton(_config.singleton_name)
	connect_backend()
	_retry_left = _config.reconnect_seconds
	set_process(backend != null)


func _process(delta: float) -> void:
	if _available:
		_call(&"run_callbacks")
		return
	if _config.reconnect_seconds <= 0.0:
		set_process(false)
		return
	_retry_left -= delta
	if _retry_left <= 0.0:
		_retry_left = _config.reconnect_seconds
		connect_backend()


## Tries to start Steam through the backend. Returns the new is_available().
## Safe to call again. With reconnect_seconds at 0 (the default) a failed start
## is never retried on its own.
func connect_backend() -> bool:
	if _available or backend == null:
		return _available
	var ok := false
	if backend.has_method(&"steamInitEx"):
		# Returns { "status": int, "verbal": String }; 0 is STEAM_API_INIT_RESULT_OK,
		# 1 failed, 2 no Steam client, 3 Steam client out of date.
		var result: Variant = backend.call(&"steamInitEx")
		ok = result is Dictionary and int(result.get("status", -1)) == 0
	elif backend.has_method(&"steamInit"):
		# Older GodotSteam 4.x: steamInit() returns a bool (true = started).
		ok = backend.call(&"steamInit") == true
	if ok and backend.has_method(&"isSteamRunning"):
		ok = bool(backend.call(&"isSteamRunning"))
	if ok:
		_available = true
		if backend.has_signal(&"gamepad_text_input_dismissed") and not backend.is_connected(&"gamepad_text_input_dismissed", _on_text_input_dismissed):
			backend.connect(&"gamepad_text_input_dismissed", _on_text_input_dismissed)
		availability_changed.emit(true)
	return _available


## True when Steam started and the game is talking to it.
func is_available() -> bool:
	return _available


## True on a Steam Deck (false without Steam).
func is_steam_deck() -> bool:
	return _available and bool(_call(&"isSteamRunningOnSteamDeck", [], false))


## True when Steam is in Big Picture / Deck gaming mode (false without Steam).
func is_big_picture() -> bool:
	return _available and bool(_call(&"isSteamInBigPictureMode", [], false))


## True when Steam Cloud is on for this game and this player.
func is_cloud_enabled() -> bool:
	return _available and bool(_call(&"isCloudEnabledForApp", [], false)) and bool(_call(&"isCloudEnabledForAccount", [], true))


## Unlocks an achievement and sends it to Steam. Returns true if Steam accepted
## it; false without Steam or for an empty id.
func unlock_achievement(achievement_id: String) -> bool:
	if not _available or achievement_id.is_empty():
		return false
	var ok := bool(_call(&"setAchievement", [achievement_id], false))
	if ok:
		_call(&"storeStats")
	return ok


## True if the achievement is unlocked (false without Steam or if unknown).
func is_achievement_unlocked(achievement_id: String) -> bool:
	if not _available or achievement_id.is_empty():
		return false
	var state: Variant = _call(&"getAchievement", [achievement_id], {})
	return state is Dictionary and bool(state.get("achieved", false))


## Opens Steam's on-screen keyboard. Returns false without Steam, so the caller
## keeps using its own text box. The result comes as keyboard_submitted or
## keyboard_dismissed. description is the title Steam shows over the keyboard.
func show_keyboard(description: String, existing_text: String = "") -> bool:
	if not _available or not backend.has_method(&"showGamepadTextInput"):
		return false
	return bool(backend.call(&"showGamepadTextInput", _config.keyboard_input_mode, _config.keyboard_line_mode, description, _config.keyboard_max_characters, existing_text))


## Calls a backend method if it exists; otherwise returns fallback.
func _call(method: StringName, args: Array = [], fallback: Variant = null) -> Variant:
	if backend == null or not backend.has_method(method):
		return fallback
	return backend.callv(method, args)


## GodotSteam's signal is (submitted, text, app_id); app_id is ignored, and
## it stays optional in case a release sends fewer arguments.
func _on_text_input_dismissed(submitted: bool, text: String = "", _app_id: int = 0) -> void:
	if submitted:
		keyboard_submitted.emit(text)
	else:
		keyboard_dismissed.emit()


func _load_config() -> void:
	var loaded := load(config_path) as SteamConfig
	if loaded == null:
		push_error("SteamService: could not load %s, using built-in defaults" % config_path)
		loaded = SteamConfig.new()
	_config = loaded
