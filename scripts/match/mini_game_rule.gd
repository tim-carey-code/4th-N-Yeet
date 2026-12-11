# Rule configuration for a Street Mini-Game played inside the real Match / Arena
# (issue #482). Data resources live in data/rules/.
class_name MiniGameRule
extends Resource

enum ChallengeType { JUMP_BALL_WALL_CATCH, CRUSH_THE_CARRIER }
enum EndCondition { TIMED, REPS }

@export var id: StringName = &""
@export var title_key: StringName = &""
@export var description_key: StringName = &""
@export var challenge_type: ChallengeType = ChallengeType.JUMP_BALL_WALL_CATCH
@export var end_condition: EndCondition = EndCondition.TIMED
## Round duration in seconds when end_condition == TIMED.
@export var duration_sec: float = 60.0
## Number of reps (plays) when end_condition == REPS.
@export var target_reps: int = 5
## True when the human plays offense (e.g. Jump-Ball / Wall-Catch); false for defense (Crush the Carrier).
@export var human_on_offense: bool = true
## Ball spot for every rep, in yards from the offense's own goal line.
@export var start_spot_yd: float = 25.0

@export_group("Scoring")
@export var points_per_completion: int = 10
@export var points_per_wall_catch: int = 25
@export var points_per_touchdown: int = 15
@export var points_per_tackle: int = 10
@export var points_per_big_hit: int = 25
@export var points_per_fumble: int = 20
@export var points_per_sack: int = 15

@export_group("Medal Tiers")
@export var bronze_score: int = 30
@export var silver_score: int = 60
@export var gold_score: int = 100


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("mini-game id is empty")
	if title_key == &"":
		errors.append("mini-game title_key is empty")
	if not ChallengeType.values().has(challenge_type):
		errors.append("invalid challenge_type")
	if not EndCondition.values().has(end_condition):
		errors.append("invalid end_condition")
	if end_condition == EndCondition.TIMED and duration_sec <= 0.0:
		errors.append("duration_sec must be positive for TIMED mini-games")
	if end_condition == EndCondition.REPS and target_reps <= 0:
		errors.append("target_reps must be positive for REPS mini-games")
	if start_spot_yd <= 0.0:
		errors.append("start_spot_yd must be positive")
	if points_per_completion < 0 or points_per_wall_catch < 0 or points_per_touchdown < 0 \
			or points_per_tackle < 0 or points_per_big_hit < 0 or points_per_fumble < 0 \
			or points_per_sack < 0:
		errors.append("point values cannot be negative")
	if bronze_score < 0 or silver_score < bronze_score or gold_score < silver_score:
		errors.append("medal score thresholds must be non-negative and ascending")
	return errors


## Returns the translation key for the medal tier earned by score, or &"" if below bronze.
func tier_key_for_score(score: int) -> StringName:
	if score >= gold_score:
		return &"HUD_MINIGAME_TIER_GOLD"
	if score >= silver_score:
		return &"HUD_MINIGAME_TIER_SILVER"
	if score >= bronze_score:
		return &"HUD_MINIGAME_TIER_BRONZE"
	return &"HUD_MINIGAME_TIER_NONE"
