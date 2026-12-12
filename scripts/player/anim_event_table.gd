# The animation event table (issue #550): footsteps, landings and wall touches as
# data keyed to clip timing, in data/players/anim_event_table.tres. PlayerVisual
# fires the rows, MatchSfx plays their cues and TurfDust shows their particles.
class_name AnimEventTable
extends Resource

## State triggers (AnimEvent.clip values that are not clips).
const LAND := &"land"
const WALL_TOUCH := &"wall_touch"

@export var events: Array[AnimEvent] = []
@export var particles: Array[AnimParticle] = []
## Below this ground speed a runner is walking in place or idle: no footsteps, and the
## step phase holds.
@export_range(0.0, 10.0) var gait_min_speed_mps: float = 1.0
## At or above this speed the Sprint clip's rows fire, below it the Jog clip's. Keep it
## between the blend space's jog and sprint speeds.
@export_range(0.0, 20.0) var sprint_clip_speed_mps: float = 5.0


func find_particle(particle_id: StringName) -> AnimParticle:
	for p in particles:
		if p != null and p.id == particle_id:
			return p
	return null


## The rows of a clip or trigger, in the order of the table.
func events_for(clip: StringName) -> Array[AnimEvent]:
	var out: Array[AnimEvent] = []
	for e in events:
		if e != null and e.clip == clip:
			out.append(e)
	return out


## The rows of `clip` whose phase was crossed moving from `from_phase` (in 0 to 1)
## forward by `advance` loops (0 or more, normally well under 1). A row fires once per
## crossing: at the end phase, not the start. Exactly one loop or more fires every row
## once per loop.
func crossed(clip: StringName, from_phase: float, advance: float) -> Array[AnimEvent]:
	var out: Array[AnimEvent] = []
	if advance <= 0.0:
		return out
	var end := from_phase + advance
	for e in events_for(clip):
		var t := e.phase
		while t <= end:
			if t > from_phase:
				out.append(e)
			t += 1.0
	return out


## Problems with the table (empty means fine).
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var seen := {}
	for p in particles:
		if p == null or p.id == &"":
			problems.append("particle without id")
		elif seen.has(p.id):
			problems.append("duplicate particle %s" % p.id)
		else:
			seen[p.id] = true
	for e in events:
		if e == null:
			problems.append("empty event slot")
			continue
		if e.clip == &"":
			problems.append("event without clip")
		if e.cue_id == &"" and e.particle_id == &"":
			problems.append("event on %s has no cue or particle" % e.clip)
		if e.particle_id != &"" and find_particle(e.particle_id) == null:
			problems.append("event on %s names unknown particle %s" % [e.clip, e.particle_id])
	return problems
