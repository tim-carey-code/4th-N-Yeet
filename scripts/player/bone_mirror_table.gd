# Data-driven bone-swap table for runtime clip mirroring (issue #632).
# Stores left <-> right bone pairs and sagittal axis signs in
# data/players/bone_mirror_table.tres so left-handed carriers can mirror
# authored right-handed clips without duplicating .glb files.
class_name BoneMirrorTable
extends Resource

## Left-bone -> Right-bone map (StringName -> StringName). Lookup is symmetric:
## opposite_bone() returns the partner in either direction, or the input bone
## unchanged for center bones.
@export var bone_pairs: Dictionary = {}
## Axis sign multipliers applied to (x, y, z) of TYPE_ROTATION_3D quaternions
## when mirroring across the sagittal plane. Default (1, -1, -1) mirrors across X.
@export var mirror_rotation_axes: Vector3 = Vector3(1.0, -1.0, -1.0)
## Axis sign multipliers applied to TYPE_POSITION_3D track keys when mirroring.
@export var mirror_position_axes: Vector3 = Vector3(-1.0, 1.0, 1.0)

var _reverse_pairs: Dictionary = {}
var _reverse_for_size := -1


## Returns the opposite-side bone for `bone`, or `bone` itself if it is a
## center bone (not in `bone_pairs`).
func opposite_bone(bone: StringName) -> StringName:
	if bone_pairs.has(bone):
		return bone_pairs[bone] as StringName
	_ensure_reverse()
	if _reverse_pairs.has(bone):
		return _reverse_pairs[bone] as StringName
	return bone


func _ensure_reverse() -> void:
	if _reverse_for_size == bone_pairs.size():
		return
	_reverse_pairs.clear()
	for left_key: Variant in bone_pairs:
		var left := StringName(left_key)
		var right := StringName(bone_pairs[left_key])
		if left != &"" and right != &"":
			_reverse_pairs[right] = left
	_reverse_for_size = bone_pairs.size()


## Problems with the table (empty means valid).
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if bone_pairs.is_empty():
		errors.append("bone_pairs must not be empty")
	var seen_rights := {}
	for left_key: Variant in bone_pairs:
		var left := StringName(left_key)
		var right := StringName(bone_pairs[left_key])
		if left == &"" or right == &"":
			errors.append("bone_pairs cannot contain empty bone names")
			continue
		if left == right:
			errors.append("bone_pairs cannot map %s to itself" % left)
		if seen_rights.has(right):
			errors.append("duplicate right bone target %s" % right)
		seen_rights[right] = true
		if bone_pairs.has(right):
			errors.append("bone_pairs should list each pair once (%s)" % right)
	for axis_name: String in ["mirror_rotation_axes", "mirror_position_axes"]:
		var v: Vector3 = get(axis_name)
		for comp: float in [v.x, v.y, v.z]:
			if not is_equal_approx(absf(comp), 1.0):
				errors.append("%s components must be +1 or -1" % axis_name)
				break
	return errors
