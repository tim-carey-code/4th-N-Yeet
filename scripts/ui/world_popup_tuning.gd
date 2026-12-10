# Tuning for floating 3D arcade callout popups over big plays (issue #339).
# Data lives in data/ui/world_popup_tuning.tres. Values are starting guesses
# for visual tuning.
class_name WorldPopupTuning
extends Resource

## Seconds a popup stays visible before being freed.
@export var duration_s: float = 0.9
## Height above the player's origin where the popup spawns, in meters.
@export var height_offset_m: float = 2.3
## Upward drift speed while visible, in m/s.
@export var rise_speed_mps: float = 1.4
## Share of duration_s spent popping in to peak scale (0 to 0.5).
@export_range(0.0, 0.5) var pop_in_share: float = 0.15
## Peak scale multiplier during the pop-in punch.
@export var pop_peak_scale: float = 1.35
## Share of duration_s at the end spent fading alpha to 0 (0 to 1).
@export_range(0.0, 1.0) var fade_out_share: float = 0.35
## Base pixel size of Label3D (meters per pixel).
@export var pixel_size: float = 0.012
## Font size of Label3D.
@export var font_size: int = 44
## Outline thickness of Label3D for turf readability.
@export var outline_size: int = 10
## Maximum simultaneous popups; oldest is recycled when exceeded.
@export var max_active: int = 6

@export_group("Colors")
@export var big_hit_color: Color = Color(1.0, 0.28, 0.22, 1.0)
@export var turnover_color: Color = Color(1.0, 0.68, 0.16, 1.0)
@export var move_color: Color = Color(0.24, 0.92, 1.0, 1.0)
@export var highlight_color: Color = Color(1.0, 0.92, 0.25, 1.0)
@export var outline_color: Color = Color(0.05, 0.06, 0.09, 1.0)


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if duration_s <= 0.0:
		errors.append("duration_s must be positive")
	if height_offset_m < 0.0:
		errors.append("height_offset_m cannot be negative")
	if rise_speed_mps < 0.0:
		errors.append("rise_speed_mps cannot be negative")
	if pop_in_share < 0.0 or pop_in_share > 0.5:
		errors.append("pop_in_share must be between 0 and 0.5")
	if pop_peak_scale < 1.0:
		errors.append("pop_peak_scale must be at least 1")
	if fade_out_share < 0.0 or fade_out_share > 1.0:
		errors.append("fade_out_share must be between 0 and 1")
	if pixel_size <= 0.0:
		errors.append("pixel_size must be positive")
	if font_size <= 0:
		errors.append("font_size must be positive")
	if outline_size < 0:
		errors.append("outline_size cannot be negative")
	if max_active <= 0:
		errors.append("max_active must be positive")
	return errors
