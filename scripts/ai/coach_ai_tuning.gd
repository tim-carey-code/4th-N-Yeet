# Coach AI play-calling, tendency tracking, try decision, and audible tuning
# (issue #78, docs/gdd/07-ai-play-calling-players-and-difficulty.md).
# All gameplay tuning numbers live in data/difficulty/*.tres; one profile per
# difficulty level (Rookie / Pro / All-Pro / Legend).
class_name CoachAITuning
extends Resource

@export_group("Top-level weights")
## Weight applied to situational fit (down, distance, field position, score, clock).
@export var situation_weight: float = 0.0
## Weight applied to counter value against the opponent's recent call tendencies.
@export var counter_weight: float = 0.0
## Maximum random jitter added per play during pick_play() to keep calls varied.
@export var randomness_weight: float = 0.0

@export_group("Tendency tracking")
## Number of recent opponent calls tracked (GDD 07: 0 Rookie, 5 Pro, 10 All-Pro/Legend).
@export var tendency_window: int = 0
## Reference tendency_window where counter scaling reaches 1.0 (e.g. 10 for All-Pro/Legend).
@export var tendency_scale_reference: int = 0
## Weight multiplier (0..1) for secondary counter matchups in counter_score().
@export var secondary_counter_scale: float = 0.0
## Adaptive memory weight (#341): scales CoachMemory's efficiency/spam/fatigue
## adjustment in score_play(). 0 turns adaptive memory off.
@export var memory_weight: float = 0.0
## Multiplier for countering opponent play-name spam (#341).
@export var spam_counter_scale: float = 0.8
## Penalty scale for repeating the coach's own exact play (#341).
@export var repeat_penalty_scale: float = 0.5
## Extra counter bonus for defensive wall plays (Wall Trap) vs wall-play spam.
@export var wall_counter_bonus: float = 0.0
## Extra counter bonus for deep coverage (Cover 2 Sink / Prevent) vs deep pass spam.
@export var deep_coverage_counter_bonus: float = 0.0
## Extra counter bonus for QB Spy / contain vs scramble/QB-run and pass spam.
@export var spy_counter_bonus: float = 0.0
## Extra counter bonus for blitz / box looks vs run spam.
@export var run_box_counter_bonus: float = 0.0

@export_group("Situation thresholds")
## Yards to go at or below this counts as short yardage.
@export var short_yardage_yd: float = 0.0
## Yards to go at or above this counts as long yardage.
@export var long_yardage_yd: float = 0.0
## Distance from the opponent's goal line at or below this counts as red zone.
@export var red_zone_yd: float = 0.0
## Distance from own goal line at or below this counts as backed up.
@export var backed_up_yd: float = 0.0
## Seconds remaining in a late quarter at or below this triggers late-clock strategy.
@export var late_clock_s: float = 0.0
## Score lead at or above this triggers clock-protecting / prevent tendencies late.
@export var protect_lead_margin: int = 0
## Score deficit magnitude at or above this triggers aggressive catch-up calls.
@export var trail_aggressively_margin: int = 0
## Quarter number at or above which late-game clock logic activates.
@export var late_quarter: int = 0
## Down number at or above which long-yardage passing-down logic activates (e.g. 3rd/4th).
@export var passing_down: int = 0
## Down number treated as final/money down.
@export var fourth_down: int = 0

@export_group("Situation fit bonuses")
## Score bonus when a play category strongly fits the situation.
@export var primary_fit_bonus: float = 0.0
## Score bonus when a play category moderately fits the situation.
@export var secondary_fit_bonus: float = 0.0
## Score penalty when a play category clashes with the situation.
@export var mismatch_penalty: float = 0.0
## Base penalty keeping trick / prevent plays situational in neutral game states.
@export var rare_category_penalty: float = 0.0
## Extra boost for deep passes when trailing late or in desperation.
@export var desperation_deep_bonus: float = 0.0
## Extra boost for trick plays when trailing late or in desperation.
@export var desperation_trick_bonus: float = 0.0
## Extra boost for offensive wall plays when trailing late or in desperation.
@export var desperation_wall_bonus: float = 0.0
## Extra aggression bonus on 4th down when trailing late or in desperation.
@export var fourth_down_desperation_bonus: float = 0.0
## Extra ball-control run bonus when protecting a late lead.
@export var protect_lead_run_bonus: float = 0.0
## Extra safe coverage bonus (Prevent / Cover 2) when protecting a late lead.
@export var protect_lead_coverage_bonus: float = 0.0

@export_group("Try decision (1-pt run vs 2-pt pass)")
## Deficit magnitude at or above which the coach leans heavily toward a 2-pt pass try.
@export var try_pass_trailing_min: int = 0
## Probability (0..1) of picking a 2-pt pass try in a neutral score state.
@export var try_pass_base_chance: float = 0.0
## Probability (0..1) of picking a 2-pt pass try when trailing.
@export var try_pass_trailing_chance: float = 0.0
## Probability (0..1) of picking a 2-pt pass try when leading.
@export var try_pass_leading_chance: float = 0.0
## Probability (0..1) of a 2-pt pass try late in the game (late_quarter, late_clock_s)
## while still tied or trailing after the touchdown: one possession is all that is left.
@export var try_pass_late_trailing_chance: float = 0.0
## Probability (0..1) of a 2-pt pass try late in the game with a lead of at least
## protect_lead_margin: take the safe point and run the clock.
@export var try_pass_late_leading_chance: float = 0.0

@export_group("Audibles")
## Whether the coach reads the defensive look and audibles at the line (Legend tier).
@export var audible_enabled: bool = false
## Minimum defenders near the line of scrimmage to count as a heavy box vs a run.
@export var audible_heavy_box_min: int = 0
## Minimum deep safeties to count as a deep shell vs a deep pass.
@export var audible_deep_shell_min: int = 0


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if situation_weight < 0.0 or counter_weight < 0.0 or randomness_weight < 0.0:
		errors.append("Top-level weights cannot be negative")
	if situation_weight == 0.0 and counter_weight == 0.0:
		errors.append("At least one of situation_weight or counter_weight must be positive")
	if tendency_window < 0:
		errors.append("tendency_window cannot be negative")
	if tendency_scale_reference < 0:
		errors.append("tendency_scale_reference cannot be negative")
	if secondary_counter_scale < 0.0 or secondary_counter_scale > 1.0:
		errors.append("secondary_counter_scale must be between 0 and 1")
	if memory_weight < 0.0 or spam_counter_scale < 0.0 or repeat_penalty_scale < 0.0:
		errors.append("adaptive memory weights cannot be negative")
	if wall_counter_bonus < 0.0 or deep_coverage_counter_bonus < 0.0 or spy_counter_bonus < 0.0 or run_box_counter_bonus < 0.0:
		errors.append("Play-specific counter bonuses cannot be negative")
	if short_yardage_yd <= 0.0 or long_yardage_yd <= short_yardage_yd:
		errors.append("long_yardage_yd must be greater than positive short_yardage_yd")
	if red_zone_yd <= 0.0 or backed_up_yd <= 0.0:
		errors.append("red_zone_yd and backed_up_yd must be positive")
	if late_clock_s <= 0.0:
		errors.append("late_clock_s must be positive")
	if protect_lead_margin <= 0 or trail_aggressively_margin <= 0:
		errors.append("Score margins must be positive")
	if late_quarter <= 0 or passing_down <= 0 or fourth_down < passing_down:
		errors.append("late_quarter, passing_down must be positive and fourth_down >= passing_down")
	if primary_fit_bonus <= 0.0 or secondary_fit_bonus < 0.0 or mismatch_penalty < 0.0 or rare_category_penalty < 0.0:
		errors.append("Fit bonuses/penalties must be non-negative and primary_fit_bonus positive")
	if desperation_deep_bonus < 0.0 or desperation_trick_bonus < 0.0 or desperation_wall_bonus < 0.0 \
			or fourth_down_desperation_bonus < 0.0 or protect_lead_run_bonus < 0.0 or protect_lead_coverage_bonus < 0.0:
		errors.append("Situational aggression/clock bonuses cannot be negative")
	if try_pass_trailing_min <= 0:
		errors.append("try_pass_trailing_min must be positive")
	for key: String in ["try_pass_base_chance", "try_pass_trailing_chance", "try_pass_leading_chance",
			"try_pass_late_trailing_chance", "try_pass_late_leading_chance"]:
		var chance := float(get(key))
		if chance < 0.0 or chance > 1.0:
			errors.append("%s must be between 0 and 1" % key)
	if audible_heavy_box_min <= 0 or audible_deep_shell_min <= 0:
		errors.append("Audible defender thresholds must be positive")
	return errors
