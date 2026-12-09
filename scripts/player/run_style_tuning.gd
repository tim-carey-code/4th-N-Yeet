# How one kind of runner moves on the character model (issue #287): lean, bank,
# bob and sway layered on the visual node, plus a stride rate and an optional
# sprint clip. PlayerVisualTuning holds one per archetype group; the values are
# guesses for the game-designer and technical-artist to tune by eye.
class_name RunStyleTuning
extends Resource

## Forward lean, in degrees, at full sprint speed.
@export var lean_deg_at_sprint: float = 0.0
## Extra forward lean, in degrees, per m/s^2 of acceleration (leans back a little
## when braking).
@export var accel_lean_deg_per_mps2: float = 0.0
## Most forward lean, in degrees.
@export var max_lean_deg: float = 0.0
## Roll into a turn: degrees per radian per second of turn rate, at full sprint.
@export var bank_deg_per_rad_s: float = 0.0
## Most roll into a turn, in degrees.
@export var max_bank_deg: float = 0.0
## Height of the stride bounce, in meters, at full sprint.
@export var bob_m: float = 0.0
## Side-to-side shoulder twist, in degrees, at full sprint.
@export var sway_deg: float = 0.0
## Multiplier on the clip's playback rate. Above 1 steps faster, below 1 slower.
@export var cadence_scale: float = 1.0
## A sprint clip to use for this style instead of `Sprint`. Empty, or a name the
## model does not have, keeps `Sprint`. Lets distinct run clips plug in as data.
@export var sprint_clip: StringName = &""


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["lean_deg_at_sprint", "accel_lean_deg_per_mps2", "max_lean_deg",
			"bank_deg_per_rad_s", "max_bank_deg", "bob_m", "sway_deg"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if cadence_scale <= 0.0:
		errors.append("cadence_scale must be above 0")
	return errors
