# Thresholds for MotionQA (issue #719, item 3). Values live in
# data/players/motion_qa_tuning.tres; tools/blender/moves/motion_qa.py reads the
# same file at build time, so the build and CI judge clips the same way.
class_name MotionQATuning
extends Resource

## The ball of a foot at or below this height (m) counts as on the turf.
@export var plant_height_m: float = 0.04
## Most a planted foot's speed may change in one frame (m per frame, per frame).
## A stride under a moving capsule moves the foot steadily; a slide or a hitch
## shows up as a change in that speed.
@export var max_plant_jerk_m: float = 0.004
## A bone pops when its rotation on a frame is more than this far (degrees)
## from halfway between the frames either side.
@export var pop_min_deg: float = 35.0
## Most any bone may turn between the last and first frame of a loop (degrees).
@export var max_loop_seam_deg: float = 10.0
## Knee bend range in degrees. Negative is bent backwards.
@export var knee_min_deg: float = -5.0
@export var knee_max_deg: float = 160.0
## Most an elbow may fold, in degrees.
@export var elbow_max_deg: float = 165.0
## Clips whose limbs are thrown around by a hit, skipped by the joint check.
@export var joint_limit_exempt: PackedStringArray = []
## clip file -> Vector2(from_s, to_s): both hands on the ball over that window.
@export var two_hand_holds: Dictionary = {}
## Most the two hands may be apart while both hold the ball (m, wrist to wrist).
@export var max_hand_gap_m: float = 0.3
## Clips that already fail a check when it was added: clip file ->
## PackedStringArray of check names ("foot_slide", "pops", "joint_limits",
## "hand_contact"). CI skips these, and fails once one passes, so a fixed clip
## comes off the list. Never add a new clip here to get it through.
@export var known_issues: Dictionary = {}


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key in ["plant_height_m", "max_plant_jerk_m", "pop_min_deg",
			"max_loop_seam_deg", "max_hand_gap_m"]:
		var v: float = get(key)
		if not is_finite(v) or v <= 0.0:
			errors.append("%s must be above 0" % key)
	if knee_min_deg >= knee_max_deg:
		errors.append("knee_min_deg must be below knee_max_deg")
	if elbow_max_deg <= 0.0:
		errors.append("elbow_max_deg must be above 0")
	for clip in two_hand_holds:
		var w = two_hand_holds[clip]
		if not w is Vector2 or w.x > w.y:
			errors.append("two_hand_holds[%s] must be Vector2(from_s, to_s)" % clip)
	for clip in known_issues:
		for check in known_issues[clip]:
			if not check in MotionQA.CHECKS:
				errors.append("known_issues[%s] names unknown check %s" % [clip, check])
	return errors
