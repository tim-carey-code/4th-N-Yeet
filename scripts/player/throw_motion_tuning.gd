# Key poses and timing for the QB throwing motion (issue #418). Looks only. Every
# value is a guess to tune by eye in a live match once a CEO has seen the throw.
class_name ThrowMotionTuning
extends Resource

## Plant: both hands at the chest, head turned to the target.
@export var plant: ThrowPose
## Cock-back at full windup: the throwing arm pulled back with the elbow by the
## ear, the off arm pointing at the target.
@export var cock: ThrowPose
## Style throw cocks, replacing `cock`.
@export var cock_behind_back: ThrowPose
@export var cock_through_legs: ThrowPose
## Release follow-through: starts at `follow_start` and the throwing arm whips to
## `follow_end` over the first follow_whip_share of the follow-through. Only the
## throwing arm of `follow_end` is used; the rest of the pose fades out from
## `follow_start`.
@export var follow_start: ThrowPose
@export var follow_end: ThrowPose
## Share of PlayerVisualTuning.throw_follow_s the throwing arm takes to whip through.
@export var follow_whip_share: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for pose_name: String in ["plant", "cock", "cock_behind_back", "cock_through_legs",
			"follow_start", "follow_end"]:
		if get(pose_name) == null:
			errors.append("%s pose is missing" % pose_name)
	if not is_finite(follow_whip_share) or follow_whip_share <= 0.0 or follow_whip_share > 1.0:
		errors.append("follow_whip_share must be above 0 and at most 1")
	return errors
