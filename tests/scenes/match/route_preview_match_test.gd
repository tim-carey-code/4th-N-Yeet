# Match-level tests for the pre-snap route arrows (issue #276): only the human's
# own offense sees them, only before the snap, and a flip redraws them. Stepped
# by hand (auto_run = false) on a test Events bus, with the HUD so the preview
# exists.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _match: Match


func before() -> void:
	TranslationServer.set_locale("en")


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	if InputMap.has_action(&"flip_play"):
		Input.action_release(&"flip_play")
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make(human_team: int) -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = true
	_match.human_team = human_team
	_match.quarter_length_override_sec = 60.0
	_match.seed_value = 1
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func _run(frames: int, until: Callable) -> bool:
	for i in frames:
		if until.call():
			return true
		_match.step(STEP)
	return until.call()


func _preview() -> RoutePreview:
	return _match.get_node("RoutePreview") as RoutePreview


## Starts the game, picks the idx-th play shown and steps to PRE_SNAP.
func _to_pre_snap(pick := 2) -> void:
	_match.start()
	assert_bool(_run(5, func() -> bool: return _match.picker.visible)).is_true()
	_match.picker.select_index(pick)
	assert_bool(_run(300, func() -> bool: return _match.get_phase() == Phase.PRE_SNAP)).is_true()
	_match.step(STEP)


func test_a_human_offense_sees_the_arrows_from_the_players_spots_until_the_snap() -> void:
	await _make(0)
	_to_pre_snap()
	var preview := _preview()
	assert_bool(preview.is_showing()).is_true()
	assert_int(preview.vertex_count()).is_greater(0)
	for path in preview.paths:
		var body := _match._off_bodies[path.role] as Node3D
		assert_float(path.points[0].x).is_equal_approx(body.global_position.x, 0.01)
		assert_float(path.points[0].z).is_equal_approx(body.global_position.z, 0.01)
	_match.state_machine.snap_ball()
	_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	assert_bool(preview.is_showing()).is_false()
	assert_int(preview.vertex_count()).is_equal(0)


func test_a_human_on_defense_never_sees_the_cpu_routes() -> void:
	await _make(1)
	_to_pre_snap(1)
	assert_int(_match.get_phase()).is_equal(Phase.PRE_SNAP)
	assert_bool(_preview().is_showing()).is_false()
	assert_int(_preview().vertex_count()).is_equal(0)
	_match.state_machine.snap_ball()
	for i in 120:
		_match.step(STEP)
		assert_bool(_preview().is_showing()).is_false()


func test_a_cpu_vs_cpu_game_never_shows_arrows() -> void:
	await _make(-1)
	_match.start()
	for i in 900:
		_match.step(STEP)
		assert_bool(_preview().is_showing()).is_false()


func test_flipping_the_play_redraws_the_arrows_mirrored() -> void:
	await _make(0)
	_to_pre_snap()
	var preview := _preview()
	var before: Array = []
	for path in preview.paths:
		before.append([path.role, path.points[0]])
	Input.action_press(&"flip_play")
	_match.step(STEP)
	Input.action_release(&"flip_play")
	_match.step(STEP)
	assert_bool(_match.human_flipped).is_true()
	assert_bool(preview.is_showing()).is_true()
	assert_int(preview.paths.size()).is_equal(before.size())
	for entry: Array in before:
		var found := false
		for path in preview.paths:
			if path.role == entry[0]:
				found = true
				assert_float(path.points[0].x).is_equal_approx(-entry[1].x, 0.01)
		assert_bool(found).is_true()
