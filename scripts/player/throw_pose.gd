# One key pose of the QB throwing motion (issue #418): how far the chest and head
# turn and where each arm points. ThrowMotion blends between these; the values live
# in data/players/throw_motion_tuning.tres.
#
# Written for a right-handed QB in the model's local axes (+Z chest, +X left front
# shoulder, -X right throwing arm) and mirrored in code for a left-handed one.
# Arm values are directions: ThrowMotion normalizes them, so only the direction
# matters. Zero leaves the clip alone.
class_name ThrowPose
extends Resource

## Degrees about X (forward), Y (to the left) and Z (toward the right shoulder).
@export var chest_deg := Vector3.ZERO
@export var head_deg := Vector3.ZERO
## The throwing arm and the other (off) arm.
@export var throw_arm := Vector3.ZERO
@export var throw_forearm := Vector3.ZERO
@export var off_arm := Vector3.ZERO
@export var off_forearm := Vector3.ZERO
