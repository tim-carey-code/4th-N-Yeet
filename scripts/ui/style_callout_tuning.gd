# Style callouts (issue #790, Haymaker): short, loud, on-screen words near the play
# when a style move lands (JUKE!, SPIN!) or a big moment happens (SACK!, PICKED!),
# stamped in with a white-hot slash, with the style points earned and a chain counter
# for moves strung together. Values live in data/ui/style_callout_tuning.tres with 0
# script defaults, per docs/decisions/0009-game-data-as-tres.md. All numbers are
# guesses (Haymaker: over-tune, then dial back from the playtest).
class_name StyleCalloutTuning
extends Resource

@export_group("Size")
## Font size of a style move callout (JUKE!), in pixels at 720 p height.
@export var style_font_px: int = 0
## Font size of a big moment callout (SACK!, PICKED!), in pixels at 720 p height.
@export var big_font_px: int = 0
## Font size of the points chip under a callout, in pixels at 720 p height.
@export var points_font_px: int = 0
## Font size of the chain counter under a callout, in pixels at 720 p height.
@export var chain_font_px: int = 0
## Outline around callout text, in pixels at 720 p height.
@export var outline_px: int = 0
## Width of the molten glow around callout text, in pixels at 720 p height.
@export var glow_px: int = 0

@export_group("Motion")
## Seconds a callout takes to punch in from big to its size.
@export var punch_s: float = 0.0
## How big a callout starts when it punches in (1 = its own size).
@export var punch_from_scale: float = 0.0
## Tilt of a callout, in degrees (negative leans it forward).
@export var tilt_deg: float = 0.0
## Seconds a style callout stays at full size.
@export var style_hold_s: float = 0.0
## Seconds a big moment callout stays at full size.
@export var big_hold_s: float = 0.0
## Seconds a callout takes to fade out.
@export var out_s: float = 0.0
## How far a callout drifts up while it fades, in pixels at 720 p height.
@export var rise_px: float = 0.0
## Seconds a big moment callout shakes after it lands (0 = no shake).
@export var big_shake_s: float = 0.0
## How far a big moment callout shakes, in pixels at 720 p height.
@export var big_shake_px: float = 0.0

@export_group("Slash")
## Seconds the white-hot slash takes to cut across behind the words.
@export var slash_s: float = 0.0
## Seconds the slash takes to fade after it cuts.
@export var slash_fade_s: float = 0.0
## Slash length against the width of the words.
@export var slash_length: float = 0.0
## Slash thickness against the height of the words.
@export var slash_thickness: float = 0.0

@export_group("Placement")
## How far above the player's head the callout sits, in pixels at 720 p height.
@export var lift_px: float = 0.0
## Height above the player's feet that is projected to the screen, in meters.
@export var anchor_height_m: float = 0.0
## Space kept clear at the screen edges, as a share of the screen height.
@export var edge_margin_frac: float = 0.0
## Space kept clear at the top of the screen for the score bug, in pixels at 720 p height.
@export var top_clear_px: float = 0.0
## Lowest a callout may sit, as a share of the screen height from the top.
@export var lowest_frac: float = 0.0
## Most callouts on screen at once; a newer one ends the oldest.
@export var max_active: int = 0

@export_group("Points and chains")
## Seconds a Yeet Meter award waits for a move's callout to attach its points to.
## Awards with no callout after this show their own callout if they are style plays.
@export var merge_window_s: float = 0.0
## Seconds after a style callout in which the same team's next one extends the chain.
@export var chain_window_s: float = 0.0
## Award kinds that never get their own callout (they still add points to one).
@export var quiet_kinds: Array[StringName] = []

@export_group("Colors")
## Style move words: chrome white with a molten glow.
@export var style_color: Color = Color.WHITE
@export var glow_color: Color = Color.WHITE
@export var outline_color: Color = Color.BLACK
@export var slash_color: Color = Color.WHITE
## Big moment words by kind.
@export var big_hit_color: Color = Color.WHITE
@export var turnover_color: Color = Color.WHITE
@export var highlight_color: Color = Color.WHITE
## The points chip: a molten plate with dark text.
@export var chip_color: Color = Color.WHITE
@export var chip_text_color: Color = Color.BLACK
@export var chain_color: Color = Color.WHITE

@export_group("Sound")
## Cue ids played with a callout (from the sound list; silent until the cue exists in
## data/audio/sfx_catalog.tres). Empty means no sound.
@export var style_cue: StringName = &""
@export var big_cue: StringName = &""
@export var chain_cue: StringName = &""


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["style_font_px", "big_font_px", "points_font_px", "chain_font_px", "max_active"]:
		if int(get(key)) <= 0:
			errors.append("%s must be positive" % key)
	for key: String in ["outline_px", "glow_px"]:
		if int(get(key)) < 0:
			errors.append("%s cannot be negative" % key)
	for key: String in ["punch_s", "style_hold_s", "big_hold_s", "out_s", "slash_s", "slash_fade_s",
			"merge_window_s", "chain_window_s", "slash_length", "slash_thickness"]:
		var v := float(get(key))
		if not is_finite(v) or v <= 0.0:
			errors.append("%s must be positive" % key)
	for key: String in ["rise_px", "big_shake_s", "big_shake_px", "lift_px", "anchor_height_m",
			"top_clear_px"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if punch_from_scale < 1.0:
		errors.append("punch_from_scale must be at least 1")
	if edge_margin_frac < 0.0 or edge_margin_frac >= 0.5:
		errors.append("edge_margin_frac must be between 0 and 0.5")
	if lowest_frac <= 0.0 or lowest_frac > 1.0:
		errors.append("lowest_frac must be between 0 and 1")
	return errors
