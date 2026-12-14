# Checks for the footstep and impact events as data (issue #550): the table is valid,
# its cues and particles exist, events fire once per phase crossing (and never in the
# air, standing, down or with no time passing), PlayerVisual fires landings and wall
# touches, MatchSfx plays the cues, and TurfDust shows the bursts.
class_name AnimEventTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const TABLE := preload("res://data/players/anim_event_table.tres")
const CATALOG := preload("res://data/audio/sfx_catalog.tres")
const EventsScript := preload("res://scripts/autoload/events.gd")

const DT := 1.0 / 60.0
const LOOP_S := 1.0


class Recorder:
	extends RefCounted
	var log: Array[String] = []

	func play_sfx(cue_id: StringName) -> bool:
		log.append(String(cue_id))
		return true

	func start_loop(_cue_id: StringName) -> bool:
		return true

	func stop_loop(_cue_id: StringName) -> void:
		pass


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	return body


## Runs the clock for `seconds` at a steady state and counts the events it fired.
func _run(clock: AnimEventClock, seconds: float, speed: float, time_scale := 1.0,
		grounded := true, down := false) -> int:
	var count := 0
	for i in int(round(seconds / DT)):
		count += clock.step(DT, LOOP_S, time_scale, speed, grounded, down).size()
	return count


func test_shipped_table_is_valid() -> void:
	assert_array(TABLE.validate()).is_empty()


func test_every_cue_and_particle_the_table_names_exists() -> void:
	for e in TABLE.events:
		if e.cue_id != &"":
			assert_object(CATALOG.find_cue(e.cue_id)).is_not_null()
		if e.particle_id != &"":
			assert_object(TABLE.find_particle(e.particle_id)).is_not_null()


func test_first_set_covers_footsteps_landings_and_wall_touches() -> void:
	assert_int(TABLE.events_for(&"Jog").size()).is_greater(0)
	assert_int(TABLE.events_for(&"Sprint").size()).is_greater(0)
	assert_int(TABLE.events_for(AnimEventTable.LAND).size()).is_equal(1)
	assert_int(TABLE.events_for(AnimEventTable.WALL_TOUCH).size()).is_equal(1)
	# Footsteps bring turf dust.
	for e in TABLE.events_for(&"Jog"):
		assert_str(String(e.particle_id)).is_not_empty()


func test_validate_flags_bad_rows() -> void:
	var table := AnimEventTable.new()
	var e := AnimEvent.new()
	table.events = [e]
	assert_int(table.validate().size()).is_greater(0)
	e.clip = &"Jog"
	e.particle_id = &"nope"
	assert_array(table.validate()).contains(["event on Jog names unknown particle nope"])


func test_crossed_fires_a_row_once_per_pass_of_its_phase() -> void:
	var table := AnimEventTable.new()
	var e := AnimEvent.new()
	e.clip = &"Jog"
	e.phase = 0.5
	e.cue_id = &"footstep_turf"
	table.events = [e]
	assert_int(table.crossed(&"Jog", 0.4, 0.05).size()).is_equal(0)
	assert_int(table.crossed(&"Jog", 0.4, 0.2).size()).is_equal(1)
	# Landing exactly on the phase counts once, and the next step from it does not.
	assert_int(table.crossed(&"Jog", 0.4, 0.1).size()).is_equal(1)
	assert_int(table.crossed(&"Jog", 0.5, 0.2).size()).is_equal(0)
	# A phase of 0 fires on the wrap.
	e.phase = 0.0
	assert_int(table.crossed(&"Jog", 0.95, 0.1).size()).is_equal(1)
	assert_int(table.crossed(&"Sprint", 0.4, 0.2).size()).is_equal(0)


func test_each_row_fires_once_per_loop_at_steady_speed() -> void:
	var clock := AnimEventClock.new(TABLE)
	var rows := TABLE.events_for(&"Jog").size()
	# Three whole loops of the jog clip: every row three times, none doubled.
	assert_int(_run(clock, 3.0, 4.0)).is_equal(rows * 3)


func test_faster_time_scale_steps_faster() -> void:
	var slow := AnimEventClock.new(TABLE)
	var fast := AnimEventClock.new(TABLE)
	var n_slow := _run(slow, 2.0, 4.0, 1.0)
	var n_fast := _run(fast, 2.0, 4.0, 1.5)
	assert_int(n_fast).is_greater(n_slow)


func test_sprint_speed_uses_the_sprint_rows() -> void:
	var clock := AnimEventClock.new(TABLE)
	assert_str(String(clock.clip_for_speed(TABLE.sprint_clip_speed_mps - 0.1))).is_equal("Jog")
	assert_str(String(clock.clip_for_speed(TABLE.sprint_clip_speed_mps))).is_equal("Sprint")
	assert_str(String(clock.clip_for_speed(0.0))).is_equal("")


func test_nothing_fires_airborne_down_standing_or_paused() -> void:
	var clock := AnimEventClock.new(TABLE)
	assert_int(_run(clock, 2.0, 6.0, 1.0, false)).is_equal(0)
	assert_int(_run(clock, 2.0, 6.0, 0.0, false)).is_equal(0)
	assert_int(_run(clock, 2.0, 6.0, 1.0, true, true)).is_equal(0)
	assert_int(_run(clock, 2.0, 0.2)).is_equal(0)
	# A paused game gives no time: the phase does not move either.
	var before := clock.phase
	assert_int(clock.step(0.0, LOOP_S, 1.0, 6.0, true, false).size()).is_equal(0)
	assert_float(clock.phase).is_equal(before)
	# And it fires again as soon as it runs.
	assert_int(_run(clock, 1.0, 6.0)).is_greater(0)


func test_phase_holds_in_the_air_and_resumes() -> void:
	var clock := AnimEventClock.new(TABLE)
	_run(clock, 0.33, 6.0)
	var held := clock.phase
	_run(clock, 1.0, 6.0, 0.0, false)
	assert_float(clock.phase).is_equal(held)


func test_visual_fires_landing_once_on_touchdown() -> void:
	var body := _player()
	var visual := body.get_node("Visual") as PlayerVisual
	var seen: Array[StringName] = []
	visual.anim_event.connect(func(e: AnimEvent, _p: Vector3, _s: float) -> void: seen.append(e.clip))
	visual._step_anim_events(DT, true, false)
	visual._step_anim_events(DT, true, false)
	assert_array(seen).is_empty()
	visual._step_anim_events(DT, false, false)
	visual._step_anim_events(DT, false, false)
	assert_array(seen).is_equal([AnimEventTable.LAND])


func test_visual_fires_wall_touch_on_wall_run_and_wall_catch() -> void:
	var body := _player()
	var visual := body.get_node("Visual") as PlayerVisual
	var seen: Array[StringName] = []
	visual.anim_event.connect(func(e: AnimEvent, _p: Vector3, _s: float) -> void: seen.append(e.clip))
	body.wall_run_started.emit(Vector3.RIGHT)
	body.wall_catch_started.emit(Vector3.LEFT)
	assert_array(seen).is_equal([AnimEventTable.WALL_TOUCH, AnimEventTable.WALL_TOUCH])


func test_visual_fires_footsteps_while_running_and_none_standing() -> void:
	var body := _player()
	var visual := body.get_node("Visual") as PlayerVisual
	var steps := [0]
	visual.anim_event.connect(func(e: AnimEvent, _p: Vector3, _s: float) -> void:
		if e.clip == &"Jog" or e.clip == &"Sprint":
			steps[0] += 1)
	visual.apply(0.0, false, false)
	for i in 120:
		visual._step_anim_events(DT, false, false)
	assert_int(steps[0]).is_equal(0)
	body.movement.velocity = Vector3(0.0, 0.0, 4.0)
	assert_float(body.get_speed()).is_greater(1.0)
	visual.apply(body.get_speed(), false, false)
	for i in 120:
		visual._step_anim_events(DT, false, false)
	assert_int(steps[0]).is_greater(0)
	# Burst dust at the feet for them.
	assert_int(visual.turf_dust.emitter_count()).is_greater(0)


func test_match_sfx_plays_the_cue_of_each_event_with_a_cooldown() -> void:
	var rec := Recorder.new()
	var sfx := MatchSfx.new()
	sfx.events = EventsScript.new()
	sfx.audio = rec
	add_child(sfx)
	var now := [0.0]
	sfx.cooldown_clock = func() -> float: return now[0]
	var body := _player()
	sfx.bind_visual(body.get_node("Visual") as PlayerVisual)
	var step := TABLE.events_for(&"Jog")[0]
	var land := TABLE.events_for(AnimEventTable.LAND)[0]
	var visual := body.get_node("Visual") as PlayerVisual
	visual.anim_event.emit(step, Vector3.ZERO, 4.0)
	visual.anim_event.emit(step, Vector3.ZERO, 4.0)
	now[0] += sfx.tuning.footstep_cooldown_sec + 0.01
	visual.anim_event.emit(step, Vector3.ZERO, 4.0)
	visual.anim_event.emit(land, Vector3.ZERO, 4.0)
	assert_array(rec.log).is_equal(["footstep_turf", "footstep_turf", "land_turf"])
	sfx.events.free()
	sfx.free()


func test_turf_dust_makes_one_emitter_per_particle() -> void:
	var dust := auto_free(TurfDust.new()) as TurfDust
	add_child(dust)
	var def := TABLE.find_particle(&"turf_dust")
	dust.burst(def, Vector3(1.0, 0.0, 2.0))
	dust.burst(def, Vector3(3.0, 0.0, 2.0))
	assert_int(dust.emitter_count()).is_equal(1)
	var em := dust.emitter(&"turf_dust")
	assert_int(em.amount).is_equal(def.amount)
	assert_vector(em.global_position).is_equal(Vector3(3.0, 0.0, 2.0))
	dust.burst(null, Vector3.ZERO)
	assert_int(dust.emitter_count()).is_equal(1)


func test_the_human_runners_steps_are_not_eaten_by_ai_runners() -> void:
	var rec := Recorder.new()
	var sfx := MatchSfx.new()
	sfx.events = EventsScript.new()
	sfx.audio = rec
	add_child(sfx)
	var now := [0.0]
	sfx.cooldown_clock = func() -> float: return now[0]
	var human := _player()
	human.human_controlled = true
	var ai := _player()
	var ai_two := _player()
	var human_visual := human.get_node("Visual") as PlayerVisual
	for v: PlayerVisual in [human_visual, ai.get_node("Visual"), ai_two.get_node("Visual")]:
		sfx.bind_visual(v)
	var step := TABLE.events_for(&"Jog")[0]
	# Two AI runners step at once: one cue. The human's step in the same instant still plays.
	(ai.get_node("Visual") as PlayerVisual).anim_event.emit(step, Vector3.ZERO, 4.0)
	(ai_two.get_node("Visual") as PlayerVisual).anim_event.emit(step, Vector3.ZERO, 4.0)
	human_visual.anim_event.emit(step, Vector3.ZERO, 4.0)
	assert_array(rec.log).is_equal(["footstep_turf", "footstep_turf"])
	# The human's own steps are still spaced by the cooldown.
	human_visual.anim_event.emit(step, Vector3.ZERO, 4.0)
	assert_int(rec.log.size()).is_equal(2)
	sfx.events.free()
	sfx.free()


func test_shipped_markers_cover_existing_clips_and_validate() -> void:
	assert_array(TABLE.validate()).is_empty()
	for clip_name: StringName in [&"juke_left", &"juke_right", &"spin_move", &"catch_hands"]:
		assert_int(TABLE.markers_for(clip_name).size()).is_greater(0)
	assert_float(TABLE.first_marker_phase(&"juke_left", AnimMarker.Kind.MOMENTUM_END)).is_greater(0.0)
	assert_float(TABLE.first_marker_phase(&"catch_hands", AnimMarker.Kind.CONTACT)).is_greater(0.0)
	assert_float(TABLE.first_marker_phase(&"unknown_clip", AnimMarker.Kind.CANCEL)).is_equal(-1.0)
	assert_bool(TABLE.has_active_marker(&"juke_left", AnimMarker.Kind.UNTOUCHABLE, 0.25)).is_true()
	assert_bool(TABLE.has_active_marker(&"juke_left", AnimMarker.Kind.UNTOUCHABLE, 0.05)).is_false()
	assert_bool(TABLE.has_active_marker(&"juke_left", AnimMarker.Kind.UNTOUCHABLE, 0.45)).is_false()


func test_marker_window_and_crossing_boundaries() -> void:
	var table := AnimEventTable.new()
	var win := AnimMarker.new()
	win.clip = &"juke_left"
	win.kind = AnimMarker.Kind.UNTOUCHABLE
	win.phase = 0.2
	win.end_phase = 0.5
	var pt := AnimMarker.new()
	pt.clip = &"juke_left"
	pt.kind = AnimMarker.Kind.CONTACT
	pt.phase = 0.6
	var zero_pt := AnimMarker.new()
	zero_pt.clip = &"juke_left"
	zero_pt.kind = AnimMarker.Kind.MOMENTUM_END
	zero_pt.phase = 0.0
	table.markers = [win, pt, zero_pt]

	# Half-open window [phase, end_phase): phase inclusive, end_phase exclusive.
	assert_bool(win.is_window()).is_true()
	assert_bool(win.is_active_at(0.19)).is_false()
	assert_bool(win.is_active_at(0.2)).is_true()
	assert_bool(win.is_active_at(0.49)).is_true()
	assert_bool(win.is_active_at(0.5)).is_false()

	# Point markers are not windows.
	assert_bool(pt.is_window()).is_false()
	assert_bool(pt.is_active_at(0.6)).is_false()

	# crossed_markers uses (from_phase, to_phase]: fires once at exact to_phase == phase.
	assert_array(table.crossed_markers(&"juke_left", 0.5, 0.59)).is_empty()
	assert_array(table.crossed_markers(&"juke_left", 0.5, 0.6)).is_equal([pt])
	assert_array(table.crossed_markers(&"juke_left", 0.6, 0.8)).is_empty()
	assert_array(table.crossed_markers(&"juke_left", 0.6, 0.6)).is_empty()
	assert_array(table.crossed_markers(&"juke_left", 0.7, 0.5)).is_empty()
	assert_array(table.crossed_markers(&"juke_left", -0.01, 0.0)).is_equal([zero_pt])
	assert_str(String(AnimMarker.kind_name(AnimMarker.Kind.CANCEL))).is_equal("cancel")


func test_validate_flags_bad_markers() -> void:
	var table := AnimEventTable.new()
	table.markers = [null]
	assert_array(table.validate()).contains(["empty marker slot"])

	var m := AnimMarker.new()
	table.markers = [m]
	assert_array(table.validate()).contains(["marker without clip"])

	m.clip = &"spin_move"
	m.phase = 0.6
	m.end_phase = 0.3
	assert_array(table.validate()).contains(["marker on spin_move has end_phase before phase"])

	m.phase = -0.1
	m.end_phase = 1.2
	var problems := table.validate()
	assert_array(problems).contains(["marker on spin_move has out-of-range phase"])
	assert_array(problems).contains(["marker on spin_move has out-of-range end_phase"])
