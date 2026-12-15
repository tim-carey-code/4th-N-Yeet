# Sizes, colors and receiver icon shapes for the match HUD (issue #27,
# docs/gdd/11 and 05). Values live in data/ui/hud_tuning.tres.
class_name HudTuning
extends Resource

## Icon shapes. Every receiver slot has a shape and a color, so the icons work
## for colorblind players (GDD 05, GDD 12).
enum Shape { CIRCLE, SQUARE, TRIANGLE, DIAMOND, HEXAGON }

@export_group("Text")
## Font size of the full scoreboard, in pixels at 720 p height.
@export var scoreboard_font_size: int = 28
## Font size of the two team scores on the scoreboard bar.
@export var scoreboard_score_font_size: int = 34
## Font size of the details row under the bar (ball on, play clock, timeouts).
@export var scoreboard_detail_font_size: int = 22
## Font size of each team's style total under its score, in pixels at 720 p height (#545).
@export var scoreboard_style_font_size: int = 16
## Side of a team logo or badge on the scoreboard bar, in pixels at 720 p height.
@export var scoreboard_logo_px: int = 56
## Font size of the button label in a receiver icon.
@export var icon_font_size: int = 22
## Outline width around HUD text, in pixels.
@export var text_outline_px: int = 6
@export var text_color: Color = Color(1, 1, 1)
@export var outline_color: Color = Color(0, 0, 0)
@export var panel_color: Color = Color(0.05, 0.07, 0.12, 0.85)
## Rounded corners of the HUD panels, in pixels at 720 p height.
@export var panel_corner_px: int = 8
## Space inside the HUD panels (x: left and right, y: top and bottom), in
## pixels at 720 p height.
@export var panel_padding_px: Vector2i = Vector2i(18, 10)
## The play clock's colour (Molten Steel: molten), and the hotter colour it turns,
## with a molten glow, at play_clock_warning_sec or less (art bible section 6).
@export var play_clock_color: Color = Color(1.0, 0.416, 0.075)
@export var warning_color: Color = Color(1.0, 0.85, 0.55)
@export var play_clock_warning_sec: float = 10.0
## Down and distance on the score bug (molten amber) and the small words of the
## details plate (rivet silver).
@export var down_color: Color = Color(1.0, 0.69, 0.0)
@export var detail_color: Color = Color(0.655, 0.678, 0.698)
## Team stripe under each team plate, in pixels at 720 p height, and its colour when
## a team has no kit (home, visitor).
@export var team_stripe_px: float = 4.0
@export var stripe_fallback_colors: PackedColorArray = PackedColorArray([Color(0.91, 0.349, 0.047), Color(0.059, 0.639, 0.694)])
## Gap between the plates of the score bug, in pixels at 720 p height.
@export var plate_gap_px: int = 4
## Gap between scoreboard items, in pixels at 720 p height.
@export var label_gap_px: int = 22
## Gap between the HUD and the screen edge, as a share of the screen height.
@export_range(0.0, 0.2) var margin_frac: float = 0.025

@export_group("Receiver icons")
## Icon width and height, in pixels at 720 p height.
@export var icon_size_px: int = 48
## Icon height above the receiver's feet, in meters.
@export var icon_height_m: float = 2.4
## Shape per roster slot (slot 0 is pass_1). Extra slots reuse from the start.
@export var icon_shapes: PackedInt32Array = PackedInt32Array([0, 1, 2, 3, 4])
## Color per roster slot. Extra slots reuse from the start.
@export var icon_colors: PackedColorArray = PackedColorArray()

@export_group("Pass windows (issue #479)")
## A receiver with no defender this close (meters) is wide open. GUESS, for the
## game designer.
@export var open_separation_m: float = 4.0
## Two or more defenders within this many meters of a receiver double-cover him.
@export var double_cover_radius_m: float = 3.0
## Pulse rate (Hz) and size (1 = none) of an open receiver's icon.
@export var open_pulse_hz: float = 2.0
@export var open_pulse_scale: float = 1.25
## A double-covered icon blinks between full and this opacity at this rate (Hz).
@export var covered_blink_hz: float = 4.0
@export_range(0.0, 1.0) var covered_blink_alpha: float = 0.6
## Opacity of an icon beyond the QB's throw range, which is also drawn grey.
@export_range(0.0, 1.0) var out_of_range_alpha: float = 0.45
@export var open_color: Color = Color(1.0, 0.95, 0.4)
@export var wall_color: Color = Color(0.3, 0.9, 1.0)
@export var covered_color: Color = Color(1.0, 0.2, 0.2)

@export_group("Yeet Meter")
## Meter bar width and height, in pixels at 720 p height.
@export var yeet_bar_size_px: Vector2i = Vector2i(180, 18)
## Font size of the meter's label and status, in pixels at 720 p height.
@export var yeet_font_size: int = 18
## Bar fill while charging, when full and ready to cash in, and while active
## (Molten Steel: molten while charging, amber when ready, white hot while active).
@export var yeet_charge_color: Color = Color(1.0, 0.416, 0.075)
@export var yeet_ready_color: Color = Color(1.0, 0.69, 0.0)
@export var yeet_active_color: Color = Color(1.0, 0.93, 0.78)
## Forward slant of the Yeet and momentum bar fills, as a share of their height.
@export var bar_slant: float = 0.6
## The momentum meter's home and visitor bars.
@export var momentum_home_color: Color = Color(1.0, 0.416, 0.075)
@export var momentum_away_color: Color = Color(0.059, 0.639, 0.694)
## Tier-2 Super Yeet bar colors (#478): overcharging (>100%), ready (200%), active.
@export var yeet_overcharge_color: Color = Color(0.75, 0.35, 1.0)
@export var yeet_super_ready_color: Color = Color(1.0, 0.55, 0.95)
@export var yeet_super_active_color: Color = Color(1.0, 0.15, 0.55)
## Space under the bottom edge of the screen kept clear, as a share of the screen height.
@export_range(0.0, 0.2) var yeet_bottom_margin_frac: float = 0.025

@export_group("Off-screen arrow (#524)")
## Length of the arrow at the screen edge, in pixels at 720 p height. 0 turns it off.
@export var offscreen_arrow_size_px: int = 40
## Gap between the arrow and the screen edges, in pixels at 720 p height: x for the
## left and right edges, y for the top and bottom, which must clear the scoreboard
## and the Yeet and momentum meters.
@export var offscreen_arrow_margin_px: Vector2i = Vector2i(48, 120)
## Height above the controlled player's feet the arrow points at, in meters.
@export var offscreen_arrow_target_height_m: float = 1.0
@export var offscreen_arrow_color: Color = Color(1.0, 0.55, 0.15)
@export var offscreen_arrow_outline_color: Color = Color(0, 0, 0)

## Screen height the pixel sizes are tuned for. Sizes scale with the window.
const REFERENCE_HEIGHT_PX := 720.0


## Problems with the off-screen arrow values, one line each.
func validate_offscreen_arrow() -> PackedStringArray:
	var errors := PackedStringArray()
	if offscreen_arrow_size_px < 0 or offscreen_arrow_margin_px.x < 0 or offscreen_arrow_margin_px.y < 0:
		errors.append("offscreen_arrow_size_px and offscreen_arrow_margin_px cannot be negative")
	if not is_finite(offscreen_arrow_target_height_m) or offscreen_arrow_target_height_m < 0.0:
		errors.append("offscreen_arrow_target_height_m must be finite and not negative")
	return errors


## Problems with the pass window values, one line each.
func validate_pass_windows() -> PackedStringArray:
	var errors := PackedStringArray()
	if open_separation_m <= 0.0 or double_cover_radius_m <= 0.0:
		errors.append("open separation and double-cover radius must be positive")
	if open_pulse_hz <= 0.0 or covered_blink_hz <= 0.0:
		errors.append("pulse and blink rates must be positive")
	if open_pulse_scale < 1.0:
		errors.append("open pulse scale must be at least 1")
	return errors


## Shape for a roster slot.
func shape_for(slot: int) -> int:
	return icon_shapes[slot % icon_shapes.size()] if not icon_shapes.is_empty() else Shape.CIRCLE


## Color for a roster slot.
func color_for(slot: int) -> Color:
	return icon_colors[slot % icon_colors.size()] if not icon_colors.is_empty() else Color.WHITE


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["scoreboard_font_size", "scoreboard_score_font_size", "scoreboard_detail_font_size",
			"scoreboard_style_font_size", "scoreboard_logo_px", "icon_font_size", "icon_size_px"]:
		if int(get(key)) <= 0:
			errors.append("%s must be positive" % key)
	if panel_corner_px < 0 or panel_padding_px.x < 0 or panel_padding_px.y < 0 or label_gap_px < 0:
		errors.append("panel_corner_px, panel_padding_px and label_gap_px must be 0 or more")
	if text_outline_px < 0:
		errors.append("text_outline_px must be 0 or more")
	if yeet_bar_size_px.x <= 0 or yeet_bar_size_px.y <= 0 or yeet_font_size <= 0:
		errors.append("yeet_bar_size_px and yeet_font_size must be positive")
	if team_stripe_px < 0.0 or plate_gap_px < 0 or stripe_fallback_colors.size() < 2:
		errors.append("team_stripe_px and plate_gap_px must be 0 or more, stripe_fallback_colors needs 2 entries")
	if play_clock_warning_sec < 0.0:
		errors.append("play_clock_warning_sec must be 0 or more")
	errors.append_array(validate_pass_windows())
	errors.append_array(validate_offscreen_arrow())
	if icon_height_m <= 0.0:
		errors.append("icon_height_m must be positive")
	if icon_shapes.is_empty() or icon_colors.is_empty():
		errors.append("icon_shapes and icon_colors need at least one entry")
	for s in icon_shapes:
		if s < 0 or s >= Shape.size():
			errors.append("icon_shapes has an unknown shape %d" % s)
	# Shape + color must tell slots apart even without color.
	var seen := {}
	for i in icon_shapes.size():
		if seen.has(icon_shapes[i]):
			errors.append("icon_shapes repeats a shape at slot %d" % i)
		seen[icon_shapes[i]] = true
	return errors
