# Numbers for the grab prompt (Haymaker): the "mash to break free" words over a
# grabbed human carrier, and "tackle again to throw him" over a human grabber.
class_name GrabPromptTuning
extends Resource

## Font size of the big line and the hint under it, in px at 800 px tall.
@export var font_px: int = 0
@export var hint_font_px: int = 0
@export var outline_px: int = 0
## Metres above the carrier's feet the prompt sits.
@export var anchor_height_m: float = 0.0
## The bar under the words: size in px at 800 px tall, and its gap below the hint.
@export var bar_width_px: float = 0.0
@export var bar_height_px: float = 0.0
@export var bar_gap_px: float = 0.0
## The words pulse this much bigger and back, this many times a second.
@export var pulse_scale: float = 0.0
@export var pulse_hz: float = 0.0
@export var text_color := Color.WHITE
@export var outline_color := Color.BLACK
@export var hint_color := Color.WHITE
@export var bar_back_color := Color.BLACK
@export var bar_fill_color := Color.WHITE


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if font_px <= 0 or hint_font_px <= 0 or outline_px < 0:
		errors.append("font sizes must be above 0 and the outline not negative")
	if bar_width_px <= 0.0 or bar_height_px <= 0.0 or bar_gap_px < 0.0:
		errors.append("the bar needs a size above 0 and a gap not below 0")
	if pulse_scale < 0.0 or pulse_hz < 0.0:
		errors.append("the pulse cannot be negative")
	return errors
