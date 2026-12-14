# Pre-snap stances (issue #525): which stance each formation role takes before the
# snap, and how the crouched ones are posed. Looks only: tune the angles by eye in a
# live match. Script defaults are zero or empty (no stance); the numbers live in
# data/players/stance_tuning.tres.
class_name StanceTuning
extends Resource

## Hand on the turf, one foot back (the batch-2 three-point clip).
const THREE_POINT := &"three_point"
## A ready crouch with the hands low: skill players and defensive backs.
const TWO_POINT := &"two_point"
## The QB set under center, hands forward.
const QB_SET := &"qb_set"
## The center over the ball, his snapping hand on it (#739).
const CENTER := &"center"
## The QB waiting in the shotgun, hands out as a target (#739).
const QB_GUN := &"qb_gun"
const KINDS: Array[StringName] = [THREE_POINT, TWO_POINT, QB_SET, CENTER, QB_GUN]

## Formation role (trailing digits ignored, so WR1 and WR2 are "WR") to a stance
## kind. A role not listed stands as before.
@export var role_stances: Dictionary = {}
## A body moving faster than this (a shift, motion) leaves its stance, in m/s.
@export var break_speed_mps: float = 0.0
## Seconds to ease into a posed stance, and out of it on the snap.
@export var blend_in_s: float = 0.0
@export var release_s: float = 0.0
## Seconds the three-point clip crossfades with the run clips.
@export var clip_xfade_s: float = 0.0

@export_group("Two-point stance")
## Knee bend: how far each thigh swings forward (and each shin back), in degrees.
@export var two_point_knee_bend_deg: float = 0.0
## How far the body drops to keep the feet planted with the bent knees, in meters
## (about the leg length times one minus the cosine of the bend; more sinks the feet).
@export var two_point_drop_m: float = 0.0
## Forward lean of the back, in degrees.
@export var two_point_lean_deg: float = 0.0

@export_group("QB under center")
@export var qb_knee_bend_deg: float = 0.0
@export var qb_drop_m: float = 0.0
@export var qb_lean_deg: float = 0.0
## How far the arms reach forward to the center, 0 to 1.
@export_range(0.0, 1.0) var qb_arm_reach: float = 0.0


## A role name without its trailing digits: "WR2" is "WR", "G" stays "G".
static func role_key(role: StringName) -> String:
	var key := String(role)
	while key.length() > 1 and key[key.length() - 1] >= "0" and key[key.length() - 1] <= "9":
		key = key.left(key.length() - 1)
	return key


## The stance kind for a formation role, or &"" for none.
func stance_for(role: StringName) -> StringName:
	return StringName(role_stances.get(role_key(role), &""))


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for role: Variant in role_stances:
		if not KINDS.has(StringName(role_stances[role])):
			errors.append("role_stances[%s] is not a known stance" % str(role))
	for key: String in ["break_speed_mps", "blend_in_s", "release_s", "clip_xfade_s",
			"two_point_knee_bend_deg", "two_point_drop_m", "two_point_lean_deg",
			"qb_knee_bend_deg", "qb_drop_m", "qb_lean_deg", "qb_arm_reach"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and not negative" % key)
	if qb_arm_reach > 1.0:
		errors.append("qb_arm_reach must be between 0 and 1")
	if not role_stances.is_empty() and (blend_in_s <= 0.0 or release_s <= 0.0):
		errors.append("blend_in_s and release_s must be positive when roles have stances")
	return errors
