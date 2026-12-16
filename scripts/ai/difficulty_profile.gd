# One difficulty level (issue #169, docs/gdd/07 difficulty table): Rookie, Pro,
# All-Pro or Legend. A profile holds only the GDD knobs the AI reads; every other
# tuning number comes from the base tunings in DifficultyLevels. ramp_d is where
# the level sits on the 0..1 difficulty ramp (docs/gdd/09) that DifficultyRamp
# blends along.
class_name DifficultyProfile
extends Resource

## How often and how well AI carriers use juke, spin and truck (GDD 07 table).
## SMART also counters the defender's tackle (see CarrierMoveAI).
enum MoveUsage { RARE, NORMAL, OFTEN, SMART }
## Rating nudge for a trailing human team (GDD 07 "Comeback assist").
enum ComebackAssist { STRONG, LIGHT, OFF }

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
## How much the QB moves in the pocket while he reads: 0 stands still, 1 full speed
## (OffenseAITuning.qb_pocket_move_share, issue #432).
@export_range(0.0, 1.0) var qb_pocket_move_share: float = 0.0
## Chance a pressured QB rolls out and keeps reading and throwing on the run
## (OffenseAITuning.qb_rollout_chance, issue #432).
@export_range(0.0, 1.0) var qb_rollout_chance: float = 0.0
## How hard CPU defenders hunt big hits and strips, 0 (off) to 1
## (DefenseAITuning.hunt_level, issue #464).
@export_range(0.0, 1.0) var hunt_level: float = 0.0
## How hard edge defenders contain a scrambling QB, 0 (off) to 1
## (DefenseAITuning.contain_level, issue #464).
@export_range(0.0, 1.0) var contain_level: float = 0.0
## How hard pursuit cuts off sideline wall-run entries, 0 (off) to 1
## (DefenseAITuning.wall_cutoff_level, issue #464).
@export_range(0.0, 1.0) var wall_cutoff_level: float = 0.0
## How smart the defenders play, 0 to 1 (DefenseAITuning.iq_level): pursuit
## turbo, the early QB run read, breaking down on the carrier, man lead and zone
## shading.
@export_range(0.0, 1.0) var defense_iq: float = 0.0
## Opponent calls the coach remembers; 0 turns tracking off (CoachAITuning).
@export var tendency_window: int = 0
## The coach audibles against the defensive look (CoachAITuning).
@export var audible_enabled: bool = false
## Points added to every rating of the AI team's players at match start
## (issue #179). Never applied to the human's team. GDD 07: -5, 0, +3, +6.
@export var opponent_rating_bonus: int = 0
## How AI carriers use moves (issue #179). The chance each usage gives is in
## DifficultyLevels (move_chance_*).
@export var move_usage: MoveUsage = MoveUsage.NORMAL
## Comeback assist this level starts with (the player can override it in
## gameplay/comeback_assist). The nudge sizes are in DifficultyLevels.
@export var comeback_assist: ComebackAssist = ComebackAssist.OFF


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("id is missing")
	if ramp_d < 0.0 or ramp_d > 1.0:
		errors.append("ramp_d must be between 0 and 1")
	if reaction_delay_s < 0.0:
		errors.append("reaction_delay_s must be 0 or more")
	for key: String in ["pursuit_angle_quality", "qb_read_accuracy", "qb_pocket_move_share",
			"qb_rollout_chance", "hunt_level", "contain_level", "wall_cutoff_level", "defense_iq"]:
		var v := float(get(key))
		if v < 0.0 or v > 1.0:
			errors.append("%s must be between 0 and 1" % key)
	if tendency_window < 0:
		errors.append("tendency_window must be 0 or more")
	if absi(opponent_rating_bonus) > PlayerData.RATING_MAX - PlayerData.RATING_MIN:
		errors.append("opponent_rating_bonus is larger than the rating range")
	return errors
