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

@export_group("Carrier move usage (issue #179, guesses)")
## Chance an AI carrier uses a move at each decision when a defender is close,
## by DifficultyProfile.MoveUsage. GDD 07 only names the words. Guesses.
@export_range(0.0, 1.0) var move_chance_rare: float = 0.0
@export_range(0.0, 1.0) var move_chance_normal: float = 0.0
@export_range(0.0, 1.0) var move_chance_often: float = 0.0
@export_range(0.0, 1.0) var move_chance_smart: float = 0.0

@export_group("Comeback assist (issue #179, guesses)")
## Rating points added to every player of the trailing human team, by setting.
@export var comeback_strong_nudge: int = 0
@export var comeback_light_nudge: int = 0
## The nudge starts when the human team trails by at least this many points.
@export var comeback_trigger_points: int = 0

@export_group("Season ramp (GDD 09)")
## Added to both ends of the season's d range each new season.
@export var season_step: float = 0.0
## Highest d the ramp reaches.
@export_range(0.0, 1.0) var d_max: float = 1.0


## Chance an AI carrier uses a move at one decision, for a usage.
func move_chance(usage: int) -> float:
	match usage:
		DifficultyProfile.MoveUsage.RARE:
			return move_chance_rare
		DifficultyProfile.MoveUsage.OFTEN:
			return move_chance_often
		DifficultyProfile.MoveUsage.SMART:
			return move_chance_smart
	return move_chance_normal


## Rating points for a comeback assist setting (DifficultyProfile.ComebackAssist).
func comeback_nudge(setting: int) -> int:
	match setting:
		DifficultyProfile.ComebackAssist.STRONG:
			return comeback_strong_nudge
		DifficultyProfile.ComebackAssist.LIGHT:
			return comeback_light_nudge
	return 0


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
	for chance in [move_chance_rare, move_chance_normal, move_chance_often, move_chance_smart]:
		if chance < 0.0 or chance > 1.0:
			errors.append("move chances must be between 0 and 1")
			break
	if move_chance_rare > move_chance_normal or move_chance_normal > move_chance_often:
		errors.append("move chances must rise from Rare to Often")
	if comeback_strong_nudge < comeback_light_nudge or comeback_light_nudge < 0:
		errors.append("comeback nudges need 0 <= light <= strong")
	if comeback_trigger_points < 0:
		errors.append("comeback_trigger_points must be 0 or more")
	if season_step < 0.0:
		errors.append("season_step must be 0 or more")
	if d_max < 0.0 or d_max > 1.0:
		errors.append("d_max must be between 0 and 1")
	return errors
