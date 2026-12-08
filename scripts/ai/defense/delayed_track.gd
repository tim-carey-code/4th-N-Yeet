# Where a player was a moment ago (issue #25, docs/gdd/07): man coverage and
# pursuit react to the offense after a reaction delay from difficulty data.
# A small time-stamped history; deterministic because time comes from the
# caller's steps, not the wall clock.
class_name DelayedTrack
extends RefCounted

## How much history (seconds) to keep.
var max_age_s: float = 1.0

var _times := PackedFloat64Array()
var _points := PackedVector2Array()


## Records where the player is at time t (seconds since the snap).
func push(t: float, point: Vector2) -> void:
	_times.append(t)
	_points.append(point)
	# Keep one sample older than max_age_s so a full-delay sample always exists.
	var drop := 0
	while drop + 1 < _times.size() and _times[drop + 1] < t - max_age_s:
		drop += 1
	if drop > 0:
		_times = _times.slice(drop)
		_points = _points.slice(drop)


## Where the player was at time t: the latest sample at or before t, else the
## oldest one.
func at(t: float) -> Vector2:
	if _points.is_empty():
		return Vector2.ZERO
	for i in range(_times.size() - 1, -1, -1):
		if _times[i] <= t + 1e-6:
			return _points[i]
	return _points[0]


## Velocity (yards/sec) at time t, from the samples around it.
func velocity_at(t: float, dt: float) -> Vector2:
	if dt <= 0.0:
		return Vector2.ZERO
	return (at(t) - at(t - dt)) / dt


func is_empty() -> bool:
	return _points.is_empty()
