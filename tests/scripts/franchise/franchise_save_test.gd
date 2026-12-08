# Tests for Franchise saves through SaveService (issue #181, docs/gdd/09): round
# trips mid-season and mid-playoffs, the franchise save version and migrations.
# Uses its own SaveService, Events bus, config and save folder in user://.
extends GdUnitTestSuite

const SaveServiceScript := preload("res://scripts/autoload/save_service.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const CONFIG_FILE := "user://test_franchise_save_config.tres"
const SAVE_DIR := "user://test_franchise_saves"
const TUNING := "res://data/franchise/franchise_tuning.tres"
const ROSTER := "res://data/teams/roster_wreckers.tres"
const TEAMS: Array[String] = ["wreckers", "bandits", "t3", "t4", "t5", "t6", "t7", "t8"]

var _service: Node
var _bus: Node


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


func after_test() -> void:
	_service.free()
	_bus.free()
	_clear_dir()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CONFIG_FILE))
	FranchiseSave.migrations.clear()


func _clear_dir() -> void:
	var dir := ProjectSettings.globalize_path(SAVE_DIR)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func _state() -> FranchiseState:
	return FranchiseState.create(load(TUNING), TEAMS, "wreckers", load(ROSTER), "pro", 3)


func _json(s: FranchiseState) -> String:
	return JSON.stringify(s.to_dict(), "", true)


## Plays every pending game of the phase (no ties), the championship included.
func _play_phase(s: FranchiseState) -> void:
	var n := 0
	while not s.pending_games().is_empty():
		for g in s.pending_games():
			s.record_result(g["id"], 14 + n % 3 * 7, 10, {"touchdowns": 1, "style_points": 250})
			n += 1


func test_a_new_franchise_round_trips_in_every_slot() -> void:
	var s := _state()
	for slot in 3:
		assert_int(FranchiseSave.save_state(_service, slot, s)).is_equal(OK)
		var back := FranchiseSave.load_state(_service, slot, load(TUNING))
		assert_object(back).is_not_null()
		assert_str(_json(back)).is_equal(_json(s))


func test_mid_season_and_mid_playoffs_round_trip_and_carry_on_the_same() -> void:
	var s := _state()
	_play_phase(s)
	s.advance()
	# Half the regular season.
	var pending := s.pending_games()
	for i in pending.size() / 2:
		s.record_result(pending[i]["id"], 21, 7, {"touchdowns": 3})
	var raised := FranchiseProgression.try_raise(s.progress, s.roster[0], &"speed", s.tuning)
	assert_int(FranchiseSave.save_state(_service, 0, s)).is_equal(OK)
	var back := FranchiseSave.load_state(_service, 0, load(TUNING))
	assert_str(_json(back)).is_equal(_json(s))
	assert_bool(raised or s.progress.unspent_points == 0).is_true()
	# Both carry on to the playoffs and land in the same state.
	for x in [s, back]:
		_play_phase(x)
		x.advance()
		var semi: Dictionary = x.pending_games()[0]
		x.record_result(semi["id"], 10, 3)
	assert_int(FranchiseSave.save_state(_service, 1, s)).is_equal(OK)
	var mid_playoffs := FranchiseSave.load_state(_service, 1, load(TUNING))
	assert_str(_json(mid_playoffs)).is_equal(_json(back))
	assert_int(mid_playoffs.phase).is_equal(FranchiseState.Phase.PLAYOFFS)
	# And through the offseason (seeded rolls) into season 2.
	for x in [s, mid_playoffs]:
		_play_phase(x)
		x.advance()
		x.advance()
	assert_str(_json(mid_playoffs)).is_equal(_json(s))
	assert_int(s.season).is_equal(2)


func test_an_empty_or_foreign_slot_loads_nothing() -> void:
	assert_object(FranchiseSave.load_state(_service, 2, load(TUNING))).is_null()
	assert_int(_service.save_slot(2, {"something": "else"})).is_equal(OK)
	assert_object(FranchiseSave.load_state(_service, 2, load(TUNING))).is_null()


func test_a_newer_franchise_save_is_refused() -> void:
	var s := _state()
	assert_int(_service.save_slot(0, {FranchiseSave.KEY_VERSION: FranchiseSave.SAVE_VERSION + 1,
		FranchiseSave.KEY_STATE: s.to_dict()})).is_equal(OK)
	assert_object(FranchiseSave.load_state(_service, 0, load(TUNING))).is_null()


func test_an_older_save_runs_the_migration_chain() -> void:
	var s := _state()
	var old := s.to_dict()
	old["season"] = 7
	FranchiseSave.migrations[0] = func(data: Dictionary) -> Dictionary:
		data[FranchiseSave.KEY_STATE]["season"] = int(data[FranchiseSave.KEY_STATE]["season"]) + 1
		return data
	var migrated := FranchiseSave.migrate({FranchiseSave.KEY_VERSION: 0, FranchiseSave.KEY_STATE: old})
	assert_int(int(migrated[FranchiseSave.KEY_VERSION])).is_equal(FranchiseSave.SAVE_VERSION)
	assert_int(int(migrated[FranchiseSave.KEY_STATE]["season"])).is_equal(8)
	FranchiseSave.migrations.clear()
	# A missing step: nothing loads.
	assert_dict(FranchiseSave.migrate({FranchiseSave.KEY_VERSION: 0, FranchiseSave.KEY_STATE: old})).is_empty()
