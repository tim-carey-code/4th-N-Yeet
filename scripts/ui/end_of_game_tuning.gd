# Layout, font sizes, and colors for the End-of-Game screen (issue #121).
# Values live in data/ui/end_of_game_tuning.tres; sizes are tuned at 720 p
# height and scale with the viewport (1280x800 Steam Deck and 1080p+).
class_name EndOfGameTuning
extends Resource

const REFERENCE_HEIGHT_PX := 720.0

@export_group("Layout")
## Minimum panel width and height at 720 p viewport height.
@export var panel_min_size_px: Vector2i = Vector2i(460, 260)
## Minimum Rematch / Quit button size at 720 p viewport height.
@export var button_min_size_px: Vector2i = Vector2i(170, 56)
## Vertical gap between rows inside the panel at 720 p height.
@export var content_gap_px: int = 18
## Horizontal gap between Rematch and Quit buttons at 720 p height.
@export var button_gap_px: int = 20
## Inner padding of the panel at 720 p height.
@export var panel_padding_px: Vector2i = Vector2i(32, 28)
## Rounded corner radius of the panel and buttons at 720 p height.
@export var panel_corner_px: int = 12

@export_group("Text and colors")
## Smallest font the screen will ever use, in pixels (Steam Deck rule: 9 px).
@export var min_font_px: int = 9
## "FINAL" eyebrow label font size at 720 p height.
@export var title_font_size: int = 20
## Winner / Tie headline font size at 720 p height.
@export var headline_font_size: int = 38
## Final score line font size at 720 p height.
@export var score_font_size: int = 28
## Rematch / Quit button font size at 720 p height.
@export var button_font_size: int = 20
## Box score row font size at 720 p height (#170).
@export var stats_font_size: int = 17
## "PLAYER OF THE GAME" eyebrow font size at 720 p height.
@export var potg_header_font_size: int = 15
## Player of the Game name font size at 720 p height.
@export var potg_name_font_size: int = 26
## Player of the Game numbers font size at 720 p height.
@export var potg_detail_font_size: int = 17
## Gap between box score columns and rows at 720 p height.
@export var stats_gap_px: Vector2i = Vector2i(28, 4)
## Box score column widths (stat name, home, away) at 720 p height.
@export var stats_column_px: Vector3i = Vector3i(200, 130, 130)
@export var backdrop_color: Color = Color(0.02, 0.03, 0.06, 0.65)
@export var panel_color: Color = Color(0.05, 0.07, 0.12, 0.94)
@export var text_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var accent_color: Color = Color(0.95, 0.72, 0.12, 1.0)
@export var button_color: Color = Color(0.14, 0.19, 0.28, 1.0)
@export var button_focus_color: Color = Color(0.91, 0.35, 0.05, 1.0)


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if panel_min_size_px.x <= 0 or panel_min_size_px.y <= 0:
		errors.append("panel_min_size_px must be positive")
	if button_min_size_px.x <= 0 or button_min_size_px.y <= 0:
		errors.append("button_min_size_px must be positive")
	if content_gap_px < 0 or button_gap_px < 0:
		errors.append("gaps cannot be negative")
	if panel_padding_px.x < 0 or panel_padding_px.y < 0 or panel_corner_px < 0:
		errors.append("panel_padding_px and panel_corner_px cannot be negative")
	if title_font_size <= 0 or headline_font_size <= 0 or score_font_size <= 0 or button_font_size <= 0:
		errors.append("font sizes must be positive")
	if stats_font_size <= 0 or potg_header_font_size <= 0 or potg_name_font_size <= 0 \
			or potg_detail_font_size <= 0:
		errors.append("stats font sizes must be positive")
	if stats_gap_px.x < 0 or stats_gap_px.y < 0:
		errors.append("stats_gap_px cannot be negative")
	if stats_column_px.x <= 0 or stats_column_px.y <= 0 or stats_column_px.z <= 0:
		errors.append("stats_column_px must be positive")
	if min_font_px < 9:
		errors.append("min_font_px cannot go below 9")
	return errors
