# The maths that turns per-frame samples into drill numbers (issue #616).
# Node-free and static: it takes plain arrays (one entry per 60 Hz physics
# frame) so tests feed it hand-made data and the runner (PR 3) feeds it what
# the telemetry sampler recorded. Frames are indices into those arrays; -1
# means "never happened".
class_name DrillMetrics
extends RefCounted

const NEVER := -1


## First frame at or after `from` where speed reaches `target`, or NEVER.
static func first_frame_at_or_above(values: PackedFloat64Array, target: float,
		from: int = 0) -> int:
	for i in range(maxi(from, 0), values.size()):
		if values[i] >= target:
			return i
	return NEVER


## First frame at or after `from` where the value drops below `target`.
static func first_frame_below(values: PackedFloat64Array, target: float,
		from: int = 0) -> int:
	for i in range(maxi(from, 0), values.size()):
		if values[i] < target:
			return i
	return NEVER


## Frames from `from` until speed first reaches `fraction` of `top`
## (fraction 0.9 is "90% of top speed"). NEVER if it does not.
static func frames_to_fraction(speeds: PackedFloat64Array, top: float,
		fraction: float, from: int = 0) -> int:
	var hit := first_frame_at_or_above(speeds, top * fraction, from)
	return NEVER if hit == NEVER else hit - from


## Frames from `from` until speed first falls below `threshold` (stop drill).
static func frames_to_below(speeds: PackedFloat64Array, threshold: float,
		from: int = 0) -> int:
	var hit := first_frame_below(speeds, threshold, from)
	return NEVER if hit == NEVER else hit - from


static func peak(values: PackedFloat64Array, from: int = 0, to: int = -1) -> float:
	var hi := -INF
	for i in _span(values.size(), from, to):
		hi = maxf(hi, values[i])
	return 0.0 if hi == -INF else hi


static func lowest(values: PackedFloat64Array, from: int = 0, to: int = -1) -> float:
	var lo := INF
	for i in _span(values.size(), from, to):
		lo = minf(lo, values[i])
	return 0.0 if lo == INF else lo


## Flat (x, z) distance walked between two frames, summed segment by segment.
## `to` is inclusive; -1 means the last frame.
static func path_length(positions: PackedVector3Array, from: int = 0, to: int = -1) -> float:
	var end := positions.size() - 1 if to < 0 else mini(to, positions.size() - 1)
	var total := 0.0
	for i in range(maxi(from, 0) + 1, end + 1):
		var a := positions[i - 1]
		var b := positions[i]
		total += Vector2(b.x - a.x, b.z - a.z).length()
	return total


## Flat (x, z) straight-line distance between two frames.
static func displacement(positions: PackedVector3Array, from: int, to: int) -> float:
	if positions.is_empty():
		return 0.0
	var a := positions[clampi(from, 0, positions.size() - 1)]
	var b := positions[clampi(to, 0, positions.size() - 1)]
	return Vector2(b.x - a.x, b.z - a.z).length()


## Sideways shift of the body from its start line: how far the position at
## `to` sits off the straight line through `from` along `direction`
## (a flat unit-ish vector). Always positive.
static func lateral_shift(positions: PackedVector3Array, from: int, to: int,
		direction: Vector3) -> float:
	if positions.is_empty():
		return 0.0
	var dir := Vector2(direction.x, direction.z)
	if dir.length() < 0.0001:
		return 0.0
	dir = dir.normalized()
	var a := positions[clampi(from, 0, positions.size() - 1)]
	var b := positions[clampi(to, 0, positions.size() - 1)]
	var d := Vector2(b.x - a.x, b.z - a.z)
	return absf(d.x * dir.y - d.y * dir.x)


## Heading of a flat velocity in degrees about the up axis, 0 along +z,
## range (-180, 180]. A standing body has no heading: returns 0.
static func heading_deg(velocity: Vector3) -> float:
	var flat := Vector2(velocity.x, velocity.z)
	if flat.length() < 0.0001:
		return 0.0
	return rad_to_deg(atan2(flat.x, flat.y))


## Smallest absolute difference between two headings, 0 to 180.
static func angle_between_deg(a: float, b: float) -> float:
	return absf(wrapf(a - b + 180.0, 0.0, 360.0) - 180.0)


## Frames from `from` until the heading is within `tolerance_deg` of
## `target_deg`. NEVER if it never is. Samples where the body is too slow to
## have a heading (speed below `min_speed`) are skipped.
static func frames_to_heading(headings_deg: PackedFloat64Array, speeds: PackedFloat64Array,
		target_deg: float, tolerance_deg: float, from: int = 0, min_speed: float = 0.5) -> int:
	for i in range(maxi(from, 0), headings_deg.size()):
		if i < speeds.size() and speeds[i] < min_speed:
			continue
		if angle_between_deg(headings_deg[i], target_deg) <= tolerance_deg:
			return i - from
	return NEVER


## Share of the entry speed still carried at the exit, as a percentage.
static func speed_kept_pct(entry_speed: float, exit_speed: float) -> float:
	if entry_speed <= 0.0:
		return 0.0
	return exit_speed / entry_speed * 100.0


## First and last frame of the first run of true flags, as (start, end) with
## end inclusive; (NEVER, NEVER) if the flag is never set. Used for windows:
## move active, airborne, wall run, evade.
static func first_window(flags: PackedByteArray, from: int = 0) -> Vector2i:
	var start := NEVER
	for i in range(maxi(from, 0), flags.size()):
		if flags[i] != 0:
			if start == NEVER:
				start = i
		elif start != NEVER:
			return Vector2i(start, i - 1)
	if start != NEVER:
		return Vector2i(start, flags.size() - 1)
	return Vector2i(NEVER, NEVER)


## Length in frames of a window from first_window(); 0 if it never happened.
static func window_frames(window: Vector2i) -> int:
	if window.x == NEVER:
		return 0
	return window.y - window.x + 1


## Highest point above the starting height within a frame range.
static func peak_height(heights: PackedFloat64Array, from: int = 0, to: int = -1) -> float:
	if heights.is_empty():
		return 0.0
	var base := heights[clampi(from, 0, heights.size() - 1)]
	return peak(heights, from, to) - base


static func _span(size: int, from: int, to: int) -> Array:
	var end := size - 1 if to < 0 else mini(to, size - 1)
	return range(maxi(from, 0), end + 1)
