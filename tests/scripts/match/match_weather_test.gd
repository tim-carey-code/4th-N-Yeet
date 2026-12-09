# Tests for WeatherPreset and MatchWeather (issue #342).
extends GdUnitTestSuite


func test_all_shipped_presets_are_valid() -> void:
	for kind: WeatherPreset.Kind in [WeatherPreset.Kind.CLEAR, WeatherPreset.Kind.RAIN,
			WeatherPreset.Kind.WINDY, WeatherPreset.Kind.NIGHT_FOG]:
		var p := MatchWeather.preset_for(kind)
		assert_object(p).is_not_null()
		assert_array(Array(p.validate())).is_empty()


func test_invalid_weather_values_are_caught() -> void:
	var bad := WeatherPreset.new()
	bad.display_name = "   "
	bad.traction_scale = 0.2
	bad.fumble_scale = 5.0
	bad.wind_mps = Vector3(1.0, 2.0, 0.0)
	bad.fog_density = 0.5
	assert_int(bad.validate().size()).is_equal(5)


func test_rain_reduces_traction_and_raises_fumble_odds_without_mutating_source() -> void:
	var weather := MatchWeather.new(MatchWeather.preset_for(WeatherPreset.Kind.RAIN))
	var base := load("res://data/players/movement_tuning.tres") as MovementTuning
	var orig_decel := base.deceleration()
	var orig_turn := base.cut_turn_rate_deg_s
	var wet := weather.adjusted_movement_tuning(base)
	assert_float(wet.deceleration()).is_less(orig_decel)
	assert_float(wet.cut_turn_rate_deg_s).is_less(orig_turn)
	assert_float(base.deceleration()).is_equal(orig_decel)
	assert_array(Array(wet.validate())).is_empty()
	assert_float(weather.adjusted_fumble_chance(0.10)).is_greater(0.10)
	assert_float(weather.adjusted_fumble_chance(0.95)).is_equal(1.0)
	assert_float(weather.adjusted_catch_chance(0.80)).is_less(0.80)


func test_wind_drifts_lobs_more_than_bullets_and_clear_has_zero_drift() -> void:
	var clear := MatchWeather.new(MatchWeather.preset_for(WeatherPreset.Kind.CLEAR))
	assert_vector(clear.pass_wind_offset(1.5, true)).is_equal(Vector3.ZERO)

	var windy := MatchWeather.new(MatchWeather.preset_for(WeatherPreset.Kind.WINDY))
	var lob := windy.pass_wind_offset(1.5, true)
	var bullet := windy.pass_wind_offset(1.5, false)
	assert_float(lob.length()).is_greater(bullet.length())
	assert_float(lob.y).is_equal(0.0)


func test_night_fog_applies_environment_fog_and_clear_disables_it() -> void:
	var env := Environment.new()
	var fog := MatchWeather.new(MatchWeather.preset_for(WeatherPreset.Kind.NIGHT_FOG))
	fog.apply_environment(env)
	assert_bool(env.fog_enabled).is_true()
	assert_float(env.fog_density).is_greater(0.0)
	var clear := MatchWeather.new(MatchWeather.preset_for(WeatherPreset.Kind.CLEAR))
	clear.apply_environment(env)
	assert_bool(env.fog_enabled).is_false()
