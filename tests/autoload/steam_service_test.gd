# Tests for the SteamService autoload (scripts/autoload/steam_service.gd).
# No Steam client or GodotSteam addon is needed: a fake backend stands in for
# the "Steam" singleton, and the no-Steam cases use no backend at all.
extends GdUnitTestSuite

const SteamServiceScript := preload("res://scripts/autoload/steam_service.gd")
const CONFIG_FILE := "user://test_steam_config.tres"

## Stands in for the GodotSteam singleton, with its method names.
class FakeSteam extends RefCounted:
	signal gamepad_text_input_dismissed(submitted: bool, text: String, app_id: int)
	var init_status := 0
	var running := true
	var deck := false
	var big_picture := false
	var cloud_app := true
	var cloud_account := true
	var achievements: Dictionary = {}
	var stored := 0
	var callbacks := 0
	var keyboard_args: Array = []
	var keyboard_refuses := false

	func steamInitEx() -> Dictionary:
		return {"status": init_status, "verbal": "test"}
	func isSteamRunning() -> bool:
		return running
	func isSteamRunningOnSteamDeck() -> bool:
		return deck
	func isSteamInBigPictureMode() -> bool:
		return big_picture
	func isCloudEnabledForApp() -> bool:
		return cloud_app
	func isCloudEnabledForAccount() -> bool:
		return cloud_account
	func setAchievement(id: String) -> bool:
		achievements[id] = true
		return true
	func getAchievement(id: String) -> Dictionary:
		return {"ret": true, "achieved": achievements.has(id)}
	func storeStats() -> bool:
		stored += 1
		return true
	func run_callbacks() -> void:
		callbacks += 1
	func showGamepadTextInput(input_mode: int, line_mode: int, description: String, max_chars: int, existing: String) -> bool:
		keyboard_args = [input_mode, line_mode, description, max_chars, existing]
		return not keyboard_refuses

var _steam: Node
var _fake: FakeSteam


func before_test() -> void:
	var config := SteamConfig.new()
	config.keyboard_max_characters = 12
	ResourceSaver.save(config, CONFIG_FILE)
	_fake = FakeSteam.new()


func after_test() -> void:
	if _steam != null:
		_steam.free()
		_steam = null
	DirAccess.remove_absolute(CONFIG_FILE)


func _make(backend: Object) -> Node:
	_steam = SteamServiceScript.new()
	_steam.config_path = CONFIG_FILE
	_steam.backend = backend
	_steam._ready()
	return _steam


func test_without_addon_everything_is_a_safe_no_op() -> void:
	var s := _make(null)
	assert_bool(s.is_available()).is_false()
	assert_bool(s.is_steam_deck()).is_false()
	assert_bool(s.is_big_picture()).is_false()
	assert_bool(s.is_cloud_enabled()).is_false()
	assert_bool(s.unlock_achievement("first_td")).is_false()
	assert_bool(s.is_achievement_unlocked("first_td")).is_false()
	assert_bool(s.show_keyboard("Name")).is_false()
	assert_bool(s.connect_backend()).is_false()


func test_real_project_config_loads() -> void:
	# Only the config is checked: once the GodotSteam addon is installed, the
	# real "Steam" singleton exists and availability depends on the machine.
	_steam = SteamServiceScript.new()
	_steam._load_config()
	assert_str(_steam._config.singleton_name).is_equal("Steam")


func test_no_singleton_found_means_unavailable() -> void:
	var config := SteamConfig.new()
	config.singleton_name = &"NoSuchSingletonForTests"
	ResourceSaver.save(config, CONFIG_FILE)
	_steam = SteamServiceScript.new()
	_steam.config_path = CONFIG_FILE
	_steam._ready()
	assert_bool(_steam.is_available()).is_false()


## Fakes with the older steamInit() that returns a bool.
class LegacySteam extends RefCounted:
	var ok := true
	func steamInit() -> bool:
		return ok


func test_legacy_steam_init_bool() -> void:
	var legacy := LegacySteam.new()
	assert_bool(_make(legacy).is_available()).is_true()
	_steam.free()
	legacy.ok = false
	assert_bool(_make(legacy).is_available()).is_false()


func test_keyboard_refused_by_steam_returns_false() -> void:
	var s := _make(_fake)
	_fake.keyboard_refuses = true
	assert_bool(s.show_keyboard("Name")).is_false()


func test_failed_init_stays_unavailable() -> void:
	_fake.init_status = 2
	assert_bool(_make(_fake).is_available()).is_false()
	assert_bool(_steam.unlock_achievement("x")).is_false()
	assert_int(_fake.stored).is_equal(0)


func test_steam_not_running_stays_unavailable() -> void:
	_fake.running = false
	assert_bool(_make(_fake).is_available()).is_false()


func test_available_with_working_backend_and_signal_fires() -> void:
	_steam = SteamServiceScript.new()
	_steam.config_path = CONFIG_FILE
	_steam.backend = _fake
	var seen: Array = []
	_steam.availability_changed.connect(func(a: bool) -> void: seen.append(a))
	_steam._ready()
	assert_bool(_steam.is_available()).is_true()
	assert_array(seen).is_equal([true])
	_steam.connect_backend()
	assert_array(seen).is_equal([true])


func test_deck_and_big_picture_reported_only_with_steam() -> void:
	_fake.deck = true
	_fake.big_picture = true
	var s := _make(_fake)
	assert_bool(s.is_steam_deck()).is_true()
	assert_bool(s.is_big_picture()).is_true()


func test_cloud_needs_both_app_and_account_setting() -> void:
	var s := _make(_fake)
	assert_bool(s.is_cloud_enabled()).is_true()
	_fake.cloud_account = false
	assert_bool(s.is_cloud_enabled()).is_false()


func test_unlock_achievement_stores_stats() -> void:
	var s := _make(_fake)
	assert_bool(s.unlock_achievement("first_td")).is_true()
	assert_bool(s.is_achievement_unlocked("first_td")).is_true()
	assert_bool(s.is_achievement_unlocked("other")).is_false()
	assert_int(_fake.stored).is_equal(1)
	assert_bool(s.unlock_achievement("")).is_false()


func test_keyboard_uses_config_and_reports_result() -> void:
	var s := _make(_fake)
	var results: Array = []
	s.keyboard_submitted.connect(func(t: String) -> void: results.append("ok:" + t))
	s.keyboard_dismissed.connect(func() -> void: results.append("cancel"))
	assert_bool(s.show_keyboard("Name your player", "Bob")).is_true()
	assert_array(_fake.keyboard_args).is_equal([0, 0, "Name your player", 12, "Bob"])
	_fake.gamepad_text_input_dismissed.emit(true, "Rex", 480)
	_fake.gamepad_text_input_dismissed.emit(false, "", 480)
	assert_array(results).is_equal(["ok:Rex", "cancel"])


func test_process_runs_callbacks_only_when_available() -> void:
	var s := _make(_fake)
	s._process(0.016)
	assert_int(_fake.callbacks).is_equal(1)


func test_missing_methods_do_not_crash() -> void:
	var bare := RefCounted.new()
	var s := _make(bare)
	assert_bool(s.is_available()).is_false()
	assert_bool(s.is_steam_deck()).is_false()


func test_reconnect_picks_up_a_late_client() -> void:
	var config := SteamConfig.new()
	config.reconnect_seconds = 1.0
	ResourceSaver.save(config, CONFIG_FILE)
	_fake.running = false
	var s := _make(_fake)
	assert_bool(s.is_available()).is_false()
	_fake.running = true
	s._process(0.5)
	assert_bool(s.is_available()).is_false()
	s._process(0.6)
	assert_bool(s.is_available()).is_true()
