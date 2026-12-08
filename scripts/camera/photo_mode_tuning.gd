# Numbers for Photo Mode (issue #184): free camera speeds, bounds and the colour
# filter presets. Values live in data/match/photo_mode_tuning.tres.
class_name PhotoModeTuning
extends Resource

@export_group("Free camera")
## Pan and elevation speed, in meters per second.
@export var move_speed_mps: float = 0.0
## Look speed with the right stick or arrow keys, in degrees per second.
@export var look_speed_deg_s: float = 0.0
## Look speed with the mouse, in degrees per pixel moved.
@export var mouse_look_deg_px: float = 0.0
## Highest the camera may look up or down, in degrees from level.
@export var max_pitch_deg: float = 0.0
## Stick values below this count as zero.
@export var stick_deadzone: float = 0.0

@export_group("Envelope")
## Inset inside the arena walls, in meters.
@export var wall_margin_m: float = 0.0
## Lowest the camera may go above the turf, in meters.
@export var min_height_m: float = 0.0
## Highest the camera may go above the turf, in meters.
@export var max_height_m: float = 0.0

@export_group("Zoom")
## Narrowest vertical field of view, in degrees.
@export var fov_min_deg: float = 0.0
## Widest vertical field of view, in degrees.
@export var fov_max_deg: float = 0.0
## How fast the bumpers change the field of view, in degrees per second.
@export var fov_speed_deg_s: float = 0.0

@export_group("Filters")
## Translation key of each filter's name (translations/hud.csv).
@export var filter_name_keys: PackedStringArray = PackedStringArray()
## Environment brightness adjustment for each filter (1 = unchanged).
@export var filter_brightness: PackedFloat32Array = PackedFloat32Array()
## Environment contrast adjustment for each filter (1 = unchanged).
@export var filter_contrast: PackedFloat32Array = PackedFloat32Array()
## Environment saturation adjustment for each filter (1 = unchanged, 0 = grey).
@export var filter_saturation: PackedFloat32Array = PackedFloat32Array()


func filter_count() -> int:
	return filter_name_keys.size()


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["move_speed_mps", "look_speed_deg_s", "mouse_look_deg_px",
			"max_pitch_deg", "min_height_m", "max_height_m", "fov_min_deg", "fov_max_deg",
			"fov_speed_deg_s"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	if wall_margin_m < 0.0:
		errors.append("wall_margin_m can't be negative")
	if stick_deadzone < 0.0 or stick_deadzone >= 1.0:
		errors.append("stick_deadzone must be 0 to under 1")
	if max_pitch_deg >= 90.0:
		errors.append("max_pitch_deg must be under 90")
	if fov_min_deg >= fov_max_deg:
		errors.append("fov_min_deg must be below fov_max_deg")
	if fov_max_deg >= 179.0:
		errors.append("fov_max_deg must be under 179")
	if min_height_m >= max_height_m:
		errors.append("min_height_m must be below max_height_m")
	var n := filter_name_keys.size()
	if n < 1:
		errors.append("need at least one filter")
	if filter_brightness.size() != n or filter_contrast.size() != n or filter_saturation.size() != n:
		errors.append("every filter needs a name key, brightness, contrast and saturation")
	return errors
