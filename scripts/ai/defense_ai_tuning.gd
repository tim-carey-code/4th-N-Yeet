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
	for key: String in ["big_hit_min_rating", "default_tackling", "default_hit_power",
			"carrier_break_tackle", "carrier_strength"]:
		var v := float(get(key))
		if v < 0.0 or v > 100.0:
			errors.append("%s must be between 0 and 100" % key)
	return errors
