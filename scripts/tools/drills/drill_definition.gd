# One scripted drill (issue #616): which bodies spawn where, which commands go
# in on which frame, when it ends and which numbers it records. One file per
# drill in data/drills/. Numbers a drill measures are named in
# data/drills/drill_metrics.tres, not here.
class_name DrillDefinition
extends Resource

## Most bodies a drill may spawn.
const MAX_BODIES := 3

## Matches the drill's rows in drill_metrics.tres, e.g. &"cut_90".
@export var id: StringName = &""
@export var display_name: String = ""
@export var bodies: Array[DrillBodySpec] = []
@export var commands: Array[DrillCommand] = []
## The drill stops at this frame if no end condition fired first.
@export var max_frames: int = 600
## Why a drill stops early.
@export var end_when_stopped: bool = false
## Ends a few frames after a carrier move or wall move has started and
## finished (back to no move, on the turf).
@export var end_when_move_finished: bool = false
## Tackle drills: when a chasing body gets within this many metres of its
## target, the runner calls Tackle.attempt_tackle once. 0 means no tackle.
@export var tackle_range_m: float = 0.0
## Tackle.Attempt used for that call.
@export var tackle_attempt: int = 0
## After the tackle attempt, keep recording this many frames, then end.
@export var frames_after_contact: int = 30


## Problems with the drill, one line each. Empty means valid. `catalog` says
## which drill ids and metrics exist.
func validate(catalog: DrillMetricCatalog) -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("id is empty")
	elif catalog != null and not catalog.has_drill(id):
		errors.append("%s is not in the metric catalog" % id)
	if bodies.is_empty() or bodies.size() > MAX_BODIES:
		errors.append("%s needs 1 to %d bodies, has %d" % [id, MAX_BODIES, bodies.size()])
	for b in bodies:
		if b == null:
			errors.append("%s has a null body" % id)
	if max_frames <= 0:
		errors.append("%s max_frames must be positive" % id)
	var last_frame := 0
	for c in commands:
		if c == null:
			errors.append("%s has a null command" % id)
			continue
		if not DrillCommand.COMMANDS.has(c.command):
			errors.append("%s has unknown command '%s'" % [id, c.command])
		if c.body < 0 or c.body >= bodies.size():
			errors.append("%s command on frame %d targets missing body %d" % [id, c.frame, c.body])
		var dynamic := c.from_wall_run_start or c.when_wall_within_m > 0.0
		if not dynamic and c.frame < last_frame:
			errors.append("%s commands are not in frame order at frame %d" % [id, c.frame])
		if c.repeat_every == 1 or (c.repeat_every > 0 and c.repeat_until <= c.frame):
			errors.append("%s repeating command on frame %d needs repeat_every of 2 or more and a later repeat_until" % [id, c.frame])
		if c.frame >= max_frames:
			errors.append("%s command at frame %d is past max_frames" % [id, c.frame])
		if not dynamic:
			last_frame = maxi(last_frame, c.frame)
	return errors
