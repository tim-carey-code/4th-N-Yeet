# One difficulty level (issue #169, docs/gdd/07 difficulty table): Rookie, Pro,
# All-Pro or Legend. A profile holds only the GDD knobs the AI reads; every other
# tuning number comes from the base tunings in DifficultyLevels. ramp_d is where
# the level sits on the 0..1 difficulty ramp (docs/gdd/09) that DifficultyRamp
# blends along.
class_name DifficultyProfile
extends Resource

## Settings value (gameplay/difficulty), e.g. &"all_pro".
@export var id: StringName = &""
@export var display_name: String = ""
## Place on the 0..1 ramp. Levels are blended between their ramp_d values.
@export_range(0.0, 1.0) var ramp_d: float = 0.0

@export_group("GDD 07 knobs")
## Seconds before man coverage and pursuit react (DefenseAITuning).
@export var reaction_delay_s: float = 0.0
## 0 chases the carrier, 1 aims at the intercept point (DefenseAITuning).
@export_range(0.0, 1.0) var pursuit_angle_quality: float = 0.0
## Chance the QB reads a window right (OffenseAITuning).
@export_range(0.0, 1.0) var qb_read_accuracy: float = 0.0
## Opponent calls the coach remembers; 0 turns tracking off (CoachAITuning).
@export var tendency_window: int = 0
## The coach audibles against the defensive look (CoachAITuning).
@export var audible_enabled: bool = false


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("id is missing")
	if ramp_d < 0.0 or ramp_d > 1.0:
		errors.append("ramp_d must be between 0 and 1")
	if reaction_delay_s < 0.0:
		errors.append("reaction_delay_s must be 0 or more")
	for key: String in ["pursuit_angle_quality", "qb_read_accuracy"]:
		var v := float(get(key))
		if v < 0.0 or v > 1.0:
			errors.append("%s must be between 0 and 1" % key)
	if tendency_window < 0:
		errors.append("tendency_window must be 0 or more")
	return errors
