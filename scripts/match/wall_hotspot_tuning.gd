# Wall hotspot tuning (issue #516). The meter money lives in
# data/rules/yeet_meter_tuning.tres (fill_hotspot, hotspot_combo_bonus); this
# file holds the hotspot's own timing. Every value marked "Guess" is the
# gameplay programmer's starting point for the game-designer to tune.
class_name WallHotspotTuning
extends Resource

## Seconds the combo window stays open after a hotspot hit (issue #516): a
## carrier move that beats a tackle inside it pays hotspot_combo_bonus and
## raises the bigger HOTSPOT <MOVE>! banner. Short, so it reads as a reward for
## keeping the wall run going. Guess. 0 turns the combo off.
@export var hotspot_combo_s: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if hotspot_combo_s < 0.0:
		errors.append("hotspot combo window cannot be negative")
	return errors
