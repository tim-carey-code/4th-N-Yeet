# Data-driven weather & turf traction preset (issue #342).
# Presets live in data/match/weather_*.tres (Clear, Rain, Windy, Night Fog).
class_name WeatherPreset
extends Resource

enum Kind { CLEAR, RAIN, WINDY, NIGHT_FOG }

@export var kind: Kind = Kind.CLEAR
@export var display_name: String = "Clear"
## Multiplier on cut/deceleration grip (1.0 = dry turf, <1.0 = slicker cuts).
@export_range(0.5, 1.2) var traction_scale: float = 1.0
## Multiplier on fumble odds (1.0 = dry ball, >1.0 = slick wet ball).
@export var fumble_scale: float = 1.0
## Multiplier on catch probability (1.0 = normal, <1.0 = wet hands).
@export_range(0.5, 1.2) var catch_scale: float = 1.0
## Constant horizontal wind vector in m/s (X = sideline crosswind, Z = head/tail).
@export var wind_mps: Vector3 = Vector3.ZERO
## Share of wind_mps that drifts a pass in flight (0..1; lob passes feel more).
@export_range(0.0, 1.0) var pass_wind_drift_factor: float = 0.0
## Fog density hint for arena Environment (0 = clear).
@export_range(0.0, 0.1) var fog_density: float = 0.0
## Ambient light energy scale (1.0 = daylight, <1.0 = overcast/night).
@export var light_energy_scale: float = 1.0
## Multiplier on pass_wind_drift_factor for flat bullet passes vs lobs.
@export_range(0.0, 1.0) var bullet_drift_scale: float = 0.45
## Minimum cut turn rate (deg/s) after traction scaling.
@export var min_cut_turn_rate_deg_s: float = 90.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if display_name.strip_edges().is_empty():
		errors.append("display_name cannot be empty")
	if traction_scale < 0.5 or traction_scale > 1.2:
		errors.append("traction_scale must be between 0.5 and 1.2")
	if fumble_scale < 0.5 or fumble_scale > 3.0:
		errors.append("fumble_scale must be between 0.5 and 3.0")
	if catch_scale < 0.5 or catch_scale > 1.2:
		errors.append("catch_scale must be between 0.5 and 1.2")
	if not wind_mps.is_finite() or absf(wind_mps.y) > 0.001:
		errors.append("wind_mps must be finite and horizontal (y == 0)")
	if pass_wind_drift_factor < 0.0 or pass_wind_drift_factor > 1.0:
		errors.append("pass_wind_drift_factor must be between 0 and 1")
	if fog_density < 0.0 or fog_density > 0.1:
		errors.append("fog_density must be between 0 and 0.1")
	if light_energy_scale <= 0.0 or light_energy_scale > 2.0:
		errors.append("light_energy_scale must be between 0 and 2")
	if bullet_drift_scale < 0.0 or bullet_drift_scale > 1.0:
		errors.append("bullet_drift_scale must be between 0 and 1")
	if min_cut_turn_rate_deg_s <= 0.0:
		errors.append("min_cut_turn_rate_deg_s must be positive")
	return errors
