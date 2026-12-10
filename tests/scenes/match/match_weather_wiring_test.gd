# Tests for weather and momentum in the live match (issue #378): the setup's
# WeatherPreset reaches the players, the tackle, the ball and the scene's
# Environment (and is undone on exit), and game events move momentum.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")

var _bus: Node
var _match: Match


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	if is_instance_valid(_match):
		if _match.get_parent() != null:
			remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _make(kind := -1, with_hud := false) -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = with_hud
	_match.seed_value = 1
	if kind >= 0:
		var setup := (load("res://data/match/capsule_match.tres") as MatchSetup).duplicate() as MatchSetup
		setup.weather = MatchWeather.preset_for(kind)
		_match.setup = setup
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func _body() -> PlayerController:
	return (_match.rosters[0] as Array)[0]


## Stop time of the first home player in a match with this weather (-1 = clear).
func _stop_time(kind: int) -> float:
	await _make(kind)
	var t := _body().tuning.time_to_stop_s
	remove_child(_match)
	_match.free()
	_match = null
	return t


func test_clear_weather_changes_nothing() -> void:
	await _make()
	assert_float(_match.tackle.fumble_scale).is_equal(1.0)
	assert_float(_match.ball.catch_chance_scale).is_equal(1.0)
	assert_bool(_match.setup.weather == null).is_true()
	var env := (_match.get_node(^"WorldEnvironment") as WorldEnvironment).environment
	var probe := MATCH_SCENE.instantiate() as Match
	var authored := (probe.get_node(^"WorldEnvironment") as WorldEnvironment).environment.fog_density
	probe.free()
	assert_float(env.fog_density).is_equal_approx(authored, 0.0001)


func test_rain_slows_footing_and_raises_fumbles_and_drops() -> void:
	var rain := MatchWeather.preset_for(WeatherPreset.Kind.RAIN)
	var clear_stop: float = await _stop_time(-1)
	var rain_stop: float = await _stop_time(WeatherPreset.Kind.RAIN)
	assert_float(rain_stop).is_greater(clear_stop)
	await _make(WeatherPreset.Kind.RAIN)
	assert_float(_match.tackle.fumble_scale).is_equal(rain.fumble_scale)
	assert_float(_match.ball.catch_chance_scale).is_equal(rain.catch_scale)
	assert_object(_match.ball.weather).is_same(_match.weather)


func test_night_fog_changes_the_environment_and_exit_restores_it() -> void:
	var probe := MATCH_SCENE.instantiate() as Match
	var env := (probe.get_node(^"WorldEnvironment") as WorldEnvironment).environment
	var fog_before := env.fog_enabled
	var density_before := env.fog_density
	var ambient_before := env.ambient_light_energy
	probe.free()
	var fog := MatchWeather.preset_for(WeatherPreset.Kind.NIGHT_FOG)
	await _make(WeatherPreset.Kind.NIGHT_FOG)
	var live_env := (_match.get_node(^"WorldEnvironment") as WorldEnvironment).environment
	assert_bool(live_env.fog_enabled).is_true()
	assert_float(live_env.fog_density).is_equal_approx(fog.fog_density, 0.0001)
	remove_child(_match)
	assert_bool(live_env.fog_enabled).is_equal(fog_before)
	assert_float(live_env.fog_density).is_equal_approx(density_before, 0.0001)
	assert_float(live_env.ambient_light_energy).is_equal_approx(ambient_before, 0.0001)


func test_momentum_events_move_momentum_toward_the_right_team() -> void:
	await _make()
	var seen: Array = []
	_match.momentum_changed.connect(func(v: float, t: int) -> void: seen.append([v, t]))
	assert_float(_match.momentum.value).is_equal(0.0)
	_bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_float(_match.momentum.value).is_equal_approx(_match.momentum.tuning.touchdown_swing, 0.0001)
	assert_int(seen.size()).is_equal(1)
	# A try is not a touchdown.
	_bus.match_scored.emit(0, MatchScore.Kind.TRY_RUN, 1, 7, 0)
	assert_int(seen.size()).is_equal(1)
	_match._record_momentum(1, MomentumTracker.Event.TURNOVER)
	assert_float(_match.momentum.value).is_less(_match.momentum.tuning.touchdown_swing)
	# A resolved play decays it toward 0.
	var before := _match.momentum.value
	_bus.match_play_resolved.emit(MatchStateMachine.Outcome.NORMAL, false)
	assert_float(absf(_match.momentum.value)).is_less(absf(before))
	assert_int(seen.size()).is_equal(3)


## Review of #405: a match leaving the tree stops listening on the shared bus.
func test_momentum_listeners_are_gone_after_the_match_leaves_the_tree() -> void:
	await _make()
	assert_bool(_bus.match_scored.is_connected(_match._on_momentum_scored)).is_true()
	var scored: Callable = _match._on_momentum_scored
	var resolved: Callable = _match._on_momentum_play_resolved
	var decided: Callable = _match._on_outcome_decided
	remove_child(_match)
	assert_bool(_bus.match_scored.is_connected(scored)).is_false()
	assert_bool(_bus.match_play_resolved.is_connected(resolved)).is_false()
	assert_bool(_bus.match_play_outcome_decided.is_connected(decided)).is_false()


func test_a_sack_swings_momentum_to_the_sacker() -> void:
	await _make()
	var tackler: PlayerController = (_match.rosters[1] as Array)[0]
	_match._on_momentum_sacked(null, tackler, 5.0)
	assert_float(_match.momentum.value).is_equal_approx(-_match.momentum.tuning.sack_swing, 0.0001)


func test_the_hud_meter_follows_momentum_and_says_it_in_words() -> void:
	await _make(-1, true)
	var meter := _match.hud.get_momentum_meter()
	assert_object(meter).is_not_null()
	_match._record_momentum(0, MomentumTracker.Event.TURNOVER)
	assert_float(meter.get_home_bar().value).is_greater(0.0)
	assert_float(meter.get_away_bar().value).is_equal(0.0)
	assert_str(meter.get_status()).is_not_empty()
	_match._record_momentum(1, MomentumTracker.Event.TURNOVER)
	_match._record_momentum(1, MomentumTracker.Event.TURNOVER)
	assert_float(meter.get_away_bar().value).is_greater(0.0)


func test_the_hud_meter_fits_at_both_deck_sizes_and_clears_the_yeet_meters() -> void:
	await _make(-1, true)
	var meter := _match.hud.get_momentum_meter()
	var yeet := _match.hud.get_yeet_gauge()
	for screen: Vector2 in [Vector2(1280, 800), Vector2(1280, 720)]:
		for c: Control in [meter, yeet]:
			c.size = screen
			c.apply_sizes(screen.y)
			c.get_panel().reset_size()
		await await_idle_frame()
		var rect := Rect2(meter.get_panel().global_position, meter.get_panel().size)
		assert_bool(Rect2(Vector2.ZERO, screen).encloses(rect)).override_failure_message(
				"momentum meter %s outside %s" % [rect, screen]).is_true()
		assert_float(rect.position.y).is_greater(screen.y * 0.5)
		var yeet_rect := Rect2(yeet.get_panel().global_position, yeet.get_panel().size)
		assert_bool(rect.intersects(yeet_rect)).override_failure_message(
				"momentum %s overlaps yeet %s at %s" % [rect, yeet_rect, screen]).is_false()


func test_the_smallest_meter_text_is_at_least_9_px_and_the_keys_exist() -> void:
	await _make(-1, true)
	var meter := _match.hud.get_momentum_meter()
	meter.apply_sizes(800.0)
	for path: String in ["Rows/Title", "Rows/Status"]:
		assert_int((meter.get_panel().get_node(path) as Label).get_theme_font_size(&"font_size")).is_greater_equal(9)
	for key: String in ["HUD_MOMENTUM", "HUD_MOMENTUM_EVEN", "HUD_MOMENTUM_FMT", "HUD_HYPE_QUIET",
			"HUD_HYPE_WARMING", "HUD_HYPE_ELECTRIC", "HUD_HYPE_DEAFENING"]:
		assert_str(tr(key)).is_not_equal(key)
