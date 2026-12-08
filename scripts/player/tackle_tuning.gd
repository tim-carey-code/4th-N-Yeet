# Tackle contest and wall-pin tuning values (issue #21).
# Starting values for the game-designer to balance; the data file is
# data/rules/tackle_tuning.tres (docs/gdd/03, 04, 05).
class_name TackleTuning
extends Resource

## Seconds a carrier must be pinned against a wall by a defender before down
## (docs/gdd/03-rules-of-the-game.md: 1 second).
@export var wall_pin_duration_s: float = 0.0
## Momentum difference (kg * m/s) that counts as a full 1.0 momentum advantage.
@export var momentum_scale: float = 0.0
## How strongly momentum difference shifts the contest (0 to 1).
@export var momentum_weight: float = 0.0
## How strongly rating difference shifts the contest (0 to 1).
@export var rating_weight: float = 0.0
## Share of Tackling vs Hit Power on the tackler's rating score (0 to 1).
@export var tackling_rating_share: float = 0.0
## Share of Break Tackle vs Strength on the carrier's rating score (0 to 1).
@export var break_tackle_rating_share: float = 0.0

## Base outcome weights at an even matchup (advantage = 0) on a standard wrap.
@export var broken_tackle_base: float = 0.0
@export var stumble_base: float = 0.0
@export var wrap_base: float = 0.0
@export var big_hit_base: float = 0.0

## How much a full +1.0 tackler advantage shifts each weight.
@export var broken_tackle_shift: float = 0.0
@export var stumble_shift: float = 0.0
@export var wrap_shift: float = 0.0
@export var big_hit_shift: float = 0.0

## Modifiers for big-hit and dive tackle attempts (docs/gdd/05: big hit has
## more big hits and more whiffs).
@export var big_hit_attempt_big_hit_bonus: float = 0.0
@export var big_hit_attempt_whiff_bonus: float = 0.0
@export var dive_attempt_whiff_bonus: float = 0.0
@export var dive_attempt_big_hit_scale: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if wall_pin_duration_s <= 0.0:
		errors.append("wall pin duration must be positive")
	if momentum_scale <= 0.0:
		errors.append("momentum scale must be positive")
	if momentum_weight < 0.0 or rating_weight < 0.0 or (momentum_weight + rating_weight) <= 0.0:
		errors.append("momentum and rating weights must be non-negative with a positive sum")
	if tackling_rating_share < 0.0 or tackling_rating_share > 1.0:
		errors.append("tackling rating share must be between 0 and 1")
	if break_tackle_rating_share < 0.0 or break_tackle_rating_share > 1.0:
		errors.append("break tackle rating share must be between 0 and 1")
	for w: float in [broken_tackle_base, stumble_base, wrap_base, big_hit_base]:
		if w < 0.0:
			errors.append("base outcome weights cannot be negative")
	if (broken_tackle_base + stumble_base + wrap_base + big_hit_base) <= 0.0:
		errors.append("base outcome weights must sum to more than 0")
	for s: float in [broken_tackle_shift, stumble_shift, wrap_shift, big_hit_shift,
			big_hit_attempt_big_hit_bonus, big_hit_attempt_whiff_bonus,
			dive_attempt_whiff_bonus, dive_attempt_big_hit_scale]:
		if s < 0.0:
			errors.append("shift and attempt modifiers cannot be negative")
	return errors
