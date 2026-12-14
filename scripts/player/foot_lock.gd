# Foot lock (issue #704): holds a planted foot still on the turf while the body
# above it moves at whatever speed the game gives it.
#
# A clip's planted foot slides back under the hips at the one speed the clip was
# made for. A throw plant brakes from any run speed, so no single clip speed is
# right. While the lock is on, a foot whose toe joint comes down is pinned where it
# landed (in the world) and the leg is re-posed with a two-bone solve to keep it
# there; the foot keeps the clip's own height and rotation, so heel raises and
# toe-offs still read. When the foot lifts it eases back onto the clip.
#
# Procedural, not a clip, and looks only: movement, facing and the ball never read
# it. PlayerVisual owns one (`PlayerVisual.foot_lock`) and calls pose_bones() from
# the AnimationTree's mixer_applied after the other code poses, each rendered
# frame, with the skeleton's world transform as it is drawn.
class_name FootLock
extends RefCounted

const SIDES: Array[StringName] = [&"Left", &"Right"]

var tuning: FootLockTuning

var _skeleton_id := 0
## Per side: bone indices, whether the foot is locked, where its toe joint is held
## (world) and how far the foot is drawn from the clip's own place (world).
var _feet: Array[Dictionary] = []


func _init(t: FootLockTuning) -> void:
	tuning = t


## True while the foot on `side` (&"Left" or &"Right") is pinned.
func is_locked(side: StringName) -> bool:
	for f in _feet:
		if f.side == side:
			return f.locked
	return false


## True while either foot is drawn away from the clip's own place.
func is_posing() -> bool:
	for f in _feet:
		if f.locked or (f.offset as Vector3).length_squared() > 0.00000001:
			return true
	return false


## Lets both feet go at once and drops any easing: for a cut to another pose.
func reset() -> void:
	for f in _feet:
		f.locked = false
		f.offset = Vector3.ZERO


## One rendered frame. `world` is the skeleton's world transform as it is drawn.
## `active` says the clip on the legs wants its planted feet held (PlayerVisual:
## the throw plant); with it off the feet let go and ease back onto the clip.
func pose_bones(skeleton: Skeleton3D, world: Transform3D, active: bool, speed_mps: float, delta: float) -> void:
	if tuning == null or not tuning.enabled or skeleton == null:
		return
	if not _bind(skeleton):
		return
	var to_local := world.affine_inverse().basis
	for f in _feet:
		var toe := world * skeleton.get_bone_global_pose(f.toes).origin
		var height := toe.y - world.origin.y
		if f.locked:
			if not active or height > tuning.release_height_m:
				f.locked = false
		elif active and height < tuning.contact_height_m and speed_mps <= tuning.max_lock_speed_mps:
			f.locked = true
			f.anchor = toe + (f.offset as Vector3)
		if f.locked:
			f.offset = Vector3(f.anchor.x - toe.x, 0.0, f.anchor.z - toe.z)
		else:
			f.offset = (f.offset as Vector3).move_toward(Vector3.ZERO, tuning.release_mps * delta)
		var offset := f.offset as Vector3
		if offset.length_squared() <= 0.00000001:
			continue
		var ankle := skeleton.get_bone_global_pose(f.foot).origin
		var reached := solve_leg(skeleton, f.upper, f.lower, f.foot, ankle + to_local * offset, tuning.max_stretch)
		if f.locked:
			# A leg at full stretch drags its foot: hold it where the leg left it.
			var drag := world.basis * (reached - ankle) - offset
			if Vector2(drag.x, drag.z).length_squared() > 0.000001:
				f.anchor += Vector3(drag.x, 0.0, drag.z)
				f.offset = offset + Vector3(drag.x, 0.0, drag.z)


## Re-poses one leg so its ankle sits at `target` (skeleton space), bending the
## knee the way the clip already bends it and keeping the foot's own rotation.
## The leg never stretches past `max_stretch` of its length. Returns where the
## ankle ended up.
static func solve_leg(skeleton: Skeleton3D, upper: int, lower: int, foot: int, target: Vector3,
		max_stretch: float, end_follows := false) -> Vector3:
	var ug := skeleton.get_bone_global_pose(upper)
	var lg := skeleton.get_bone_global_pose(lower)
	var fg := skeleton.get_bone_global_pose(foot)
	var hip := ug.origin
	var thigh := lg.origin - hip
	var shin := fg.origin - lg.origin
	var la := thigh.length()
	var lb := shin.length()
	var reach := target - hip
	if la < 0.0001 or lb < 0.0001 or reach.length_squared() < 0.00000001:
		return fg.origin
	var d := clampf(reach.length(), absf(la - lb) + 0.001, (la + lb) * clampf(max_stretch, 0.5, 1.0))
	var dir := reach.normalized()
	# The knee stays on the side of the hip-to-ankle line the clip has it on.
	var bend := thigh - dir * thigh.dot(dir)
	if bend.length_squared() < 0.000001:
		bend = ug.basis.z - dir * ug.basis.z.dot(dir)
	if bend.length_squared() < 0.000001:
		return fg.origin
	bend = bend.normalized()
	var along := (la * la + d * d - lb * lb) / (2.0 * d)
	var knee := hip + dir * along + bend * sqrt(maxf(la * la - along * along, 0.0))
	var ankle := hip + dir * d
	var turn_thigh := Quaternion(thigh.normalized(), (knee - hip).normalized())
	var turn_shin := Quaternion((turn_thigh * shin).normalized(), (ankle - knee).normalized())
	var parent := skeleton.get_bone_parent(upper)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var new_upper := Basis(turn_thigh) * ug.basis.orthonormalized()
	var new_lower := Basis(turn_shin * turn_thigh) * lg.basis.orthonormalized()
	skeleton.set_bone_pose_rotation(upper, (parent_basis.inverse() * new_upper).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(lower, (new_upper.inverse() * new_lower).get_rotation_quaternion())
	# A foot keeps the clip's rotation; a hand (end_follows) turns with its forearm.
	if end_follows:
		return ankle
	skeleton.set_bone_pose_rotation(foot, (new_lower.inverse() * fg.basis.orthonormalized()).get_rotation_quaternion())
	return ankle


func _bind(skeleton: Skeleton3D) -> bool:
	if _skeleton_id == skeleton.get_instance_id():
		return not _feet.is_empty()
	_skeleton_id = skeleton.get_instance_id()
	_feet = []
	for side in SIDES:
		var f := {
			"side": side,
			"upper": skeleton.find_bone("%sUpperLeg" % side),
			"lower": skeleton.find_bone("%sLowerLeg" % side),
			"foot": skeleton.find_bone("%sFoot" % side),
			"toes": skeleton.find_bone("%sToes" % side),
			"locked": false,
			"anchor": Vector3.ZERO,
			"offset": Vector3.ZERO,
		}
		if f.upper < 0 or f.lower < 0 or f.foot < 0 or f.toes < 0:
			_feet = []
			return false
		_feet.append(f)
	return true
