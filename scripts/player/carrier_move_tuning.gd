# Ball carrier move values: juke, spin and dive (issue #118). Starting values
# come from docs/gdd/05-core-gameplay-and-controls.md (Ball carrier moves:
# juke "sharp side-step that freezes a defender", spin "360 spin, beats arm
# tackles, costs speed", dive "extra yards or the goal line"). The GDD gives no
# numbers, so every value is a Guess for the game-designer to tune; the data
# file is data/players/carrier_move_tuning.tres. Ratings (Agility, Elusiveness,
# Balance, Speed; docs/gdd/08) are hooks only: rating_chance_shift is 0 so every
# player uses the flat values below until ratings exist.
class_name CarrierMoveTuning
extends Resource

## Slowest the carrier may be going and still start a juke or spin, in m/s.
## You cannot juke standing still. Guess.
@export var min_speed_mps: float = 0.0

## Juke: sideways distance covered by one side-step, in meters. Guess.
@export var juke_distance_m: float = 0.0
## Juke: how long the side-step lasts, in seconds. Guess.
@export var juke_duration_s: float = 0.0
## Juke: share of run speed lost when it starts (0 to 1). Guess.
@export var juke_speed_cost: float = 0.0
## Juke: seconds before another juke may start, counted from the start. Guess.
@export var juke_cooldown_s: float = 0.0
## Juke: seconds after it starts that a defender's tackle attempt can lose to
## it (the "freeze"). Guess.
@export var juke_freeze_window_s: float = 0.0
## Juke: a defender within this distance when it starts is fooled; farther
## defenders are not, in meters. Guess.
@export var juke_freeze_range_m: float = 0.0
## Juke: chance a tackle attempt inside the window and range whiffs, 0 to 1.
## Same for wraps, big hits and dive tackles. Guess.
@export var juke_evade_chance: float = 0.0

## Spin: how long the 360 lasts, in seconds. Guess.
@export var spin_duration_s: float = 0.0
## Spin: share of run speed lost when it starts (0 to 1). Guess.
@export var spin_speed_cost: float = 0.0
## Spin: seconds before another spin may start, counted from the start. Guess.
@export var spin_cooldown_s: float = 0.0
## Spin: chance an arm tackle (wrap) attempt during the spin whiffs. GDD 05:
## "beats arm tackles", so this is the high one. Guess.
@export var spin_evade_chance_wrap: float = 0.0
## Spin: chance a big hit (turbo + tackle) attempt during the spin whiffs.
## Lower than the wrap. Guess.
@export var spin_evade_chance_big_hit: float = 0.0
## Spin: chance a dive tackle attempt during the spin whiffs. Guess.
@export var spin_evade_chance_dive: float = 0.0
## Spin: a pinned carrier spins free of a wall pin (GDD 05: "unless they break
## free with spin"). Cancels the pin timer.
@export var spin_breaks_wall_pin: bool = true

## Dive: slowest the carrier may be going and still dive, in m/s. Guess.
@export var dive_min_speed_mps: float = 0.0
## Dive: extra forward distance over just running for the same time, in
## meters. Guess.
@export var dive_extra_reach_m: float = 0.0
## Dive: seconds in the air before the carrier lands (and the play ends).
## Guess.
@export var dive_duration_s: float = 0.0

## Rating hook: how far one rating point away from 50 moves an evade chance
## (chance += (rating - 50) / 100 * this). 0 means ratings do nothing yet.
@export var rating_chance_shift: float = 0.0


## Chance after the rating hook. rating is 0 to 100; 50 is the flat default.
func rated_chance(base: float, rating: float = 50.0) -> float:
	return clampf(base + (rating - 50.0) / 100.0 * rating_chance_shift, 0.0, 1.0)


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if min_speed_mps < 0.0:
		errors.append("min speed cannot be negative")
	if juke_distance_m <= 0.0:
		errors.append("juke distance must be positive")
	if juke_duration_s <= 0.0:
		errors.append("juke duration must be positive")
	if juke_speed_cost < 0.0 or juke_speed_cost > 1.0:
		errors.append("juke speed cost must be between 0 and 1")
	if juke_cooldown_s < 0.0:
		errors.append("juke cooldown cannot be negative")
	if juke_freeze_window_s < 0.0:
		errors.append("juke freeze window cannot be negative")
	if juke_freeze_range_m < 0.0:
		errors.append("juke freeze range cannot be negative")
	if spin_duration_s <= 0.0:
		errors.append("spin duration must be positive")
	if spin_speed_cost < 0.0 or spin_speed_cost > 1.0:
		errors.append("spin speed cost must be between 0 and 1")
	if spin_cooldown_s < 0.0:
		errors.append("spin cooldown cannot be negative")
	if dive_min_speed_mps < 0.0:
		errors.append("dive min speed cannot be negative")
	if dive_extra_reach_m < 0.0:
		errors.append("dive extra reach cannot be negative")
	if dive_duration_s <= 0.0:
		errors.append("dive duration must be positive")
	for pair in [["juke evade chance", juke_evade_chance], ["spin wrap evade chance", spin_evade_chance_wrap],
			["spin big hit evade chance", spin_evade_chance_big_hit],
			["spin dive evade chance", spin_evade_chance_dive]]:
		if pair[1] < 0.0 or pair[1] > 1.0:
			errors.append("%s must be between 0 and 1" % pair[0])
	if rating_chance_shift < 0.0:
		errors.append("rating chance shift cannot be negative")
	return errors
