# Key poses and timing for the ball carrier move animations (issue #391): juke,
# spin, hurdle, stiff arm and their style versions. Looks only. What the moves do
# is in CarrierMoveTuning. Every value is a guess to tune by eye in
# scenes/match/carrier_moves_demo.tscn and contact_moves_demo.tscn.
class_name CarrierMotionTuning
extends Resource

## Seconds to ease into a pose, and back to the run after the last one.
@export var blend_in_s: float = 0.0
@export var blend_out_s: float = 0.0

@export_group("Juke")
@export var juke_step: CarrierPose
@export var juke_step_s: float = 0.0
## Side hop: how high the body hops at the middle of it, in meters.
@export var juke_hop: CarrierPose
@export var juke_hop_s: float = 0.0
@export var juke_hop_lift_m: float = 0.0
## Style: sells the wrong way for head_fake_share of the time, then cuts.
@export var head_fake: CarrierPose
@export var head_fake_cut: CarrierPose
@export var head_fake_s: float = 0.0
@export var head_fake_share: float = 0.0

@export_group("Spin")
## The tuck lasts as long as the spin itself (CarrierMoveTuning.spin_duration_s).
@export var spin_tuck: CarrierPose

@export_group("Hurdle")
## Both last as long as the jump. The lift is on top of the jump's own height.
@export var hurdle: CarrierPose
@export var hurdle_lift_m: float = 0.0
@export var style_hurdle: CarrierPose
@export var style_hurdle_lift_m: float = 0.0
## Style: share of the jump by which the body is fully backwards, and share at
## which it starts turning on around to face forward again by the landing.
@export var style_hurdle_back_share: float = 0.0
@export var style_hurdle_return_share: float = 0.0

@export_group("Wall catch")
## After a wall catch lands: arms thrown out to the sides, feet planted wide.
## Held for wall_catch_finish_s, then it eases back to the run.
@export var wall_catch_finish: CarrierPose
@export var wall_catch_finish_s: float = 0.0

@export_group("Stiff arm")
@export var stiff_arm: CarrierPose
@export var stiff_arm_s: float = 0.0
## Seconds the arm stays on a tackler it just beat.
@export var stiff_arm_contact_s: float = 0.0
## The arm points at a beaten tackler, but at least this far forward (0 to 1), so
## it never bends behind the back. Also how far up it points.
@export var reach_min_forward: float = 0.0
@export var reach_up: float = 0.0
## Style: reach (the stiff arm pose), grab, then throw. The shares are when the
## grab and the throw start.
@export var grab: CarrierPose
@export var toss: CarrierPose
@export var style_stiff_arm_s: float = 0.0
@export var grab_share: float = 0.0
@export var toss_share: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["juke_step", "juke_hop", "head_fake", "head_fake_cut", "spin_tuck", "hurdle",
			"style_hurdle", "stiff_arm", "grab", "toss", "wall_catch_finish"]:
		var pose := get(key) as CarrierPose
		if pose == null:
			errors.append("%s is missing" % key)
			continue
		for e in pose.validate():
			errors.append("%s: %s" % [key, e])
	for key: String in ["blend_in_s", "blend_out_s", "juke_step_s", "juke_hop_s", "head_fake_s",
			"stiff_arm_s", "style_stiff_arm_s", "wall_catch_finish_s"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be above 0" % key)
	for key: String in ["juke_hop_lift_m", "hurdle_lift_m", "style_hurdle_lift_m", "stiff_arm_contact_s"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if head_fake_share <= 0.0 or head_fake_share >= 1.0:
		errors.append("head_fake_share must be between 0 and 1")
	if style_hurdle_back_share <= 0.0 or style_hurdle_return_share < style_hurdle_back_share \
			or style_hurdle_return_share >= 1.0:
		errors.append("style hurdle shares need 0 < back <= return < 1")
	if grab_share <= 0.0 or toss_share <= grab_share or toss_share >= 1.0:
		errors.append("style stiff arm shares need 0 < grab < toss < 1")
	if reach_min_forward < 0.0 or reach_min_forward > 1.0 or absf(reach_up) > 1.0:
		errors.append("reach_min_forward must be 0 to 1 and reach_up -1 to 1")
	return errors
