# Tackle contest and wall-pin tuning values (issue #21).
# Starting values for the game-designer to balance; the data file is
# data/rules/tackle_tuning.tres (docs/gdd/03, 04, 05).
class_name TackleTuning
extends Resource

## Seconds a carrier must be pinned against a wall by a defender before down
## (docs/gdd/03-rules-of-the-game.md: 1 second).
@export var wall_pin_duration_s: float = 0.0

@export_group("Fight for yards (issue #423)")
## A wrap tackle on a runner lets him drive the tackler forward before he goes down.
@export var fight_enabled := false
## The furthest a won fight carries the pile, in meters, and how long it takes at its
## shortest and longest (a bigger win takes longer).
@export var fight_max_m: float = 0.0
@export var fight_min_s: float = 0.0
@export var fight_max_s: float = 0.0
## Weight difference in kg that counts as a full advantage.
@export var fight_mass_scale_kg: float = 0.0
## How much weight, Strength and Break Tackle vs Tackling each count.
@export var fight_weight_mass: float = 0.0
@export var fight_weight_strength: float = 0.0
@export var fight_weight_skill: float = 0.0
## Random swing on the 0 to 1 fight score (seeded).
@export var fight_variance: float = 0.0
## A fight score at or under this stops the carrier on the spot (no extra yards).
@export var fight_stop_threshold: float = 0.0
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

## Fumbles (issue #120, docs/gdd/05: a big hit means more fumbles). Chance that
## a tackle which would put the carrier down knocks the ball loose instead (the
## play stays live). Guesses for the game-designer.
@export var wrap_fumble_chance: float = 0.0
@export var big_hit_fumble_chance: float = 0.0
## Added to the fumble chance when the tackler chose a big hit (turbo + tackle).
@export var big_hit_attempt_fumble_bonus: float = 0.0
## How much of the carrier's velocity the loose ball keeps (0 to 1).
@export var fumble_carry_share: float = 0.0
## Upward pop of the loose ball, in m/s.
@export var fumble_pop_mps: float = 0.0

## Big hit feel (issue #277). Guesses for the game-designer.
## Flat speed, in m/s, a big hit sends the carrier backward along the hit.
@export var big_hit_knockback_mps: float = 0.0
## Upward pop of that knockback, in m/s.
@export var big_hit_knockback_pop_mps: float = 0.0
## A carrier whose Turbo bar (0 to 1) is at or below this is out of Turbo.
@export var low_turbo_threshold: float = 0.0
## Added to a big hit's fumble chance when the carrier is out of Turbo.
@export var low_turbo_fumble_bonus: float = 0.0
## Seconds after a wall jump the carrier cannot be tackled (wall juke).
@export var wall_jump_iframe_s: float = 0.0

## Style-move & taunt fumble/strip risk (issue #270, GDD 03 and 05). Guesses.
## Multiplies fumble chance when tackled mid-style-move (LT + move).
@export var style_move_fumble_multiplier: float = 1.0
## Multiplies fumble chance when tackled mid-taunt.
@export var taunt_fumble_multiplier: float = 1.0
## Multiplies strip chance when swiped mid-taunt (GDD 03: easier to strip).
@export var taunt_strip_multiplier: float = 1.0

## Strip (issue #120): a short-range swipe at the ball that does not tackle.
## Guesses for the game-designer.
## How close the stripper must be to the carrier, in yards.
@export var strip_range_yd: float = 0.0
## Chance to knock the ball loose at an even matchup.
@export var strip_base_chance: float = 0.0
## How much a full +1.0 tackler advantage moves the strip chance.
@export var strip_advantage_shift: float = 0.0
## Seconds before the human may strip again, hit or miss (swipe cooldown).
@export var strip_cooldown_s: float = 0.0
## Extra seconds the stripper is out of the play after a miss.
@export var strip_miss_recover_s: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if wall_pin_duration_s <= 0.0:
		errors.append("wall pin duration must be positive")
	if momentum_scale <= 0.0:
		errors.append("momentum scale must be positive")
	if fight_max_m < 0.0 or fight_min_s < 0.0 or fight_max_s < fight_min_s or fight_variance < 0.0 \
			or fight_weight_mass < 0.0 or fight_weight_strength < 0.0 or fight_weight_skill < 0.0:
		errors.append("fight values cannot be negative and fight_max_s must be at least fight_min_s")
	if fight_enabled and (fight_max_m <= 0.0 or fight_max_s <= 0.0 or fight_mass_scale_kg <= 0.0
			or fight_weight_mass + fight_weight_strength + fight_weight_skill <= 0.0):
		errors.append("an enabled fight needs a positive distance, time, mass scale and weights")
	if fight_stop_threshold < 0.0 or fight_stop_threshold >= 1.0:
		errors.append("fight_stop_threshold must be between 0 and 1")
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
			dive_attempt_whiff_bonus, dive_attempt_big_hit_scale,
			strip_advantage_shift, strip_cooldown_s, strip_miss_recover_s,
			fumble_pop_mps, strip_range_yd, big_hit_knockback_mps,
			big_hit_knockback_pop_mps, wall_jump_iframe_s]:
		if s < 0.0:
			errors.append("shift and attempt modifiers cannot be negative")
	for c: float in [wrap_fumble_chance, big_hit_fumble_chance, big_hit_attempt_fumble_bonus,
			fumble_carry_share, strip_base_chance, low_turbo_threshold,
			low_turbo_fumble_bonus]:
		if c < 0.0 or c > 1.0:
			errors.append("fumble and strip chances must be between 0 and 1")
	for m: float in [style_move_fumble_multiplier, taunt_fumble_multiplier, taunt_strip_multiplier]:
		if not is_finite(m) or m < 1.0:
			errors.append("style and taunt fumble/strip multipliers must be at least 1")
	return errors
