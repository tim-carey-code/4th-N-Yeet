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
	if top_speed == 0.0:
		top_speed = sample.top_speed
	turbo_scale = maxf(turbo_scale, sample.turbo_scale)
