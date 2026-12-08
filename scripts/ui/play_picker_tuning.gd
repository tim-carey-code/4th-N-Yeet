# Layout, font sizes, and colors for the Play Picker HUD (issue #92, feeds #28).
# Values live in data/ui/play_picker_tuning.tres; sizes are tuned at 720 p height
# and scale with the viewport (1280x800 Steam Deck and 1080p+).
class_name PlayPickerTuning
extends Resource

const REFERENCE_HEIGHT_PX := 720.0

@export_group("Layout")
## Number of play columns in the picker grid.
@export var columns: int = 3
## Minimum card size for each play button at 720 p height.
@export var card_min_size_px: Vector2i = Vector2i(220, 68)
## Spacing between play cards (x: horizontal, y: vertical) at 720 p height.
@export var grid_gap_px: Vector2i = Vector2i(14, 12)
## Inner padding of the picker panel at 720 p height.
@export var panel_padding_px: Vector2i = Vector2i(20, 16)
## Rounded corner radius of the panel and buttons at 720 p height.
@export var panel_corner_px: int = 10
## Bottom margin as a fraction of viewport height.
@export_range(0.0, 0.25) var bottom_margin_frac: float = 0.04

@export_group("Text and colors")
## Title font size at 720 p height.
@export var title_font_size: int = 24
## Play card and action button font size at 720 p height.
@export var button_font_size: int = 18
@export var text_color: Color = Color(1, 1, 1, 1)
@export var panel_color: Color = Color(0.05, 0.07, 0.12, 0.9)
@export var button_color: Color = Color(0.14, 0.19, 0.28, 1.0)
@export var button_focus_color: Color = Color(0.91, 0.35, 0.05, 1.0)
@export var coach_button_color: Color = Color(0.06, 0.56, 0.62, 1.0)


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if columns <= 0:
		errors.append("columns must be positive")
	if card_min_size_px.x <= 0 or card_min_size_px.y <= 0:
		errors.append("card_min_size_px must be positive")
	if grid_gap_px.x < 0 or grid_gap_px.y < 0:
		errors.append("grid_gap_px cannot be negative")
	if panel_padding_px.x < 0 or panel_padding_px.y < 0 or panel_corner_px < 0:
		errors.append("panel_padding_px and panel_corner_px cannot be negative")
	if title_font_size <= 0 or button_font_size <= 0:
		errors.append("font sizes must be positive")
	if bottom_margin_frac < 0.0 or bottom_margin_frac > 0.25:
		errors.append("bottom_margin_frac must be between 0 and 0.25")
	return errors
