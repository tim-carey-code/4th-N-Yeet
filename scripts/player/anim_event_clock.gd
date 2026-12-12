# Walks a runner's step phase and says which table rows it crossed (issue #550).
# Pure logic: PlayerVisual feeds it the frame's delta, the stride-matched clip rate
# and the state, and fires what comes back. No nodes, so tests drive it directly.
class_name AnimEventClock
extends RefCounted

## Where in the current gait loop the feet are, 0 to 1. Carried across a jog/sprint
## switch so the stride does not restart, held while nothing steps.
var phase := 0.0
## The clip the last step used (&"" when it did not step).
var clip: StringName = &""
var _table: AnimEventTable
## Reused every step, so a runner does not allocate per frame; valid until the next step.
var _fired: Array[AnimEvent] = []
var _crossed: Array[AnimEvent] = []


func _init(table: AnimEventTable = null) -> void:
	_table = table


func set_table(table: AnimEventTable) -> void:
	_table = table


## The gait clip whose rows apply at this ground speed.
func clip_for_speed(speed_mps: float) -> StringName:
	if _table == null or speed_mps < _table.gait_min_speed_mps:
		return &""
	return &"Sprint" if speed_mps >= _table.sprint_clip_speed_mps else &"Jog"


## Moves the phase one frame and returns the rows it crossed (an array reused by the
## next step). `clip_length_s` is the
## gait clip's length, `time_scale` the playback rate the tree runs it at (0 in the
## air, so the phase holds). Nothing fires, and the phase holds, while airborne, down,
## below walking pace or with no time passing (a paused game).
func step(delta: float, clip_length_s: float, time_scale: float, speed_mps: float,
		grounded: bool, down: bool) -> Array[AnimEvent]:
	clip = &""
	_fired.clear()
	if _table == null or delta <= 0.0 or clip_length_s <= 0.0 or time_scale <= 0.0 \
			or not grounded or down:
		return _fired
	clip = clip_for_speed(speed_mps)
	if clip == &"":
		return _fired
	var advance := delta * time_scale / clip_length_s
	_crossed.clear()
	_table.crossed_into(_crossed, clip, phase, advance)
	for e in _crossed:
		if speed_mps >= e.min_speed_mps:
			_fired.append(e)
	phase = fposmod(phase + advance, 1.0)
	return _fired
