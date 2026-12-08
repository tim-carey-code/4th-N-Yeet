# Every difficulty level and the base AI tunings they adjust (issue #169).
# Data file: data/difficulty/difficulty_levels.tres. The base tunings are the Pro
# defaults; a level only changes the GDD 07 knobs (see DifficultyProfile).
class_name DifficultyLevels
extends Resource

## Easiest first, with rising ramp_d.
@export var profiles: Array[DifficultyProfile] = []
## Level used when none is chosen or the chosen id is unknown.
@export var default_id: StringName = &"pro"
@export var base_offense: OffenseAITuning
@export var base_defense: DefenseAITuning
@export var base_coach: CoachAITuning

@export_group("Season ramp (GDD 09)")
## Added to both ends of the season's d range each new season.
@export var season_step: float = 0.0
## Highest d the ramp reaches.
@export_range(0.0, 1.0) var d_max: float = 1.0


## The level with this id, or null.
func profile(id: StringName) -> DifficultyProfile:
	for p in profiles:
		if p != null and p.id == id:
			return p
	return null


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if profiles.is_empty():
		errors.append("no profiles")
	var seen := {}
	var last_d := -1.0
	for p in profiles:
		if p == null:
			errors.append("a profile is missing")
			continue
		for e in p.validate():
			errors.append("%s: %s" % [p.id, e])
		if seen.has(p.id):
			errors.append("profile id %s is used twice" % p.id)
		seen[p.id] = true
		if p.ramp_d <= last_d:
			errors.append("profiles must be in rising ramp_d order (%s)" % p.id)
		last_d = p.ramp_d
	if profile(default_id) == null:
		errors.append("default_id %s is not a profile" % default_id)
	if base_offense == null or base_defense == null or base_coach == null:
		errors.append("a base tuning is missing")
	else:
		for e in base_offense.validate() + base_defense.validate() + base_coach.validate():
			errors.append("base: %s" % e)
	if season_step < 0.0:
		errors.append("season_step must be 0 or more")
	if d_max < 0.0 or d_max > 1.0:
		errors.append("d_max must be between 0 and 1")
	return errors
