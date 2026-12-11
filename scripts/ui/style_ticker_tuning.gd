# Style ticker feel and look (issue #515): the trick rows that pop up top left as
# style points are earned, then fly into the Yeet bar. Values live in
# data/ui/style_ticker_tuning.tres with 0 script defaults, per
# docs/decisions/0009-game-data-as-tres.md; game-designer and art-director tune by feel.
class_name StyleTickerTuning
extends Resource

@export_group("Rows")
## Most rows shown at once; a newer one pushes the oldest into the Yeet bar early.
@export var max_rows: int = 0
## Seconds a row fades and scales in.
@export var pop_in_s: float = 0.0
## Seconds a row stays after its last award before it flies off.
@export var hold_s: float = 0.0
## Seconds a row takes to fade out and fly into the Yeet bar.
@export var fly_s: float = 0.0
## Space between rows, in pixels at 720 p height.
@export var row_gap_px: int = 0
## Font size of a row, in pixels at 720 p height.
@export var font_size_px: int = 0
## Font size of the running style total above the rows, in pixels at 720 p height.
@export var total_font_size_px: int = 0
## Distance below the top margin where the total starts, in pixels at 720 p height.
## Leaves room for the scoreboard.
@export var top_offset_px: int = 0
## Outline width around the text, in pixels at 720 p height.
@export var outline_px: int = 0

@export_group("Points")
## Points shown per meter point (a 30 point touchdown shows 3,000 at 100).
@export var display_points_per_point: float = 0.0

@export_group("Yeet bar")
## Seconds the Yeet bar flashes when a row lands in it.
@export var gauge_pulse_s: float = 0.0

@export_group("Colors")
@export var text_color: Color = Color.WHITE
@export var style_color: Color = Color.WHITE
@export var total_color: Color = Color.WHITE
@export var outline_color: Color = Color.BLACK


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if max_rows < 1:
		errors.append("max_rows must be at least 1")
	for key: String in ["pop_in_s", "hold_s", "fly_s", "display_points_per_point", "gauge_pulse_s"]:
		var v := float(get(key))
		if not is_finite(v) or v <= 0.0:
			errors.append("%s must be positive" % key)
	for key: String in ["font_size_px", "total_font_size_px"]:
		if int(get(key)) <= 0:
			errors.append("%s must be positive" % key)
	for key: String in ["row_gap_px", "top_offset_px", "outline_px"]:
		if int(get(key)) < 0:
			errors.append("%s cannot be negative" % key)
	return errors
