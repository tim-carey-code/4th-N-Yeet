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
var _saved_env: Environment
var _saved_fog_enabled := false
var _saved_fog_density := 0.0
var _saved_ambient_light_energy := 1.0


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
	var lob_mult := 1.0 if is_lob else preset.bullet_drift_scale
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
	copy.cut_turn_rate_deg_s = maxf(preset.min_cut_turn_rate_deg_s, base.cut_turn_rate_deg_s * preset.traction_scale)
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


## Applies fog density and ambient light scaling to an Environment (headless-safe).
## Clear (fog_density == 0, light_energy_scale == 1) is a no-op; authored values are
## saved so restore_environment() can revert them cleanly.
func apply_environment(env: Environment) -> void:
	if env == null or preset == null:
		return
	if _saved_env != env:
		_saved_env = env
		_saved_fog_enabled = env.fog_enabled
		_saved_fog_density = env.fog_density
		_saved_ambient_light_energy = env.ambient_light_energy
	if preset.fog_density > 0.0:
		env.fog_enabled = true
		env.fog_density = preset.fog_density
	env.ambient_light_energy = _saved_ambient_light_energy * preset.light_energy_scale


func restore_environment() -> void:
	if _saved_env == null:
		return
	_saved_env.fog_enabled = _saved_fog_enabled
	_saved_env.fog_density = _saved_fog_density
	_saved_env.ambient_light_energy = _saved_ambient_light_energy
	_saved_env = null
