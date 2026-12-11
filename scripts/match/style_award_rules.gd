# Data-driven style-point award rules (issue #481).
# Consolidates arcade style-point award values in data/rules/style_award_rules.tres
# with 0.0 script defaults per docs/decisions/0009-game-data-as-tres.md.
class_name StyleAwardRules
extends Resource

enum Award {
	STYLE_RUN_PER_SECOND,
	LATERAL_CHAIN_BONUS,
	DIVING_CATCH,
	FOURTH_DOWN_STOP,
	ANKLE_BREAKER,
	BANK_PASS,
	WALL_SLAM,
	TAUNT_COMPLETED,
	WALL_JUKE,
}

@export_group("Style Runs & Taunts")
## Style points awarded per second while the ball carrier is style-running.
@export var style_run_per_second: float = 0.0
## Maximum style-run points a team can earn in a single play.
@export var style_run_max_per_play: float = 0.0
## Style points awarded for a completed open-field taunt.
@export var taunt_completed: float = 0.0

@export_group("Offense Style Plays")
## Bonus style points per lateral beyond the first in a single play's chain.
@export var lateral_chain_bonus: float = 0.0
## Style points awarded for a diving or leaping catch.
@export var diving_catch: float = 0.0
## Style points awarded for a style evade / move that breaks a tackler's ankles.
@export var ankle_breaker: float = 0.0
## Style points awarded for a pass completed off an arena wall (bank pass).
@export var bank_pass: float = 0.0
## Style points awarded when a wall jump's i-frames beat a tackle.
@export var wall_juke: float = 0.0
## Multiplier applied to styled carrier moves (must be at least 1.0).
@export var style_move_multiplier: float = 0.0

@export_group("Defense Style Plays")
## Style points awarded to the defense for forcing a 4th-down stop.
@export var fourth_down_stop: float = 0.0
## Style points awarded to the defense for slamming/pinning the carrier into a wall.
@export var wall_slam: float = 0.0


## Returns the configured point value for an Award enum value.
func award_for(award: int) -> float:
	match award:
		Award.STYLE_RUN_PER_SECOND: return style_run_per_second
		Award.LATERAL_CHAIN_BONUS: return lateral_chain_bonus
		Award.DIVING_CATCH: return diving_catch
		Award.FOURTH_DOWN_STOP: return fourth_down_stop
		Award.ANKLE_BREAKER: return ankle_breaker
		Award.BANK_PASS: return bank_pass
		Award.WALL_SLAM: return wall_slam
		Award.TAUNT_COMPLETED: return taunt_completed
		Award.WALL_JUKE: return wall_juke
	return 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in [
		"style_run_per_second",
		"style_run_max_per_play",
		"taunt_completed",
		"lateral_chain_bonus",
		"diving_catch",
		"ankle_breaker",
		"bank_pass",
		"wall_juke",
		"fourth_down_stop",
		"wall_slam",
	]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if style_run_per_second > 0.0 and style_run_max_per_play < style_run_per_second:
		errors.append("style_run_max_per_play must be at least style_run_per_second when style_run_per_second > 0")
	if style_move_multiplier < 1.0:
		errors.append("style_move_multiplier must be at least 1.0")
	return errors
