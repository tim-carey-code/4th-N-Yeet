# Comeback assist (issue #179, docs/gdd/07): a small rating nudge for the
# human's team while it trails. The sizes and the trigger live in
# DifficultyLevels (data/difficulty/difficulty_levels.tres); the level picks a
# default setting and the player can override it in gameplay/comeback_assist.
class_name ComebackNudge
extends RefCounted

## Value of the setting that means "use the difficulty level's own setting".
const FROM_LEVEL := &"default"


## The setting (DifficultyProfile.ComebackAssist) the option string asks for.
## Anything but strong, light or off follows the level.
static func resolve(option: StringName, level_setting: int) -> int:
	match option:
		&"strong":
			return DifficultyProfile.ComebackAssist.STRONG
		&"light":
			return DifficultyProfile.ComebackAssist.LIGHT
		&"off":
			return DifficultyProfile.ComebackAssist.OFF
	return level_setting


## Rating points to add to the human team's players. score_diff is the human
## team's score minus the other team's; the nudge applies only once it trails
## by comeback_trigger_points or more.
static func nudge(setting: int, score_diff: int, tunings: DifficultyRamp.Tunings) -> int:
	if tunings == null or score_diff > -tunings.comeback_trigger_points:
		return 0
	match setting:
		DifficultyProfile.ComebackAssist.STRONG:
			return tunings.comeback_strong_nudge
		DifficultyProfile.ComebackAssist.LIGHT:
			return tunings.comeback_light_nudge
	return 0
