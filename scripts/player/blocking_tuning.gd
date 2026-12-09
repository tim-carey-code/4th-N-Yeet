# Block engagement tuning (issue #231): how close a blocker must be to take on
# a defender, how long he holds him up, and how slow both move while locked.
# Starting values for the game-designer to balance; the data file is
# data/rules/blocking_tuning.tres. The GDD is silent on every number here
# (docs/gdd/07 only says blockers pick the most dangerous rusher), so each
# value in the .tres is a GUESS until the designer signs it off.
class_name BlockingTuning
extends Resource

## Body centres this close (metres) start a block.
@export var engage_range_m: float = 0.0
## The blocker must stand on the ball's side of the defender: the cosine of the
## angle between defender->blocker and defender->ball must be at least this.
## 0 means anywhere in the half facing the ball.
@export var engage_front_cos: float = 0.0
## A block breaks when the two drift further apart than this (metres).
@export var release_range_m: float = 0.0

## Seconds an even matchup (blocker rating = defender rating) holds.
@export var base_hold_s: float = 0.0
## Extra seconds held per rating point the blocker is better (less when worse).
@export var hold_s_per_rating_point: float = 0.0
## The hold never goes below or above these, whatever the ratings.
@export var min_hold_s: float = 0.0
@export var max_hold_s: float = 0.0
## Blocker rating: share of Blocking vs Strength (0 = all Strength, 1 = all Blocking).
@export var blocker_blocking_share: float = 0.0
## Defender rating: share of Pass Rush vs Strength (0 = all Strength, 1 = all Pass Rush).
@export var defender_rush_share: float = 0.0
## Rating used for a body with no PlayerData (PlayerData's own default).
@export var default_rating: float = 60.0

## Top speed share a held defender keeps (0 = locked in place, 1 = no effect).
@export var held_speed_scale: float = 1.0
## Top speed share the blocker keeps while he holds someone.
@export var blocker_speed_scale: float = 1.0
## Seconds after shedding a block before any blocker can pick the defender up again.
@export var shed_cooldown_s: float = 0.0
## Seconds after a block ends before the blocker can take on someone new.
@export var blocker_recover_s: float = 0.0
## A held defender can still tackle a carrier who runs this close (metres) to
## him; further away, his tackle attempts do nothing until he sheds.
@export var engaged_tackle_reach_m: float = 0.0


## Seconds this blocker holds this defender, from their ratings.
func hold_seconds(blocker_rating: float, defender_rating: float) -> float:
	return clampf(base_hold_s + (blocker_rating - defender_rating) * hold_s_per_rating_point,
			min_hold_s, max_hold_s)


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if engage_range_m <= 0.0:
		errors.append("engage range must be positive")
	if release_range_m < engage_range_m:
		errors.append("release range must be at least the engage range")
	if engage_front_cos < -1.0 or engage_front_cos > 1.0:
		errors.append("engage front cosine must be between -1 and 1")
	if min_hold_s <= 0.0 or max_hold_s < min_hold_s:
		errors.append("hold limits must be positive with max >= min")
	if base_hold_s < min_hold_s or base_hold_s > max_hold_s:
		errors.append("base hold must sit between the hold limits")
	if hold_s_per_rating_point < 0.0:
		errors.append("hold per rating point cannot be negative")
	for s: float in [blocker_blocking_share, defender_rush_share, held_speed_scale, blocker_speed_scale]:
		if s < 0.0 or s > 1.0:
			errors.append("shares and speed scales must be between 0 and 1")
	for c: float in [shed_cooldown_s, blocker_recover_s, engaged_tackle_reach_m]:
		if c < 0.0:
			errors.append("cooldowns and tackle reach cannot be negative")
	return errors
