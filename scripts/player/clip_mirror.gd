# Runtime clip mirroring across the sagittal plane using a BoneMirrorTable
# (issue #632). Produces a duplicated Animation with swapped left/right bone
# tracks and mirrored rotation/position keys so left-handed carriers reuse
# authored right-handed clips without duplicate .glb files.
class_name ClipMirror
extends RefCounted


## Returns a mirrored copy of `source` using `table`. Returns null if `source`
## is null, or an unmirrored duplicate if `table` is null.
static func mirror_animation(source: Animation, table: BoneMirrorTable) -> Animation:
	if source == null:
		return null
	var out := source.duplicate() as Animation
	if table == null:
		return out
	var rot_axes := table.mirror_rotation_axes
	var pos_axes := table.mirror_position_axes
	for t in out.get_track_count():
		var path := String(out.track_get_path(t))
		var colon := path.find(":")
		if colon >= 0:
			var prefix := path.substr(0, colon)
			var bone := StringName(path.substr(colon + 1))
			var swapped := table.opposite_bone(bone)
			if swapped != bone:
				out.track_set_path(t, NodePath("%s:%s" % [prefix, swapped]))
		var kind := out.track_get_type(t)
		if kind == Animation.TYPE_ROTATION_3D:
			for k in out.track_get_key_count(t):
				var q: Quaternion = out.track_get_key_value(t, k)
				var mirrored := Quaternion(q.x * rot_axes.x, q.y * rot_axes.y,
						q.z * rot_axes.z, q.w).normalized()
				out.track_set_key_value(t, k, mirrored)
		elif kind == Animation.TYPE_POSITION_3D:
			for k in out.track_get_key_count(t):
				var p: Vector3 = out.track_get_key_value(t, k)
				out.track_set_key_value(t, k, Vector3(p.x * pos_axes.x,
						p.y * pos_axes.y, p.z * pos_axes.z))
	return out
