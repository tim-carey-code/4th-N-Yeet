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

## Body centres further apart than this (metres) while locked up: the blocker
## slides toward the defender at lockup_close_mps. 0 m/s turns it off.
@export var lockup_gap_m: float = 0.0
@export var lockup_close_mps: float = 0.0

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

# Run plays (issue #382). On a run play a block can shove the defender back and
# a shed defender is easier to pick up again, so runs get real lanes. Every
# value is a GUESS until the designer signs it off.
## Metres a winning blocker shoves the defender straight back.
@export var run_pushback_m: float = 0.0
## Seconds the shove plays out over (not a teleport).
@export var run_pushback_s: float = 0.0
## Chance of a shove when blocker and defender ratings are equal.
@export var run_pushback_base_chance: float = 0.0
## Extra chance per rating point the blocker is better (less when worse).
@export var run_pushback_chance_per_point: float = 0.0
## The shove chance never goes below or above these.
@export var run_pushback_min_chance: float = 0.0
@export var run_pushback_max_chance: float = 1.0
## Seconds after a shed before the SAME blocker can block that defender again.
@export var run_reblock_cooldown_s: float = 0.0
## Seconds after a shed before ANY OTHER blocker can pick the defender up (run plays).
@export var run_shed_cooldown_s: float = 0.0
## Sustained speed (m/s) an actively driving blocker pushes a held defender back on a run play.
@export var run_drive_mps: float = 0.0


# Pass-rush sheds (issue #393). When a defender beats a block he does it with a
# Swim, a Rip or a Power move; Power puts the blocker on the ground for a while.
# Every value is a GUESS until the designer signs it off.
## Chance a shed is a Power move (and knocks the blocker down).
@export var shed_power_chance: float = 0.0
## Added to that chance while the defender's team has its Yeet Meter active.
@export var shed_power_yeet_bonus: float = 0.0
## Multiplies how long a block holds a defender whose team is in Yeet mode
## (#789): below 1 sheds faster. 1.0 = no change. min_hold_s does not apply.
@export_range(0.0, 1.0) var yeet_defender_hold_scale: float = 1.0
## Relative odds of a Swim and of a Rip when the shed is not Power.
@export var shed_swim_weight: float = 1.0
@export var shed_rip_weight: float = 1.0
## Seconds a Power move keeps the blocker on the ground.
@export var power_down_s: float = 0.0
## Top speed share a knocked-down blocker keeps (0 = he cannot move).
@export var downed_speed_scale: float = 0.0
## Pancake (PR 717): when a block's hold time runs out the blocker can win it
## outright and put the defender on the ground instead of being shed. The chance
## at even ratings, what each rating point of edge adds, its cap, and the bonus
## while the offense's Yeet Meter is active. 0 turns pancakes off.
@export var pancake_base_chance: float = 0.0
@export var pancake_chance_per_point: float = 0.0
@export var pancake_max_chance: float = 0.0
@export var pancake_yeet_bonus: float = 0.0
## Seconds a pancaked defender stays on the ground.
@export var pancake_down_s: float = 0.0
## How far the finishing shove throws him back, in metres.
@export var pancake_shove_m: float = 0.0

## Chip shove (Haymaker): a free blocker who misses the lock-up still shoves a
## rusher who runs past him aside instead of letting him through untouched.
## Body centres this close (metres) get the shove. 0 turns chips off.
@export var chip_range_m: float = 0.0
## How far the shove moves the rusher sideways (metres), over chip_shove_s.
@export var chip_shove_m: float = 0.0
@export var chip_shove_s: float = 0.0
## Seconds before the same rusher can be chipped again.
@export var chip_cooldown_s: float = 0.0


## Seconds this blocker holds this defender, from their ratings.
func hold_seconds(blocker_rating: float, defender_rating: float) -> float:
	return clampf(base_hold_s + (blocker_rating - defender_rating) * hold_s_per_rating_point,
			min_hold_s, max_hold_s)


## Chance that the blocker wins a block that ran its full time with a pancake.
func pancake_chance(blocker_rating: float, defender_rating: float, yeet_active := false) -> float:
	if pancake_base_chance <= 0.0 or pancake_down_s <= 0.0:
		return 0.0
	var chance := pancake_base_chance + (blocker_rating - defender_rating) * pancake_chance_per_point
	if yeet_active:
		chance += pancake_yeet_bonus
	return clampf(chance, 0.0, pancake_max_chance)


## Chance that a block shoves the defender back on a run play, from the ratings.
func pushback_chance(blocker_rating: float, defender_rating: float) -> float:
	return clampf(run_pushback_base_chance + (blocker_rating - defender_rating) * run_pushback_chance_per_point,
			run_pushback_min_chance, run_pushback_max_chance)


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
	for c: float in [run_pushback_m, run_pushback_s, run_reblock_cooldown_s, run_shed_cooldown_s,
			run_pushback_chance_per_point, run_drive_mps]:
		if c < 0.0:
			errors.append("run pushback and cooldown values cannot be negative")
	if run_pushback_min_chance < 0.0 or run_pushback_max_chance > 1.0 \
			or run_pushback_max_chance < run_pushback_min_chance:
		errors.append("run pushback chances must sit in 0..1 with max >= min")
	if run_pushback_base_chance < 0.0 or run_pushback_base_chance > 1.0:
		errors.append("run pushback base chance must be between 0 and 1")
	if shed_power_chance < 0.0 or shed_power_chance > 1.0 or shed_power_yeet_bonus < 0.0:
		errors.append("shed power chance must be between 0 and 1 and its Yeet bonus cannot be negative")
	if not is_finite(yeet_defender_hold_scale) or yeet_defender_hold_scale <= 0.0 or yeet_defender_hold_scale > 1.0:
		errors.append("yeet defender hold scale must be above 0 and at most 1")
	if shed_swim_weight < 0.0 or shed_rip_weight < 0.0 or shed_swim_weight + shed_rip_weight <= 0.0:
		errors.append("shed swim and rip weights cannot be negative and need one above 0")
	if pancake_base_chance < 0.0 or pancake_base_chance > 1.0 or pancake_max_chance < 0.0 \
			or pancake_max_chance > 1.0 or pancake_yeet_bonus < 0.0:
		errors.append("pancake chances must be between 0 and 1 and the Yeet bonus cannot be negative")
	if chip_range_m < 0.0 or chip_shove_m < 0.0 or chip_cooldown_s < 0.0:
		errors.append("chip range, shove and cooldown cannot be negative")
	if chip_range_m > 0.0 and chip_shove_s <= 0.0:
		errors.append("chip_shove_s must be positive when chips are on")
	if pancake_down_s < 0.0 or pancake_shove_m < 0.0:
		errors.append("pancake down time and shove cannot be negative")
	if power_down_s < 0.0:
		errors.append("power down time cannot be negative")
	if downed_speed_scale < 0.0 or downed_speed_scale > 1.0:
		errors.append("downed speed scale must be between 0 and 1")
	if lockup_close_mps < 0.0 or lockup_gap_m < 0.0 or (lockup_close_mps > 0.0 and lockup_gap_m >= release_range_m):
		errors.append("lockup gap and closing speed cannot be negative, and the gap must be inside the release range")
	return errors
