# Tuning for defensive Player AI v0 (issue #25, docs/gdd/07). One file per
# difficulty profile; data/difficulty/defense_ai_default.tres is Pro.
class_name DefenseAITuning
extends Resource

@export_group("Difficulty (GDD 07 table)")
## Seconds before man coverage and pursuit react to what the offense did.
@export var reaction_delay_s: float = 0.0
## 0 chases where the carrier is; 1 aims at the true intercept point.
@export_range(0.0, 1.0) var pursuit_angle_quality: float = 0.0

@export_group("Pursuit")
## Longest look-ahead (seconds) when aiming at a carrier you can't catch.
@export var pursuit_lookahead_max_s: float = 0.0

@export_group("Coverage")
## Cushion (yards) a man defender keeps on the goal-line side of his receiver.
@export var man_trail_yd: float = 0.0
## Defenders this close (yards) to where a pass will land go for the ball.
@export var ball_attack_radius_yd: float = 0.0
## Man and zone defenders break on a pass in the air landing this close (yards)
## to them, once they read it (#264). GUESS, GDD silent: for the game designer.
@export var coverage_ball_break_radius_yd: float = 0.0
## Distance (yards) toward the thrower a converging defender aims to undercut
## the pass lane when inside ball_attack_radius_yd (#417).
@export var pass_undercut_yd: float = 0.0
## Seconds before pass arrival when an AI defender within swat range leaps to
## swat or pick the ball (#417).
@export var swat_lead_s: float = 0.0
## A zone defender looks for receivers this close (yards) to his landmark.
@export var zone_radius_yd: float = 0.0
## He hands a receiver off once the receiver is this far (yards) from the landmark.
@export var zone_release_yd: float = 0.0
## Danger score weight for how deep a receiver is past the line of scrimmage.
@export var zone_depth_weight: float = 0.0
## Danger score weight for how close a receiver is to the landmark.
@export var zone_closeness_weight: float = 0.0
## Distance (yards) at which a waypoint or landmark counts as reached.
@export var arrival_yd: float = 0.0

@export_group("Tackles")
## A tackler this close (yards) wraps up or lays a big hit.
@export var wrap_range_yd: float = 0.0
## A tackler this close (yards) but not closing in dives instead.
@export var dive_range_yd: float = 0.0
## Dive when closing on the carrier slower than this (yards/sec).
@export var dive_closing_speed_max_yd_s: float = 0.0
## Big hit only with at least this tackler advantage (Tackle.tackler_advantage, -1 to 1).
@export_range(-1.0, 1.0) var big_hit_min_advantage: float = 0.0
## Big hit only with at least this Hit Power rating (0 to 100).
@export var big_hit_min_rating: float = 0.0
## Seconds a defender needs to recover after a missed tackle.
@export var missed_tackle_recover_s: float = 0.0
## Point-blank capsule overlap (yards): bypasses an earlier whiff cooldown for
## a wrap contest so a carrier cannot ghost straight through a defender.
@export var contact_overlap_yd: float = 0.0
## Per-contact throttle (seconds) after a broken point-blank tackle.
@export var contact_grace_s: float = 0.0
## Direct body overlap (yards) where a human-controlled defender triggers an
## automatic point-blank wrap so the carrier cannot ghost straight through.
@export var human_overlap_yd: float = 0.0

@export_group("Pump fake (#113)")
## Chance each defender near the faked receiver bites (0 to 1). GUESS, GDD silent.
@export_range(0.0, 1.0) var pump_fake_bite_chance: float = 0.0
## Seconds a biting defender breaks to the spot the receiver was at, then recovers.
@export var pump_fake_bite_s: float = 0.0
## Defenders within this distance (yards) of the faked receiver can bite.
@export var pump_fake_bite_radius_yd: float = 0.0

@export_group("Playmaking (issue #464)")
## How hard this defense hunts big hits and strips, 0 (off) to 1 (full). Scales
## the numbers below, so a level between two tiers is a blend. GUESSES for the
## game-designer, like every number in this group.
@export_range(0.0, 1.0) var hunt_level: float = 0.0
## A defender needs at least this Hit Power (0 to 100) to hunt a big hit.
@export var hunt_min_hit_power: float = 0.0
## A carrier at or under this Turbo (0 to 1) counts as tired.
@export var hunt_tired_turbo: float = 0.0
## Against a tired, taunting or style-running carrier the big-hit advantage
## needed drops by this much (times hunt_level).
@export var hunt_advantage_drop: float = 0.0
## A defender behind the carrier strips from this close (yards)...
@export var strip_range_yd: float = 0.0
## ...while closing no faster than this (yards/sec): he is chasing, not meeting him.
@export var strip_max_closing_yd_s: float = 0.0
## Strip attempts per second at hunt_level 1.
@export var strip_attempts_per_s: float = 0.0
## Seconds before the same defender strips again.
@export var strip_cooldown_s: float = 0.0
## How hard edge defenders contain a scrambling QB, 0 (off) to 1.
@export_range(0.0, 1.0) var contain_level: float = 0.0
## A defender at least this far (yards) from the middle is an edge defender.
@export var contain_edge_min_x_yd: float = 0.0
## He holds this far (yards, times contain_level) outside the QB, toward his own sideline.
@export var contain_outside_yd: float = 0.0
## Once the QB is this far (yards) past the line he stops containing and pursues.
@export var contain_release_depth_yd: float = 0.0
## How hard pursuit cuts off sideline wall-run entries, 0 (off) to 1.
@export_range(0.0, 1.0) var wall_cutoff_level: float = 0.0
## A carrier this close (yards) to a wall-run sideline is cut off from it.
@export var wall_entry_yd: float = 0.0
## He aims this far (yards, times wall_cutoff_level) toward the wall side of the carrier's path.
@export var wall_cutoff_lead_yd: float = 0.0

## Acceleration share for the CPU defenders the live driver steers (#711): 1.0 is the
## player's own rated acceleration. Below 1 they get up to speed slower than the human
## and every ball carrier, so a juke or cut buys space. Top speed is untouched.
@export_range(0.05, 1.0) var chaser_accel_scale: float = 1.0

@export_group("Defender IQ")
## How smart the defenders play (0 to 1), blended per difficulty like the GDD 07
## knobs. It scales every distance in this group; 0 turns them all off and leaves
## the defense as it was before they existed.
@export_range(0.0, 1.0) var iq_level: float = 0.0
## A pursuer turbos when the carrier is this close (yards, times iq_level). The
## human carrier always can, so without it one cut past a defender is a touchdown.
@export var pursuit_turbo_range_yd: float = 0.0
## Acceleration share for a pursuer inside that turbo range: higher than
## chaser_accel_scale so he can cut back after a juke. Below it changes nothing.
@export_range(0.05, 1.0) var pursuit_accel_scale: float = 0.05
## The QB with the ball reads as a scramble (everyone pursues) once he is this
## close (yards, times iq_level) to the line of scrimmage and running at it, not
## only once he has crossed it.
@export var qb_run_read_yd: float = 0.0
## How fast (yards/sec, toward the goal) the QB must run for that early read.
@export var qb_run_read_speed_yd_s: float = 0.0
## Chance (times iq_level) that a defender reads a juke or spin: he does not
## lunge into it, tracks the carrier and tackles once the move is spent. The
## rest bite as before, so moves still shake defenders.
@export_range(0.0, 1.0) var move_read_chance: float = 0.0
## Man and zone cover defenders play the route this many seconds (times
## iq_level) ahead of where they see the receiver, across the field only, so
## they mirror the break.
@export var coverage_lead_s: float = 0.0
## A zone defender with nobody in his zone cheats toward the nearest receiver
## within this many yards of his landmark...
@export var zone_shade_radius_yd: float = 0.0
## ...by up to this many yards (times iq_level), never more than halfway.
@export var zone_shade_yd: float = 0.0
## A CPU tackle lunge aims where the carrier will be when it reaches him, up to
## this many seconds (times iq_level) of his run ahead. 0 = at where he is now.
@export var lunge_lead_max_s: float = 0.0

@export_group("Default ratings")
## Until player data (#8) arrives; setup() can override per role.
@export var default_speed_yd_s: float = 0.0
@export var default_tackling: float = 0.0
@export var default_hit_power: float = 0.0
@export var default_mass_kg: float = 0.0
## The ball carrier in tackle contests (the offense harness has no masses yet).
@export var carrier_mass_kg: float = 0.0
@export var carrier_break_tackle: float = 0.0
@export var carrier_strength: float = 0.0


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["pursuit_lookahead_max_s", "ball_attack_radius_yd", "coverage_ball_break_radius_yd", "zone_radius_yd",
			"zone_release_yd", "arrival_yd", "wrap_range_yd", "dive_range_yd", "default_speed_yd_s",
			"default_mass_kg", "carrier_mass_kg"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	for key: String in ["reaction_delay_s", "man_trail_yd", "zone_depth_weight", "zone_closeness_weight",
			"dive_closing_speed_max_yd_s", "missed_tackle_recover_s", "pass_undercut_yd", "swat_lead_s",
			"contact_overlap_yd", "contact_grace_s", "human_overlap_yd"]:
		if float(get(key)) < 0.0:
			errors.append("%s must be 0 or more" % key)
	if not is_finite(chaser_accel_scale) or chaser_accel_scale <= 0.0 or chaser_accel_scale > 1.0:
		errors.append("chaser_accel_scale must be above 0 and at most 1")
	if pump_fake_bite_chance < 0.0 or pump_fake_bite_chance > 1.0:
		errors.append("pump_fake_bite_chance must be between 0 and 1")
	if pump_fake_bite_s < 0.0 or pump_fake_bite_radius_yd < 0.0:
		errors.append("pump_fake_bite_s and pump_fake_bite_radius_yd must be 0 or more")
	if coverage_ball_break_radius_yd < ball_attack_radius_yd:
		errors.append("coverage_ball_break_radius_yd must be at least ball_attack_radius_yd")
	if dive_range_yd < wrap_range_yd:
		errors.append("dive_range_yd must be at least wrap_range_yd")
	if zone_release_yd < zone_radius_yd:
		errors.append("zone_release_yd must be at least zone_radius_yd")
	for key: String in ["hunt_level", "contain_level", "wall_cutoff_level", "iq_level", "move_read_chance"]:
		var level := float(get(key))
		if not is_finite(level) or level < 0.0 or level > 1.0:
			errors.append("%s must be between 0 and 1" % key)
	for key: String in ["hunt_min_hit_power", "hunt_tired_turbo", "hunt_advantage_drop", "strip_range_yd",
			"strip_max_closing_yd_s", "strip_attempts_per_s", "strip_cooldown_s", "contain_edge_min_x_yd",
			"contain_outside_yd", "contain_release_depth_yd", "wall_entry_yd", "wall_cutoff_lead_yd",
			"pursuit_turbo_range_yd", "qb_run_read_yd", "qb_run_read_speed_yd_s", "coverage_lead_s",
			"zone_shade_radius_yd", "zone_shade_yd", "lunge_lead_max_s"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and 0 or more" % key)
	if hunt_min_hit_power > 100.0 or hunt_tired_turbo > 1.0:
		errors.append("hunt_min_hit_power is 0 to 100 and hunt_tired_turbo is 0 to 1")
	if hunt_level > 0.0 and (strip_range_yd <= 0.0 or strip_attempts_per_s <= 0.0 or strip_cooldown_s <= 0.0):
		errors.append("hunting needs a positive strip range, attempt rate and cooldown")
	if contain_level > 0.0 and (contain_outside_yd <= 0.0 or contain_release_depth_yd <= 0.0):
		errors.append("contain needs a positive outside distance and release depth")
	if wall_cutoff_level > 0.0 and (wall_entry_yd <= 0.0 or wall_cutoff_lead_yd <= 0.0):
		errors.append("wall cutoff needs a positive entry distance and lead")
	for key: String in ["big_hit_min_rating", "default_tackling", "default_hit_power",
			"carrier_break_tackle", "carrier_strength"]:
		var v := float(get(key))
		if v < 0.0 or v > 100.0:
			errors.append("%s must be between 0 and 100" % key)
	return errors
