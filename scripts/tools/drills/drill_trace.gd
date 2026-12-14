# What one body did during a drill (issue #616): one entry per 60 Hz physics
# frame, taken through TelemetrySampler. Entry i is the state before the
# commands of frame i are applied, so a command given on frame T first shows
# in entry T + 1. DrillMeasure turns a trace into numbers.
class_name DrillTrace
extends RefCounted

var speeds := PackedFloat64Array()
var headings_deg := PackedFloat64Array()
var positions := PackedVector3Array()
var planting := PackedByteArray()
## CarrierMoves.State and WallMoves.State per frame.
var move_states := PackedInt32Array()
var wall_states := PackedInt32Array()
var evading := PackedByteArray()
var on_floor := PackedByteArray()
## Seconds of dive recovery left per frame.
var dive_recover_s := PackedFloat64Array()
## Position of the second body (tackler, defender) per frame, if there is one.
var other_positions := PackedVector3Array()
## Frame (entry index) of the first tackle attempt or intercept, or -1.
var contact_frame := -1
## Frame (entry index) body 0 started a wall catch leap (wall_catch_started),
## or -1. Overwritten by each leap, so it is the leap the catch came from.
var leap_frame := -1
## Frame (entry index) Ball.wall_caught fired for body 0, or -1.
var caught_frame := -1
## Largest angle a leading chaser aimed off the carrier during the chase.
var lead_angle_deg := 0.0
## What the runner saw at contact: closing_speed, angle_deg, tier, outcome,
## lead_angle_deg (pursuit). Empty until contact.
var contact := {}
## Top speed of the body (tuning, with its rating applied), no turbo.
var top_speed := 0.0
## Largest turbo multiplier seen while turbo was active, 1.0 if never.
var turbo_scale := 1.0


func size() -> int:
	return speeds.size()


func add(sample: TelemetrySampler) -> void:
	speeds.append(sample.speed)
	headings_deg.append(sample.heading_deg)
	positions.append(sample.position)
	planting.append(1 if sample.planting else 0)
	move_states.append(sample.move_state)
	wall_states.append(sample.wall_state)
	evading.append(1 if sample.evading else 0)
	on_floor.append(1 if sample.on_floor else 0)
	dive_recover_s.append(sample.dive_recover_s)
	if top_speed == 0.0:
		top_speed = sample.top_speed
	turbo_scale = maxf(turbo_scale, sample.turbo_scale)
