# Live-play HUD declutter (issue #790, Haymaker): during a play the HUD shrinks to a
# small score bug top left with a thin Yeet bar under it; the details plate, the full
# Yeet panel and the momentum panel come back between plays. The Yeet bar pulses as it
# fills and flashes when full. Values live in data/ui/live_hud_tuning.tres with 0 script
# defaults, per docs/decisions/0009-game-data-as-tres.md. All numbers are guesses
# (Haymaker: over-tune, then dial back from the playtest).
class_name LiveHudTuning
extends Resource

@export_group("When")
## Match phases (MatchStateMachine.Phase values) that use the small live HUD.
@export var compact_phases: PackedInt32Array = PackedInt32Array()
## Seconds the score bug takes to slide and settle when it switches size.
@export var transition_s: float = 0.0

@export_group("Score bug")
## Size of the live score bug against the full one (fonts, logos and padding).
@export var bug_scale: float = 0.0

@export_group("Thin Yeet bar")
## Thin bar under the live score bug, in pixels at 720 p height (x: width, y: height).
## A width of 0 matches the score bug's width.
@export var thin_bar_size_px: Vector2 = Vector2.ZERO
## Gap between the score bug and the thin bar, in pixels at 720 p height.
@export var thin_bar_gap_px: float = 0.0
## Font size of the button tag at the end of a full thin bar, in pixels at 720 p height.
@export var thin_tag_font_px: int = 0

@export_group("Pulse and flash")
## Seconds a Yeet bar glows brighter after it gains points.
@export var fill_pulse_s: float = 0.0
## How much brighter a pulsing bar gets at the start of the pulse (1 = no change).
@export var fill_pulse_gain: float = 0.0
## How much taller the thin bar gets at the start of a pulse (1 = no change).
@export var fill_pulse_grow: float = 0.0
## Flashes per second of a full (ready) Yeet bar.
@export var ready_flash_hz: float = 0.0
## Brightest a flashing ready bar gets (1 = no change).
@export var ready_flash_gain: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["transition_s", "bug_scale", "fill_pulse_s", "ready_flash_hz"]:
		var v := float(get(key))
		if not is_finite(v) or v <= 0.0:
			errors.append("%s must be positive" % key)
	if bug_scale > 1.0:
		errors.append("bug_scale cannot be bigger than the full board (1)")
	for key: String in ["fill_pulse_gain", "fill_pulse_grow", "ready_flash_gain"]:
		if float(get(key)) < 1.0:
			errors.append("%s must be at least 1" % key)
	if thin_bar_size_px.x < 0.0 or thin_bar_size_px.y <= 0.0:
		errors.append("thin_bar_size_px needs a height and no negative width")
	if thin_bar_gap_px < 0.0:
		errors.append("thin_bar_gap_px cannot be negative")
	if thin_tag_font_px <= 0:
		errors.append("thin_tag_font_px must be positive")
	for phase in compact_phases:
		if phase < 0:
			errors.append("compact_phases has a negative phase")
	return errors


## True when a match phase uses the small live HUD.
func is_compact(phase: int) -> bool:
	return compact_phases.has(phase)
