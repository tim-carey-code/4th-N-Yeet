# Layout, font sizes, and colors for the Play Picker HUD (issue #92, feeds #28).
# Values live in data/ui/play_picker_tuning.tres; sizes are tuned at 720 p height
# and scale with the viewport (1280x800 Steam Deck and 1080p+).
class_name PlayPickerTuning
extends Resource

const REFERENCE_HEIGHT_PX := 720.0

@export_group("Layout")
## Number of play columns in the picker grid.
@export var columns: int = 2
## Number of category-diverse plays shown in the default Quick Play Call view (#791).
@export var quick_pick_count: int = 3
## Minimum card size for each play button at 720 p height.
@export var card_min_size_px: Vector2i = Vector2i(190, 56)
## Spacing between play cards (x: horizontal, y: vertical) at 720 p height.
@export var grid_gap_px: Vector2i = Vector2i(10, 10)
## Inner padding of the picker panel at 720 p height.
@export var panel_padding_px: Vector2i = Vector2i(20, 16)
## Rounded corner radius of the panel and buttons at 720 p height.
@export var panel_corner_px: int = 10
## Bottom margin as a fraction of viewport height.
@export_range(0.0, 0.25) var bottom_margin_frac: float = 0.04
## Right margin as a fraction of viewport height. The picker sits at the lower
## right so both formations stay visible on the field (issue #114).
@export_range(0.0, 0.25) var side_margin_frac: float = 0.03
## Height of the play diagram at 720 p height.
@export var diagram_height_px: int = 150

## The play grid scrolls when taller than this fraction of viewport height, so
## big 7v7 / 11v11 playbooks still fit.
@export_range(0.1, 0.8) var grid_max_height_frac: float = 0.3
## Size of Coach Pick, Flip and Try buttons relative to a play card.
@export var action_button_scale: Vector2 = Vector2(0.85, 0.7)
## Size of the All / Run / Pass / Wall tab buttons relative to a play card (issue #299).
@export var tab_button_scale: Vector2 = Vector2(0.4, 0.55)

@export_group("Text and colors")
## Smallest font the picker will ever use, in pixels (Steam Deck rule: 9 px).
@export var min_font_px: int = 9
## Title font size at 720 p height.
@export var title_font_size: int = 24
## Play card and action button font size at 720 p height.
@export var button_font_size: int = 18
@export var text_color: Color = Color(1, 1, 1, 1)
@export var panel_color: Color = Color(0.05, 0.07, 0.12, 0.9)
@export var button_color: Color = Color(0.14, 0.19, 0.28, 1.0)
@export var button_focus_color: Color = Color(0.91, 0.35, 0.05, 1.0)
@export var coach_button_color: Color = Color(0.06, 0.56, 0.62, 1.0)
## Fill of the selected Run / Pass try button.
@export var selected_color: Color = Color(0.16, 0.5, 0.2, 1.0)


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if columns <= 0 or quick_pick_count <= 0:
		errors.append("columns and quick_pick_count must be positive")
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
	if side_margin_frac < 0.0 or side_margin_frac > 0.25:
		errors.append("side_margin_frac must be between 0 and 0.25")
	if diagram_height_px <= 0:
		errors.append("diagram_height_px must be positive")
	if grid_max_height_frac < 0.1 or grid_max_height_frac > 0.8:
		errors.append("grid_max_height_frac must be between 0.1 and 0.8")
	if action_button_scale.x <= 0.0 or action_button_scale.y <= 0.0:
		errors.append("action_button_scale must be positive")
	if tab_button_scale.x <= 0.0 or tab_button_scale.y <= 0.0:
		errors.append("tab_button_scale must be positive")
	if min_font_px < 9:
		errors.append("min_font_px cannot go below 9")
	return errors
