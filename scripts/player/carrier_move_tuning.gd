# Ball carrier move values: juke, spin and dive (issue #118), plus stiff arm,
# hurdle and truck (issue #119). Starting values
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
## Seconds a human's most recent gameplay press can wait for a valid move.
@export var input_buffer_s := 0.12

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
## Juke: seconds of invincibility frames (guaranteed evade) from the start of a juke.
@export var juke_iframe_s: float = 0.0
## Juke: relative chances of the two plain looks, the side-step cut and the side
## hop (#391). Looks only: both move and evade the same. Guesses.
@export var juke_side_step_weight: float = 1.0
@export var juke_side_hop_weight: float = 1.0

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
## Spin: seconds of invincibility frames (guaranteed evade) from the start of a spin.
@export var spin_iframe_s: float = 0.0
## Spin: a defender within this distance during i-frames is evaded; farther
## defenders are not, in meters.
@export var spin_iframe_range_m: float = 0.0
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
## Dive: seconds before another dive may start, counted from the start. Guess.
@export var dive_cooldown_s: float = 0.0
## Dive: seconds of movement speed debuff after the dive finishes. Guess.
@export var dive_recover_s: float = 0.0
## Dive: speed multiplier during post-dive recovery (0 to 1). Guess.
@export var dive_recover_speed_scale: float = 1.0

## Stiff arm (issue #119). GDD 05: "shoves a tackler away, beats wraps from the
## side". Seconds the arm is out. Guess.
@export var stiff_arm_duration_s: float = 0.0
## Stiff arm: seconds before another stiff arm or truck may start. Guess.
@export var stiff_arm_cooldown_s: float = 0.0
## Stiff arm: share of run speed lost when it starts (0 to 1). Guess.
@export var stiff_arm_speed_cost: float = 0.0
## Stiff arm: reach of the arm from the carrier's centre, in meters. Guess.
@export var stiff_arm_range_m: float = 0.0
## Stiff arm: how far to the side a tackler must be, as the sideways share of
## the line to them (0 straight ahead or behind, 1 square to the side). Only
## tacklers at least this far to the side get shoved. Guess.
@export var stiff_arm_side_min: float = 0.0
## Stiff arm: chance a wrap from the side whiffs. "Beats wraps": the high one. Guess.
@export var stiff_arm_evade_chance_wrap: float = 0.0
## Stiff arm: chance a big hit from the side whiffs. Guess.
@export var stiff_arm_evade_chance_big_hit: float = 0.0
## Stiff arm: chance a dive tackle from the side whiffs. Guess.
@export var stiff_arm_evade_chance_dive: float = 0.0
## Style stiff arm (#391): speed the beaten tackler is tossed away at, in m/s, and
## the upward pop that takes them off their feet. 0 speed means no toss. Guesses.
@export var style_stiff_arm_toss_mps: float = 0.0
@export var style_stiff_arm_toss_pop_mps: float = 0.0

## Hurdle (issue #119). GDD 05: "leaps a low or diving defender; fails against
## a standing high tackle". It is the standing jump while carrying the ball:
## seconds after the jump starts that it counts as a hurdle. Guess.
@export var hurdle_duration_s: float = 0.0
## Hurdle: a defender within this distance can be leapt, in meters. Guess.
@export var hurdle_range_m: float = 0.0
## Hurdle: chance a dive tackle whiffs. The low defender: the high one. Guess.
@export var hurdle_evade_chance_dive: float = 0.0
## Hurdle: chance a wrap (arm tackle at the legs and waist) whiffs. Guess.
@export var hurdle_evade_chance_wrap: float = 0.0
## Hurdle: chance a big hit whiffs. 0: a standing high tackle beats a hurdle. Guess.
@export var hurdle_evade_chance_big_hit: float = 0.0

## Truck (issue #119). GDD 05: turbo + stiff arm lowers the shoulder and runs
## through a smaller defender. Seconds the shoulder is down. Guess.
@export var truck_duration_s: float = 0.0
## Truck: seconds before another truck or stiff arm may start. Guess.
@export var truck_cooldown_s: float = 0.0
## Truck: a defender within this distance (any side) is hit, in meters. Guess.
@export var truck_range_m: float = 0.0
## Truck: chance a wrap or dive tackle whiffs against a defender as heavy as the
## carrier. Weights are flat until ratings exist (docs/gdd/08), so this is the
## chance every truck gets for now. Guess.
@export var truck_evade_chance: float = 0.0
## Truck: how much the chance moves for each 1.0 of carrier mass over defender
## mass above 1 (chance += (mass ratio - 1) * this). A smaller defender is
## easier to run through. Guess.
@export var truck_mass_shift: float = 0.0
## Truck: share of the chance that carries over to a big hit (0 to 1): a big
## hit is harder to run through. Guess.
@export var truck_big_hit_scale: float = 0.0

## Taunt (issue #270, GDD 03 and 05): open-field showboat that fills the Yeet
## Meter on completion, at the cost of heavy fumble and strip exposure while
## active. Guesses for the game-designer.
@export var taunt_duration_s: float = 0.0
@export var taunt_cooldown_s: float = 0.0
@export var taunt_speed_cost: float = 0.0
## Seconds the bare style modifier (LT / Ctrl) must be held without another move
## before starting a taunt (#270), so LT + move never burns taunt cooldown.
@export var taunt_hold_delay_s: float = 0.0

## Ankle breaker (#460): when a juke or spin beats a tackler the carrier gets a
## brief speed burst and a turbo refund, so a street move keeps momentum.
## Guesses for the game-designer.
## Top-speed multiplier during the burst (1 turns the burst off).
@export var ankle_breaker_speed_scale: float = 1.0
## Seconds the burst lasts (0 turns it off).
@export var ankle_breaker_duration_s: float = 0.0
## Share of the turbo bar refunded (0 to 1).
@export var ankle_breaker_turbo_refund: float = 0.0

## Style edge (decision 0022): what LT + move buys on top of the plain move,
## so the style version's fumble risk (TackleTuning.style_move_fumble_multiplier)
## pays off on the field and not only in meter points. 0 or 1 turns each off.
## Added to every evade chance while a style move is on (clamped to 1).
@export_range(0.0, 1.0) var style_evade_bonus: float = 0.0
## Style juke (head fake): its freeze window and range, when longer than the plain one.
@export var style_juke_freeze_window_s: float = 0.0
@export var style_juke_freeze_range_m: float = 0.0
## Style stiff arm: its reach, when longer than the plain one, in meters.
@export var style_stiff_arm_range_m: float = 0.0
## Style dive: its extra reach, when longer than the plain one, in meters.
@export var style_dive_extra_reach_m: float = 0.0
## A style move that beats a tackler: the carrier's speed burst (top-speed
## multiplier, 1 = none), its seconds and the share of turbo refunded. Bigger than
## the ankle breaker, which still runs for a plain juke or spin.
@export var style_beat_speed_scale: float = 1.0
@export var style_beat_burst_s: float = 0.0
@export_range(0.0, 1.0) var style_beat_turbo_refund: float = 0.0
## A style move that beats a tackler leaves him on the turf (the hurdle's knock
## down), except the style stiff arm, which tosses him.
@export var style_beat_knocks_down: bool = false
## Seconds the style flare (afterimages behind the carrier, YeetTrail) lingers
## after a style move ends; a style move that beats a tackler adds the beat value.
@export var style_flare_tail_s: float = 0.0
@export var style_flare_beat_s: float = 0.0

## Rating hook: how far one rating point away from 50 moves an evade chance
## (chance += (rating - 50) / 100 * this). 0 means ratings do nothing yet.
@export var rating_chance_shift: float = 0.0
## Seconds after a carrier move during which chaining another move increments
## the per-carry combo counter (#452). 0 disables chaining.
@export var combo_window_s: float = 0.0


## Chance after the rating hook. rating is 0 to 100; 50 is the flat default.
func rated_chance(base: float, rating: float = 50.0) -> float:
	return clampf(base + (rating - 50.0) / 100.0 * rating_chance_shift, 0.0, 1.0)


## A base evade chance with the style edge on top when `style` (decision 0022).
func styled_chance(base: float, style: bool) -> float:
	if not style:
		return base
	return clampf(base + style_evade_bonus, 0.0, 1.0)


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(input_buffer_s) or input_buffer_s < 0.0:
		errors.append("input buffer duration must be finite and nonnegative")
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
	if not is_finite(juke_iframe_s) or juke_iframe_s < 0.0:
		errors.append("juke i-frame duration cannot be negative")
	if spin_duration_s <= 0.0:
		errors.append("spin duration must be positive")
	if spin_speed_cost < 0.0 or spin_speed_cost > 1.0:
		errors.append("spin speed cost must be between 0 and 1")
	if spin_cooldown_s < 0.0:
		errors.append("spin cooldown cannot be negative")
	if not is_finite(spin_iframe_s) or spin_iframe_s < 0.0:
		errors.append("spin i-frame duration cannot be negative")
	if not is_finite(spin_iframe_range_m) or spin_iframe_range_m < 0.0:
		errors.append("spin i-frame range cannot be negative")
	if dive_min_speed_mps < 0.0:
		errors.append("dive min speed cannot be negative")
	if dive_extra_reach_m < 0.0:
		errors.append("dive extra reach cannot be negative")
	if dive_duration_s <= 0.0:
		errors.append("dive duration must be positive")
	if dive_cooldown_s < 0.0:
		errors.append("dive cooldown cannot be negative")
	if dive_recover_s < 0.0:
		errors.append("dive recover duration cannot be negative")
	if dive_recover_speed_scale < 0.0 or dive_recover_speed_scale > 1.0:
		errors.append("dive recover speed scale must be between 0 and 1")
	for pair in [["juke evade chance", juke_evade_chance], ["spin wrap evade chance", spin_evade_chance_wrap],
			["spin big hit evade chance", spin_evade_chance_big_hit],
			["spin dive evade chance", spin_evade_chance_dive]]:
		if pair[1] < 0.0 or pair[1] > 1.0:
			errors.append("%s must be between 0 and 1" % pair[0])
	for pair in [["stiff arm duration", stiff_arm_duration_s], ["hurdle duration", hurdle_duration_s],
			["truck duration", truck_duration_s]]:
		if pair[1] <= 0.0:
			errors.append("%s must be positive" % pair[0])
	for pair in [["stiff arm cooldown", stiff_arm_cooldown_s], ["stiff arm range", stiff_arm_range_m],
			["hurdle range", hurdle_range_m], ["truck cooldown", truck_cooldown_s],
			["truck range", truck_range_m], ["truck mass shift", truck_mass_shift]]:
		if pair[1] < 0.0:
			errors.append("%s cannot be negative" % pair[0])
	if stiff_arm_speed_cost < 0.0 or stiff_arm_speed_cost > 1.0:
		errors.append("stiff arm speed cost must be between 0 and 1")
	if stiff_arm_side_min < 0.0 or stiff_arm_side_min > 1.0:
		errors.append("stiff arm side minimum must be between 0 and 1")
	for pair in [["stiff arm wrap evade chance", stiff_arm_evade_chance_wrap],
			["stiff arm big hit evade chance", stiff_arm_evade_chance_big_hit],
			["stiff arm dive evade chance", stiff_arm_evade_chance_dive],
			["hurdle dive evade chance", hurdle_evade_chance_dive],
			["hurdle wrap evade chance", hurdle_evade_chance_wrap],
			["hurdle big hit evade chance", hurdle_evade_chance_big_hit],
			["truck evade chance", truck_evade_chance], ["truck big hit scale", truck_big_hit_scale]]:
		if pair[1] < 0.0 or pair[1] > 1.0:
			errors.append("%s must be between 0 and 1" % pair[0])
	if juke_side_step_weight < 0.0 or juke_side_hop_weight < 0.0 \
			or juke_side_step_weight + juke_side_hop_weight <= 0.0:
		errors.append("juke look weights cannot be negative or both 0")
	if style_stiff_arm_toss_mps < 0.0 or style_stiff_arm_toss_pop_mps < 0.0:
		errors.append("style stiff arm toss speeds cannot be negative")
	if rating_chance_shift < 0.0:
		errors.append("rating chance shift cannot be negative")
	if not is_finite(combo_window_s) or combo_window_s < 0.0:
		errors.append("combo window cannot be negative")
	if taunt_duration_s <= 0.0:
		errors.append("taunt duration must be positive")
	if taunt_cooldown_s < 0.0:
		errors.append("taunt cooldown cannot be negative")
	if taunt_speed_cost < 0.0 or taunt_speed_cost > 1.0:
		errors.append("taunt speed cost must be between 0 and 1")
	if taunt_hold_delay_s < 0.0:
		errors.append("taunt hold delay cannot be negative")
	for pair in [["style juke freeze window", style_juke_freeze_window_s],
			["style juke freeze range", style_juke_freeze_range_m],
			["style stiff arm range", style_stiff_arm_range_m],
			["style dive extra reach", style_dive_extra_reach_m],
			["style beat burst", style_beat_burst_s], ["style flare tail", style_flare_tail_s],
			["style flare beat", style_flare_beat_s]]:
		if not is_finite(pair[1]) or pair[1] < 0.0:
			errors.append("%s cannot be negative" % pair[0])
	if style_evade_bonus < 0.0 or style_evade_bonus > 1.0:
		errors.append("style evade bonus must be between 0 and 1")
	if style_beat_speed_scale < 1.0:
		errors.append("style beat speed scale must be at least 1")
	if style_beat_turbo_refund < 0.0 or style_beat_turbo_refund > 1.0:
		errors.append("style beat turbo refund must be between 0 and 1")
	if ankle_breaker_speed_scale < 1.0:
		errors.append("ankle breaker speed scale must be at least 1")
	if ankle_breaker_duration_s < 0.0:
		errors.append("ankle breaker duration cannot be negative")
	if ankle_breaker_turbo_refund < 0.0 or ankle_breaker_turbo_refund > 1.0:
		errors.append("ankle breaker turbo refund must be between 0 and 1")
	return errors
