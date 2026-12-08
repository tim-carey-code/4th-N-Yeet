# Defender moves that are not tackles (issue #120, docs/gdd/05: Y is jump, swat
# or pick). Values are guesses for the game-designer; the data file is
# data/players/defense_move_tuning.tres.
class_name DefenseMoveTuning
extends Resource

## A swat only starts when the pass comes down within this many meters of the
## defender (flat). Farther away the button does nothing. Guess.
@export var swat_range_m: float = 0.0
## Speed of the hop toward where the pass comes down, in m/s. Guess.
@export var swat_lunge_mps: float = 0.0
## How much higher the hands reach during the swat leap than a standing reach
## from the spot the defender planted, in meters. The catch resolver then
## decides: tip (incomplete), interception or nothing. Guess.
@export var swat_reach_bonus_m: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if swat_range_m <= 0.0:
		errors.append("swat range must be positive")
	if swat_lunge_mps < 0.0:
		errors.append("swat lunge cannot be negative")
	if swat_reach_bonus_m < 0.0:
		errors.append("swat reach bonus cannot be negative")
	return errors
