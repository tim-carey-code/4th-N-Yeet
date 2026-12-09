# Applies a WeatherPreset to match movement, ball/fumble odds, wind drift, and
# optional WorldEnvironment fog/lighting (issue #342). Pure RefCounted math +
# non-mutating tuning helpers so shipped .tres resources are never mutated.
class_name MatchWeather
extends RefCounted

const CLEAR_PATH := "res://data/match/weather_clear.tres"
const RAIN_PATH := "res://data/match/weather_rain.tres"
const WINDY_PATH := "res://data/match/weather_windy.tres"
const NIGHT_FOG_PATH := "res://data/match/weather_night_fog.tres"

var preset: WeatherPreset


func _init(p_preset: WeatherPreset = null) -> void:
	preset = p_preset if p_preset != null else load(CLEAR_PATH) as WeatherPreset


static func preset_for(kind: WeatherPreset.Kind) -> WeatherPreset:
	match kind:
		WeatherPreset.Kind.RAIN: return load(RAIN_PATH) as WeatherPreset
		WeatherPreset.Kind.WINDY: return load(WINDY_PATH) as WeatherPreset
		WeatherPreset.Kind.NIGHT_FOG: return load(NIGHT_FOG_PATH) as WeatherPreset
	return load(CLEAR_PATH) as WeatherPreset


## Horizontal drift vector (meters) applied to a pass over `flight_time_s`.
## Lobs hang higher and catch more wind than flat bullets.
func pass_wind_offset(flight_time_s: float, is_lob: bool = true) -> Vector3:
	if preset == null or flight_time_s <= 0.0 or preset.pass_wind_drift_factor <= 0.0:
		return Vector3.ZERO
	var lob_mult := 1.0 if is_lob else 0.45
	return Vector3(preset.wind_mps.x, 0.0, preset.wind_mps.z) \
			* (preset.pass_wind_drift_factor * lob_mult * flight_time_s)


## Returns a duplicated MovementTuning with turf traction applied to cut/decel
## responsiveness (never mutates the source resource).
func adjusted_movement_tuning(base: MovementTuning) -> MovementTuning:
	if base == null:
		return null
	var copy := base.duplicate() as MovementTuning
	if preset == null or is_equal_approx(preset.traction_scale, 1.0):
		return copy
	# Lower traction lengthens stopping time and widens running cuts.
	copy.time_to_stop_s = base.time_to_stop_s / preset.traction_scale
	copy.cut_turn_rate_deg_s = maxf(90.0, base.cut_turn_rate_deg_s * preset.traction_scale)
	return copy


## Scales a base fumble chance (0..1) by wet-ball fumble_scale, clamped <= 1.0.
func adjusted_fumble_chance(base_chance: float) -> float:
	if preset == null:
		return clampf(base_chance, 0.0, 1.0)
	return clampf(base_chance * preset.fumble_scale, 0.0, 1.0)


## Scales a base catch chance (0..1) by wet-hands catch_scale, clamped <= 1.0.
func adjusted_catch_chance(base_chance: float) -> float:
	if preset == null:
		return clampf(base_chance, 0.0, 1.0)
	return clampf(base_chance * preset.catch_scale, 0.0, 1.0)


## Applies fog density to an Environment when present (headless-safe).
func apply_environment(env: Environment) -> void:
	if env == null or preset == null:
		return
	env.fog_enabled = preset.fog_density > 0.0
	if env.fog_enabled:
		env.fog_density = preset.fog_density
	env.ambient_light_energy = preset.light_energy_scale
