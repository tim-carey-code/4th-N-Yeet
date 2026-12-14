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
		&"juke", &"spin", &"stiff_arm":
			return _carrier_move(drill_id, trace, def)
		&"hurdle":
			return _hurdle(trace, def)
		&"dive":
			return _dive(trace, def)
		&"wall_run":
			return _wall_run(trace)
		&"wall_jump":
			return _wall_jump(trace)
		&"wall_catch":
			return _wall_catch(trace)
		&"tackle_front", &"tackle_side", &"tackle_back":
			return _tackle(trace)
		&"pursuit_angle":
			return _pursuit(trace)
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


## CarrierMoves.State for each move drill.
const MOVE_STATE := {
	&"juke": CarrierMoves.State.JUKE,
	&"spin": CarrierMoves.State.SPIN,
	&"stiff_arm": CarrierMoves.State.STIFF_ARM,
}


## 1 where the state equals `value`, else 0.
static func flags_equal(states: PackedInt32Array, value: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(states.size())
	for i in states.size():
		out[i] = 1 if states[i] == value else 0
	return out


## 1 where the body was off the turf.
static func flags_airborne(on_floor: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(on_floor.size())
	for i in on_floor.size():
		out[i] = 0 if on_floor[i] == 1 else 1
	return out


static func heights_of(positions: PackedVector3Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(positions.size())
	for i in positions.size():
		out[i] = positions[i].y
	return out


## First frame of the window at or after `from`: the window of `flags`.
static func window_from(flags: PackedByteArray, from: int) -> Vector2i:
	return DrillMetrics.first_window(flags, maxi(from, 0))


static func _at(values: PackedFloat64Array, i: int) -> float:
	return values[clampi(i, 0, values.size() - 1)]


## Juke, spin and stiff arm. The window is the frames the move state is on.
## Cooldown is the frames from the move's start to the start of the next one,
## asked for as soon as possible (the definition pulses the button).
static func _carrier_move(drill_id: StringName, t: DrillTrace, def: DrillDefinition) -> Dictionary:
	var flags := flags_equal(t.move_states, MOVE_STATE[drill_id])
	var w := window_from(flags, 0)
	var m := {}
	if w.x < 0:
		return m
	var start := w.x
	m[&"move_frames"] = DrillMetrics.window_frames(w)
	m[&"entry_speed"] = _at(t.speeds, start - 1)
	m[&"exit_speed"] = _at(t.speeds, w.y + 1)
	var again := window_from(flags, w.y + 1)
	m[&"cooldown_frames"] = again.x - start if again.x >= 0 else -1
	if drill_id == &"stiff_arm":
		m[&"active_start_frame"] = 0
		m[&"active_end_frame"] = DrillMetrics.window_frames(w) - 1
	else:
		var ev := window_from(t.evading, start - 1)
		m[&"evade_start_frame"] = ev.x - start if ev.x >= 0 else -1
		m[&"evade_end_frame"] = ev.y - start if ev.x >= 0 else -1
	if drill_id == &"juke":
		var h := deg_to_rad(_at(t.headings_deg, start - 1))
		m[&"sideways_shift"] = DrillMetrics.lateral_shift(t.positions, start - 1, w.y + 1,
				Vector3(sin(h), 0.0, cos(h)))
	return m


static func _hurdle(t: DrillTrace, def: DrillDefinition) -> Dictionary:
	var press := last_command_frame(def, &"jump")
	var w := window_from(flags_airborne(t.on_floor), maxi(press, 0))
	var m := {}
	if w.x < 0:
		return m
	m[&"airtime_frames"] = DrillMetrics.window_frames(w)
	m[&"peak_height"] = DrillMetrics.peak_height(heights_of(t.positions), w.x - 1, w.y)
	m[&"distance"] = DrillMetrics.path_length(t.positions, w.x - 1, w.y + 1)
	m[&"landing_speed"] = _at(t.speeds, w.y + 1)
	return m


static func _dive(t: DrillTrace, def: DrillDefinition) -> Dictionary:
	var w := window_from(flags_equal(t.move_states, CarrierMoves.State.DIVE), 0)
	var m := {}
	if w.x < 0:
		return m
	m[&"airtime_frames"] = DrillMetrics.window_frames(w)
	m[&"distance"] = DrillMetrics.path_length(t.positions, w.x - 1, w.y + 1)
	var rec := PackedByteArray()
	rec.resize(t.dive_recover_s.size())
	for i in rec.size():
		rec[i] = 1 if t.dive_recover_s[i] > 0.0 else 0
	var r := window_from(rec, w.x)
	m[&"recover_frames"] = DrillMetrics.window_frames(r)
	return m


static func _wall_run(t: DrillTrace) -> Dictionary:
	var w := window_from(flags_equal(t.wall_states, WallMoves.State.WALL_RUN), 0)
	var m := {}
	if w.x < 0:
		return m
	m[&"entry_speed"] = _at(t.speeds, w.x - 1)
	m[&"run_frames"] = DrillMetrics.window_frames(w)
	m[&"height_gain"] = DrillMetrics.peak_height(heights_of(t.positions), w.x - 1, w.y)
	m[&"exit_speed"] = _at(t.speeds, w.y + 1)
	return m


static func _wall_jump(t: DrillTrace) -> Dictionary:
	var run := window_from(flags_equal(t.wall_states, WallMoves.State.WALL_RUN), 0)
	var m := {}
	if run.x < 0:
		return m
	var a := window_from(flags_equal(t.wall_states, WallMoves.State.AIRBORNE), run.x)
	if a.x < 0:
		return m
	m[&"launch_speed"] = t.speeds[a.x]
	m[&"airtime_frames"] = DrillMetrics.window_frames(a)
	m[&"distance"] = DrillMetrics.path_length(t.positions, a.x, a.y + 1)
	return m


## Wall catch (#669): `catch_window_frames` runs from the leap start through the
## catch resolution, `airtime_frames` are the off-floor frames through the leap
## and `landing_speed` is the speed of the first grounded sample after it.
## Empty until the receiver leapt; a never-caught rep reads the window -1.
static func _wall_catch(t: DrillTrace) -> Dictionary:
	var m := {}
	if t.leap_frame < 0:
		return m
	var air := window_from(flags_airborne(t.on_floor), t.leap_frame)
	if air.x < 0:
		return m
	m[&"catch_window_frames"] = t.caught_frame - t.leap_frame + 1 \
			if t.caught_frame >= t.leap_frame else -1
	m[&"airtime_frames"] = DrillMetrics.window_frames(air)
	m[&"landing_speed"] = _at(t.speeds, air.y + 1)
	return m


static func _tackle(t: DrillTrace) -> Dictionary:
	var m := {}
	if t.contact_frame < 0:
		m[&"frames_to_contact"] = -1
		return m
	m[&"frames_to_contact"] = t.contact_frame
	m[&"closing_speed"] = float(t.contact.get(&"closing_speed", 0.0))
	m[&"contact_angle"] = float(t.contact.get(&"angle_deg", 0.0))
	m[&"hit_tier"] = int(t.contact.get(&"tier", -1))
	m[&"outcome"] = int(t.contact.get(&"outcome", -1))
	m[&"knockback"] = DrillMetrics.path_length(t.positions, t.contact_frame, t.size() - 1)
	return m


static func _pursuit(t: DrillTrace) -> Dictionary:
	var m := {}
	m[&"lead_angle"] = t.lead_angle_deg
	m[&"missed"] = 1 if t.contact_frame < 0 else 0
	m[&"frames_to_intercept"] = t.contact_frame
	# The pursuing defender's path (body 1) through contact, or through the
	# timeout on a miss (#670 cleanup): this metric used to measure the
	# carrier's path.
	m[&"intercept_distance"] = DrillMetrics.path_length(t.other_positions, 0, t.contact_frame) \
			if t.contact_frame >= 0 else DrillMetrics.path_length(t.other_positions)
	return m
