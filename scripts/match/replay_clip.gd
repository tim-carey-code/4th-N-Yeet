# One recorded play (issue #261): a list of frames, each a list of transforms in a
# fixed slot order (every body in roster order, then the ball, then the ball's
# mesh) with the time it was taken. A ring: at max_frames the oldest frame drops.
# Pure data and maths, no nodes, so it can be tested without a match.
class_name ReplayClip
extends RefCounted

var max_frames := 900
var times := PackedFloat32Array()
## One Array[Transform3D] per frame, same length as times.
var frames: Array = []


func _init(p_max_frames := 900) -> void:
	max_frames = maxi(p_max_frames, 2)


func size() -> int:
	return times.size()


func is_empty() -> bool:
	return times.is_empty()


## Adds a frame taken at time_s. Frames must come in time order.
func add(time_s: float, transforms: Array) -> void:
	times.append(time_s)
	frames.append(transforms)
	while times.size() > max_frames:
		times.remove_at(0)
		frames.pop_front()


func start_s() -> float:
	return times[0] if not times.is_empty() else 0.0


func end_s() -> float:
	return times[times.size() - 1] if not times.is_empty() else 0.0


## Seconds from the first frame to the last.
func duration_s() -> float:
	return end_s() - start_s()


## The transforms at time_s (clipped to the clip), blended between the two frames
## around it: positions lerp, rotations slerp. Empty for an empty clip.
func sample(time_s: float) -> Array:
	if times.is_empty():
		return []
	var t := clampf(time_s, start_s(), end_s())
	var hi := times.size() - 1
	var lo := 0
	# The last frame at or before t, by binary search.
	var left := 0
	var right := hi
	while left < right:
		var mid := (left + right + 1) / 2
		if times[mid] <= t:
			left = mid
		else:
			right = mid - 1
	lo = left
	if lo >= hi:
		return (frames[hi] as Array).duplicate()
	var span := times[lo + 1] - times[lo]
	var weight := (t - times[lo]) / span if span > 0.00001 else 0.0
	var a: Array = frames[lo]
	var b: Array = frames[lo + 1]
	var out: Array = []
	for i in a.size():
		out.append((a[i] as Transform3D).interpolate_with(b[i] as Transform3D, weight))
	return out
