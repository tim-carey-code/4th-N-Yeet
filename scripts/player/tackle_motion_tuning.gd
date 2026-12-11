# Key poses and timing for bone-level tackle animations (issue #421): tackler
# wrap, dive and big-hit takedowns, carrier struggle -> downed progression, and
# big-hit knockback onto the turf. Looks only. Every value is a guess to tune
# by eye in scenes/match/contact_moves_demo.tscn and live matches.
class_name TackleMotionTuning
extends Resource

## Seconds to ease between poses, and back to standing/running after a whiff.
@export var blend_in_s: float = 0.0
@export var blend_out_s: float = 0.0
## Safety timeout if a tackle attempt never receives a down resolution.
@export var engage_timeout_s: float = 0.0
## Brief follow-through duration on a broken tackle / whiff before easing out.
@export var recover_s: float = 0.0

@export_group("Tackler — Wrap")
## Arms reach forward and clamp inward around the carrier's torso/waist.
@export var tackler_wrap_engage: CarrierPose
## Driving forward and pulling the carrier down toward the turf.
@export var tackler_wrap_drive: CarrierPose
## Grounded on the turf with arms still wrapped forward.
@export var tackler_wrap_down: CarrierPose
@export var tackler_wrap_takedown_s: float = 0.0

@export_group("Tackler — Dive")
## Head-first horizontal extension with arms outstretched toward the legs.
@export var tackler_dive_engage: CarrierPose
## Flat on the turf with arms outstretched after landing.
@export var tackler_dive_down: CarrierPose
@export var tackler_dive_fall_s: float = 0.0

@export_group("Tackler — Big Hit")
## Lowered shoulder impact driving through the carrier.
@export var tackler_big_hit_engage: CarrierPose
## Dropped / sliding onto the turf after driving through contact.
@export var tackler_big_hit_down: CarrierPose
@export var tackler_big_hit_fall_s: float = 0.0

@export_group("Carrier — Struggle & Takedown")
## Base posture while fighting through a wrap/dive tackle (ball tucked, free arm bracing).
@export var carrier_struggle: CarrierPose
## Seconds a wrapped carrier struggles/fights before being dragged down (0.25-0.45 s).
@export var carrier_struggle_s: float = 0.0
## Procedural leg-pumping cadence (Hz) while fighting through contact.
@export var carrier_struggle_churn_hz: float = 0.0
## Leg-pumping amplitude (0..1) layered onto thigh/shin directions during struggle.
@export var carrier_struggle_leg_amp: float = 0.0
## Torso rock angle (degrees) while fighting through contact.
@export var carrier_struggle_rock_deg: float = 0.0
## Slight forward churn shift (meters) gained visually while fighting through contact.
@export var carrier_struggle_push_m: float = 0.0
## Mid-takedown pose as the carrier is dragged/driven down to the turf.
@export var carrier_wrap_takedown: CarrierPose
## Final grounded pose on the turf after a wrap or dive tackle.
@export var carrier_wrap_down: CarrierPose
@export var carrier_wrap_takedown_s: float = 0.0

@export_group("Carrier — Big Hit Knockdown")
## Violent backward impact snap when hit by a BIG_HIT.
@export var carrier_big_hit_impact: CarrierPose
## Knocked straight back and flat on the turf.
@export var carrier_big_hit_down: CarrierPose
@export var carrier_big_hit_fall_s: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in [
			"tackler_wrap_engage", "tackler_wrap_drive", "tackler_wrap_down",
			"tackler_dive_engage", "tackler_dive_down",
			"tackler_big_hit_engage", "tackler_big_hit_down",
			"carrier_struggle", "carrier_wrap_takedown", "carrier_wrap_down",
			"carrier_big_hit_impact", "carrier_big_hit_down"]:
		var pose := get(key) as CarrierPose
		if pose == null:
			errors.append("%s is missing" % key)
			continue
		for e in pose.validate():
			errors.append("%s: %s" % [key, e])
	for key: String in [
			"blend_in_s", "blend_out_s", "engage_timeout_s", "recover_s",
			"tackler_wrap_takedown_s", "tackler_dive_fall_s", "tackler_big_hit_fall_s",
			"carrier_struggle_s", "carrier_wrap_takedown_s", "carrier_big_hit_fall_s"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be above 0" % key)
	for key: String in ["carrier_struggle_churn_hz", "carrier_struggle_rock_deg", "carrier_struggle_push_m"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if carrier_struggle_leg_amp < 0.0 or carrier_struggle_leg_amp > 1.0:
		errors.append("carrier_struggle_leg_amp must be between 0 and 1")
	return errors
