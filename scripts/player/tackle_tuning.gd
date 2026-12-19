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
## A big hit needs a running tackler (Haymaker): below this speed (m/s) the big-hit
## weight goes to a wrap instead, so a jogging tackler never blows up a standing
## carrier. 0 turns the gate off.
@export var big_hit_min_tackler_mps: float = 0.0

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

## Directional fumbles (issue #680): the loose ball squirts out along the hit.
## Off brings back the launch that ignores the tackler entirely, for A/B sims;
## it must reproduce today's vector exactly.
@export var fumble_directional: bool = true
## Flat push along the hit direction, in m/s, before closing speed adds to it:
## a stopped carrier's ball still gets this. GUESS.
@export var fumble_hit_base_mps: float = 2.0
## How much 1 m/s of closing speed adds to the push, in m/s. GUESS.
@export var fumble_hit_closing_share: float = 0.15
## Cap on the hit push alone, in m/s. GUESS.
@export var fumble_hit_max_mps: float = 4.5
## Safety cap on the launch's total flat speed, in m/s. GUESS.
@export var fumble_max_flat_mps: float = 7.0
## How much the tackler's own run direction bends the hit direction off the
## contact line (0 to 1). GUESS.
@export var fumble_hit_velocity_blend: float = 0.3
## Seeded scatter half-angle around the hit line, in degrees (0 to 45). GUESS.
@export var fumble_scatter_deg: float = 15.0
## Seeded speed jitter band, 1 +/- this (0 to 0.5). GUESS.
@export var fumble_speed_jitter: float = 0.15
## How hard a strip's push is relative to a tackle's with the same inputs
## (0 to 1): a swipe pokes the ball out instead of driving it. GUESS.
@export var fumble_strip_push_scale: float = 0.5
## Whether a tackle fumble (not a strip) starts the STUMBLE slow-down on the
## fumbling carrier (issue #680, approved open question 1): a carrier hit from
## behind must not run onto his own fumble at full speed.
@export var fumble_stumbles_carrier: bool = true

## Big hit feel (issue #277). Guesses for the game-designer.
## Flat speed, in m/s, a big hit sends the carrier backward along the hit.
@export var big_hit_knockback_mps: float = 0.0
## Upward pop of that knockback, in m/s.
@export var big_hit_knockback_pop_mps: float = 0.0
## Upward pop of a big hit that slams the carrier into a sideline wall (#785),
## in m/s: he bounces higher off the wall. 0 uses big_hit_knockback_pop_mps.
@export var wall_slam_knockback_pop_mps: float = 0.0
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

## Yeet Mode first-tackle armor (issue #459): user-controlled carrier in Yeet
## Mode automatically breaks the first non-gang tackle each play/carry.
@export var yeet_auto_break_first: bool = false
## Number of auto-break armor charges per carry/play while Yeet Mode is active.
@export var yeet_armor_charges: int = 0
## Flat knockback speed, in m/s, applied to the bounced defender on armor break.
@export var yeet_armor_knockback_mps: float = 0.0
## Yeet mode payoff (issue #789, decision 0021): the carrier of a team in Yeet
## mode, human or CPU, breaks every one-on-one tackle. A gang tackle (another
## defender within gang_tackle_radius_m, when gang_tackle_bypass_armor is on),
## going out of bounds, or a defense that is in Yeet mode too still stops him.
@export var yeet_break_every_one_on_one: bool = false
## How many one-on-one tackles a Yeet mode carrier shrugs off in one play (Tim,
## 2026-12-16): the next one lands. 0 = every one, as decision 0021 first had it.
@export var yeet_breaks_per_play: int = 0
## Multiplies tackle fumble and strip chances when the defense is in Yeet mode
## and the offense is not (#789). 1.0 = no change.
@export var yeet_defense_fumble_scale: float = 1.0

## Multi-defender gang tackles (issue #459).
## Extra WRAP weight added per nearby teammate within gang_tackle_radius_m.
@export var gang_tackle_wrap_bonus: float = 0.0
## Radius around the carrier, in meters, to count nearby assisting defenders.
@export var gang_tackle_radius_m: float = 0.0
## When true, a gang tackle (2+ defenders) overwhelms Yeet Mode first-tackle armor.
@export var gang_tackle_bypass_armor: bool = false

## Hurdle knockdown (issue #514): a hurdle that beats a tackle puts the beaten
## tackler on the turf. 0 for hurdle_knockdown_s turns the whole thing off.
## Seconds the tackler is flat on the turf (no movement, no tackles).
@export var hurdle_knockdown_s: float = 0.0
## Seconds he then spends getting up, at hurdle_getup_speed_scale of his speed.
@export var hurdle_getup_s: float = 0.0
## Share of his speed while getting up (0 to 1).
@export var hurdle_getup_speed_scale: float = 0.0

## Wall-slam tackles (issue #475): a tackle that drives the carrier into a
## sideline wall. Guesses for the game-designer.
## Turns wall slams on.
@export var wall_slam_enabled: bool = false
## The carrier must be within this many meters of a sideline wall.
@export var wall_slam_proximity_m: float = 0.0
## The tackler must be moving at least this fast, in m/s, toward the wall.
@export var wall_slam_min_closing_mps: float = 0.0
## Multiplies the fumble chance of a wall-slam tackle (1 changes nothing).
@export var wall_slam_fumble_multiplier: float = 1.0
## How much the tackler's hit power moves that multiplier: at hit power 100 it
## grows by this share of itself, at 0 it shrinks by it (0 ignores hit power).
@export var wall_slam_hit_power_scale: float = 0.0

## Dive tackle recovery & cooldown: a missed/broken dive tackle slows the
## tackler down while getting up and puts dive tackles on cooldown.
## Seconds before another dive tackle may be attempted after a miss.
@export var dive_tackle_cooldown_s: float = 0.0
## Seconds of movement speed debuff after a non-down dive tackle (0 disables).
@export var dive_recover_s: float = 0.0
## Share of top speed kept while recovering from a dive tackle (0 to 1).
@export var dive_recover_speed_scale: float = 1.0

## 3-phase active tackle lunge (issue #571): wind-up, locked lunge, whiff recovery.
## Seconds of telegraph slowdown before the lunge launches (0 skips wind-up).
@export var lunge_windup_s: float = 0.0
## Seconds of locked forward lunge velocity (0 disables the active lunge).
@export var lunge_active_s: float = 0.0
## Forward speed in m/s during the active lunge phase.
@export var lunge_speed_mps: float = 0.0
## Seconds of movement speed debuff if the lunge ends without a down/fumble.
@export var lunge_whiff_recover_s: float = 0.0
## Speed multiplier during wind-up telegraph and post-whiff recovery (0 to 1).
@export var lunge_whiff_speed_scale: float = 1.0
## Share of that whiff speed still left at the end of the recovery (0 to 1). The speed
## tapers from the full cap down to this over the recovery, so the stumble clip's planted
## feet are not dragged along (skating). 1 = no taper.
@export var lunge_whiff_end_speed_scale: float = 1.0
## Forward reach in meters in front of the tackler during the active lunge.
@export var lunge_reach_m: float = 0.0
## Human lunge aim assist (tackle feel): a human defender's lunge turns toward the
## carrier's lead point at up to this many degrees a second through the wind-up
## and the lunge (0 = the lunge keeps the direction of the press). CPU lunges never home.
@export var human_lunge_homing_deg_s: float = 0.0
## How far ahead the human's lunge aims, in seconds of the carrier's run (capped
## here; the real lead is the time the lunge needs to reach him).
@export var human_lunge_lead_max_s: float = 0.0

## Grab and break free (Haymaker). A one-on-one WRAP first grabs the carrier for
## grab_window_s instead of downing him: he is slowed to grab_speed_scale, a human
## carrier mashes his move buttons and breaks free after grab_presses_needed
## presses, and he can still pitch a lateral. A second defender arriving finishes
## the tackle. When the window ends he goes down as a WRAP. 0 turns grabs off.
@export var grab_window_s: float = 0.0
@export var grab_presses_needed: int = 0
## Speed scale for the carrier and his grabber while the grab lasts (0 to 1).
@export_range(0.0, 1.0) var grab_speed_scale: float = 0.2
## A CPU carrier's chance to break free, scaled by break_tackle / 50.
@export_range(0.0, 1.0) var grab_cpu_escape_chance: float = 0.0
## Knockback (m/s) on the grabber when the carrier breaks free.
@export var grab_escape_knockback_mps: float = 0.0
## Throw players (Haymaker): a grabber can throw the grabbed carrier to the turf,
## a big hit that launches him. A human defender throws by pressing tackle again
## while he grabs; a CPU grabber throws with this chance, partway through the grab.
@export_range(0.0, 1.0) var grab_cpu_throw_chance: float = 0.0
## Seconds the thrower hoists the carrier before he launches: the release frame of
## the throw_player clips (frame 18 at 30 fps). 0 launches him at once.
@export var grab_throw_release_s: float = 0.0
## When in the grab window (shares of grab_window_s) a CPU grabber throws: early, so
## the throw lands before a second defender piles on.
@export_range(0.0, 1.0) var grab_cpu_throw_min_frac: float = 0.3
@export_range(0.0, 1.0) var grab_cpu_throw_max_frac: float = 0.7
## Gang grabs (Haymaker): a WRAP with teammates close by grabs too, instead of
## downing the carrier at once. Off = only one-on-one wraps grab.
@export var grab_gang_tackles: bool = false
## Pile on (Haymaker): a defender who reaches a grabbed carrier joins the pile
## instead of finishing the tackle at once. The pile drives on for
## grab_pile_hold_s (from the first joiner), then everyone goes down together.
## 0 = the old instant finish. At most grab_pile_max joiners.
@export var grab_pile_hold_s: float = 0.0
@export var grab_pile_max: int = 0
## Extra mash presses a human carrier needs per defender on the pile.
@export var grab_pile_extra_presses: int = 0
## A CPU carrier's escape chance is multiplied by this per defender on the pile.
@export_range(0.0, 1.0) var grab_pile_escape_scale: float = 1.0

## Broken-tackle knockback & stumble speed dip (issue #572).
## Flat knockback speed, in m/s, applied to the bounced defender on a broken tackle (0 disables).
@export var broken_tackle_knockback_mps: float = 0.0
## Tackle feel: a broken tackle that made contact (not an evade or Yeet armor)
## also staggers the carrier, with the STUMBLE speed dip below.
@export var broken_tackle_stumbles_carrier := false
## Tackle feel (Tim, 2026-12-16): a broken tackle with contact is a stiff arm or
## truck that puts the tackler on the turf (the hurdle knockdown times).
@export var broken_tackle_knocks_down := false
## Each tackle the carrier already broke by contact this play multiplies his
## next broken-tackle weight by this (1 = no limit), so he can't mow down everyone.
@export var broken_tackle_repeat_scale: float = 1.0
## Tackle feel: a big hit's tackler drives on through the carrier's spot at this
## share of his speed (0 = he stops where he hit).
@export var big_hit_drive_through_share: float = 0.0
## The slowest drive-through, in m/s.
@export var big_hit_drive_through_min_mps: float = 0.0
## How fast the drive-through slides to a stop, in m/s per second.
@export var big_hit_drive_through_decel_mps2: float = 12.0
## The longest drive-through, in metres (0 = no limit). The tackler plays the planted
## big-hit clip while he slides, so a long slide reads as skating.
@export var big_hit_drive_through_max_m: float = 0.0
## Seconds of movement speed dip applied to the carrier after a STUMBLE outcome (0 disables).
@export var stumble_recover_s: float = 0.0
## Share of top speed kept while recovering from a stumble (0 to 1).
@export var stumble_speed_scale: float = 1.0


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
			dive_attempt_whiff_bonus, dive_attempt_big_hit_scale,
			strip_advantage_shift, strip_cooldown_s, strip_miss_recover_s,
			fumble_pop_mps, strip_range_yd, big_hit_knockback_mps,
			big_hit_knockback_pop_mps, wall_slam_knockback_pop_mps, wall_jump_iframe_s,
			yeet_armor_knockback_mps, gang_tackle_wrap_bonus, gang_tackle_radius_m]:
		if s < 0.0:
			errors.append("shift and attempt modifiers cannot be negative")
	if not is_finite(wall_slam_proximity_m) or wall_slam_proximity_m < 0.0 \
			or not is_finite(wall_slam_min_closing_mps) or wall_slam_min_closing_mps < 0.0:
		errors.append("wall slam proximity and closing speed must be finite and nonnegative")
	if wall_slam_enabled and wall_slam_proximity_m <= 0.0:
		errors.append("wall slam proximity must be positive while wall slams are on")
	if not is_finite(wall_slam_fumble_multiplier) or wall_slam_fumble_multiplier < 1.0:
		errors.append("wall slam fumble multiplier must be at least 1")
	if not is_finite(wall_slam_hit_power_scale) or wall_slam_hit_power_scale < 0.0 \
			or wall_slam_hit_power_scale > 1.0:
		errors.append("wall slam hit power scale must be between 0 and 1")
	if yeet_armor_charges < 0:
		errors.append("yeet armor charges cannot be negative")
	if not is_finite(yeet_defense_fumble_scale) or yeet_defense_fumble_scale < 1.0:
		errors.append("yeet defense fumble scale must be at least 1")
	for h: float in [hurdle_knockdown_s, hurdle_getup_s, hurdle_getup_speed_scale]:
		if not is_finite(h) or h < 0.0:
			errors.append("hurdle knockdown values must be finite and not negative")
	if hurdle_getup_speed_scale > 1.0:
		errors.append("hurdle getup speed scale cannot be more than 1")
	if hurdle_knockdown_s > 0.0 and hurdle_getup_s > 0.0 and hurdle_getup_speed_scale <= 0.0:
		errors.append("a hurdle getup needs a positive getup speed scale")
	for d: float in [dive_tackle_cooldown_s, dive_recover_s, dive_recover_speed_scale]:
		if not is_finite(d) or d < 0.0:
			errors.append("dive tackle cooldown and recovery values must be finite and not negative")
	if dive_recover_speed_scale > 1.0:
		errors.append("dive recover speed scale cannot be more than 1")
	for l: float in [lunge_windup_s, lunge_active_s, lunge_speed_mps, lunge_whiff_recover_s, lunge_reach_m,
			human_lunge_homing_deg_s, human_lunge_lead_max_s]:
		if not is_finite(l) or l < 0.0:
			errors.append("tackle lunge values must be finite and not negative")
	if not is_finite(lunge_whiff_end_speed_scale) or lunge_whiff_end_speed_scale < 0.0 \
			or lunge_whiff_end_speed_scale > 1.0:
		errors.append("lunge_whiff_end_speed_scale must be between 0 and 1")
	if not is_finite(big_hit_drive_through_max_m) or big_hit_drive_through_max_m < 0.0:
		errors.append("big_hit_drive_through_max_m must be finite and not negative")
	if not is_finite(lunge_whiff_speed_scale) or lunge_whiff_speed_scale < 0.0 or lunge_whiff_speed_scale > 1.0:
		errors.append("lunge whiff speed scale must be between 0 and 1")

	if grab_window_s < 0.0 or grab_escape_knockback_mps < 0.0 or grab_throw_release_s < 0.0:
		errors.append("grab window, escape knockback and throw release cannot be negative")
	if grab_window_s > 0.0 and grab_presses_needed < 1:
		errors.append("grab_presses_needed must be at least 1 when grabs are on")
	if grab_cpu_throw_min_frac > grab_cpu_throw_max_frac:
		errors.append("grab_cpu_throw_min_frac cannot be more than grab_cpu_throw_max_frac")
	if not is_finite(grab_pile_hold_s) or grab_pile_hold_s < 0.0 or grab_pile_max < 0 \
			or grab_pile_extra_presses < 0:
		errors.append("grab pile values cannot be negative")
	if not is_finite(big_hit_min_tackler_mps) or big_hit_min_tackler_mps < 0.0:
		errors.append("big_hit_min_tackler_mps cannot be negative")
	if not is_finite(broken_tackle_knockback_mps) or broken_tackle_knockback_mps < 0.0:
		errors.append("broken tackle knockback must be finite and not negative")
	if not is_finite(broken_tackle_repeat_scale) or broken_tackle_repeat_scale < 0.0 \
			or broken_tackle_repeat_scale > 1.0:
		errors.append("broken tackle repeat scale must be between 0 and 1")
	if not is_finite(big_hit_drive_through_share) or big_hit_drive_through_share < 0.0 \
			or big_hit_drive_through_share > 1.5 or not is_finite(big_hit_drive_through_min_mps) \
			or big_hit_drive_through_min_mps < 0.0 or not is_finite(big_hit_drive_through_decel_mps2) \
			or big_hit_drive_through_decel_mps2 <= 0.0:
		errors.append("big hit drive-through values must be finite, share 0 to 1.5, decel above 0")
	if yeet_breaks_per_play < 0:
		errors.append("yeet breaks per play cannot be negative")
	if not is_finite(stumble_recover_s) or stumble_recover_s < 0.0:
		errors.append("stumble recover duration must be finite and not negative")
	if not is_finite(stumble_speed_scale) or stumble_speed_scale < 0.0 or stumble_speed_scale > 1.0:
		errors.append("stumble speed scale must be between 0 and 1")
	for c: float in [wrap_fumble_chance, big_hit_fumble_chance, big_hit_attempt_fumble_bonus,
			fumble_carry_share, strip_base_chance, low_turbo_threshold,
			low_turbo_fumble_bonus]:
		if c < 0.0 or c > 1.0:
			errors.append("fumble and strip chances must be between 0 and 1")
	for m: float in [style_move_fumble_multiplier, taunt_fumble_multiplier, taunt_strip_multiplier]:
		if not is_finite(m) or m < 1.0:
			errors.append("style and taunt fumble/strip multipliers must be at least 1")
	if not is_finite(fumble_hit_base_mps) or fumble_hit_base_mps < 0.0 \
			or not is_finite(fumble_hit_closing_share) or fumble_hit_closing_share < 0.0 \
			or not is_finite(fumble_hit_max_mps) or fumble_hit_max_mps < 0.0 \
			or not is_finite(fumble_max_flat_mps) or fumble_max_flat_mps < 0.0:
		errors.append("fumble hit push values must be finite and not negative")
	if not is_finite(fumble_hit_velocity_blend) or fumble_hit_velocity_blend < 0.0 \
			or fumble_hit_velocity_blend > 1.0:
		errors.append("fumble hit velocity blend must be between 0 and 1")
	if not is_finite(fumble_scatter_deg) or fumble_scatter_deg < 0.0 or fumble_scatter_deg > 45.0:
		errors.append("fumble scatter must be between 0 and 45 degrees")
	if not is_finite(fumble_speed_jitter) or fumble_speed_jitter < 0.0 or fumble_speed_jitter > 0.5:
		errors.append("fumble speed jitter must be between 0 and 0.5")
	if not is_finite(fumble_strip_push_scale) or fumble_strip_push_scale < 0.0 \
			or fumble_strip_push_scale > 1.0:
		errors.append("fumble strip push scale must be between 0 and 1")
	return errors
