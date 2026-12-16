# Key poses and timing for tackle animations (issue #421): #508 Blender wrap
# clip timing, plus procedural fallback poses for Dive and Big Hit takedowns
# until they have clips. Looks only. Every value is a guess to tune by eye in
# scenes/match/contact_moves_demo.tscn and live matches.
class_name TackleMotionTuning
extends Resource

## Seconds to ease between procedural poses, and back to standing/running after a whiff.
@export var blend_in_s: float = 0.0
@export var blend_out_s: float = 0.0
## Safety timeout if a tackle attempt never receives a down resolution.
@export var engage_timeout_s: float = 0.0
## Brief follow-through duration on a broken tackle / whiff before easing out.
@export var recover_s: float = 0.0

@export_group("Wrap Clip (#508)")
## Length of the paired Blender wrap clips (tackle_wrap_defender / tackle_wrap_carrier).
@export var wrap_clip_s: float = 0.0

@export_group("Big Hit Clips (#634)")
## Length of the paired big-hit clips (tackle_big_hit_defender / tackle_big_hit_carrier).
@export var big_hit_clip_s: float = 0.0
## Seconds a big-hit carrier lies on his back before he gets up. A guess.
@export var carrier_getup_delay_s: float = 0.0
## Length of the get-up (the get_up clip, played at its own speed).
@export var carrier_getup_s: float = 0.0

@export_group("Throw Clips (Haymaker)")
## Length of throw_player_defender: the thrower hoists, heaves and flexes.
@export var throw_clip_s: float = 0.0
## Seconds of thrown_player_carrier until he lands on his back (frame 32 at 30 fps);
## he lies on its last frame from there, then gets up as after a big hit.
@export var thrown_clip_s: float = 0.0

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

@export_group("Carrier — Big Hit Knockdown")
## Violent backward impact snap when hit by a BIG_HIT.
@export var carrier_big_hit_impact: CarrierPose
## Knocked straight back and flat on the turf.
@export var carrier_big_hit_down: CarrierPose
@export var carrier_big_hit_fall_s: float = 0.0

@export_group("Paired Tackle Slide (#572)")
## Seconds to smoothly pull the tackler to the carrier's front anchor point (0 disables).
@export var tackle_anchor_lerp_s: float = 0.0
## Distance in meters from the carrier's center to the tackler's anchor point (0 disables).
@export var tackle_anchor_distance_m: float = 0.0
## Horizontal deceleration during the paired takedown slide, in m/s^2 (0 disables).
@export var tackle_slide_decel_mps2: float = 0.0
## Flat dot product below which a wrap tackle uses the from-behind clip pair (#754).
@export_range(-1.0, 1.0) var wrap_behind_dot: float = -0.3


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in [
			"tackler_dive_engage", "tackler_dive_down",
			"tackler_big_hit_engage", "tackler_big_hit_down",
			"carrier_big_hit_impact", "carrier_big_hit_down"]:
		var pose := get(key) as CarrierPose
		if pose == null:
			errors.append("%s is missing" % key)
			continue
		for e in pose.validate():
			errors.append("%s: %s" % [key, e])
	for key: String in [
			"blend_in_s", "blend_out_s", "engage_timeout_s", "recover_s",
			"wrap_clip_s", "tackler_dive_fall_s", "tackler_big_hit_fall_s",
			"carrier_big_hit_fall_s", "big_hit_clip_s", "carrier_getup_delay_s", "carrier_getup_s",
			"throw_clip_s", "thrown_clip_s"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be above 0" % key)
	for key: String in [
			"tackle_anchor_lerp_s", "tackle_anchor_distance_m", "tackle_slide_decel_mps2"]:
		var val := float(get(key))
		if not is_finite(val) or val < 0.0:
			errors.append("%s must be finite and not negative" % key)
	if not is_finite(wrap_behind_dot) or wrap_behind_dot < -1.0 or wrap_behind_dot > 1.0:
		errors.append("wrap_behind_dot must be in [-1, 1]")
	return errors
