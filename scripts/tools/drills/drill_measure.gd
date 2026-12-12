# Turns a DrillTrace into the numbers a drill records (issue #616). The metric
# names and units are the ones in data/drills/drill_metrics.tres. Node-free.
#
# Frames are counted from the command that starts the measured part (the turn,
# the stick release, the turbo press). Because a command on frame T first shows
# in trace entry T + 1, the smallest possible count is 1. -1 means "never
# happened" for a frame count.
class_name DrillMeasure
extends RefCounted

## Heading tolerance for "reached the new line".
const HEADING_TOLERANCE_DEG := 5.0
## A body slower than this counts as stopped.
const STOPPED_MPS := 0.5
## "100% of top speed" is reached at this share, to absorb float noise.
const FULL_SPEED_SHARE := 0.999


## Returns {metric name: value} for `drill_id`. `def` gives the command frames.
static func measure(drill_id: StringName, trace: DrillTrace, def: DrillDefinition) -> Dictionary:
	match drill_id:
		&"top_speed":
			return _top_speed(trace, def)
		&"stop":
			return _stop(trace, def)
		&"cut_45", &"cut_90", &"cut_180":
			return _cut(drill_id, trace, def)
	return {}


## The frame of the last command of this kind on body 0, or -1.
static func last_command_frame(def: DrillDefinition, command: StringName) -> int:
	var frame := -1
	for c in def.commands:
		if c.body == 0 and c.command == command:
			frame = maxi(frame, c.frame)
	return frame


## The frame of the first turbo press on body 0, or -1.
static func turbo_press_frame(def: DrillDefinition) -> int:
	for c in def.commands:
		if c.body == 0 and c.command == &"turbo" and c.value > 0.5:
			return c.frame
	return -1


static func _top_speed(t: DrillTrace, def: DrillDefinition) -> Dictionary:
	var press := turbo_press_frame(def)
	var walk_end := press if press >= 0 else t.size() - 1
	var top := t.top_speed
	var m := {}
	var f50 := DrillMetrics.first_frame_at_or_above(t.speeds, top * 0.5)
	var f90 := DrillMetrics.first_frame_at_or_above(t.speeds, top * 0.9)
	var f100 := DrillMetrics.first_frame_at_or_above(t.speeds, top * FULL_SPEED_SHARE)
	m[&"frames_to_50pct"] = f50
	m[&"frames_to_90pct"] = f90
	m[&"frames_to_100pct"] = f100
	m[&"peak_speed"] = DrillMetrics.peak(t.speeds, 0, walk_end)
	m[&"metres_to_90pct"] = DrillMetrics.path_length(t.positions, 0, f90) if f90 >= 0 else 0.0
	if press >= 0:
		var turbo_top := top * t.turbo_scale
		m[&"peak_speed_turbo"] = DrillMetrics.peak(t.speeds, press)
		var full := DrillMetrics.first_frame_at_or_above(t.speeds, turbo_top * FULL_SPEED_SHARE, press)
		m[&"frames_to_100pct_turbo"] = full - press if full >= 0 else -1
	return m


static func _stop(t: DrillTrace, def: DrillDefinition) -> Dictionary:
	var release := last_command_frame(def, &"move")
	var hit := DrillMetrics.first_frame_below(t.speeds, STOPPED_MPS, release + 1)
	var m := {}
	m[&"frames_to_stopped"] = hit - release if hit >= 0 else -1
	m[&"stop_distance"] = DrillMetrics.path_length(t.positions, release, hit) if hit >= 0 \
			else DrillMetrics.path_length(t.positions, release)
	return m


static func _cut(drill_id: StringName, t: DrillTrace, def: DrillDefinition) -> Dictionary:
	var turn := last_command_frame(def, &"move")
	var target := 0.0
	for c in def.commands:
		if c.body == 0 and c.command == &"move" and c.frame == turn:
			target = c.value
	var entry := t.speeds[mini(turn, t.size() - 1)]
	var to_heading := DrillMetrics.frames_to_heading(t.headings_deg, t.speeds, target,
			HEADING_TOLERANCE_DEG, turn + 1)
	var done := turn + 1 + to_heading if to_heading >= 0 else t.size() - 1
	var exit_speed := t.speeds[done]
	var m := {}
	m[&"frames_to_heading"] = to_heading + 1 if to_heading >= 0 else -1
	m[&"min_speed"] = DrillMetrics.lowest(t.speeds, turn, done)
	m[&"exit_speed"] = exit_speed
	m[&"speed_kept"] = DrillMetrics.speed_kept_pct(entry, exit_speed)
	if drill_id != &"cut_45":
		var window := DrillMetrics.first_window(t.planting, turn)
		m[&"plant_on_frame"] = window.x - turn if window.x >= 0 else -1
		m[&"plant_off_frame"] = window.y - turn + 1 if window.x >= 0 else -1
	return m
