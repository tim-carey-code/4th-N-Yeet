# Tests for the crowd reactions (issue #249): the shipped cues are on the Crowd
# bus, and MatchCrowd's event-to-reaction mapping, cooldowns, priority gap and
# teardown. A Recorder fake stands in for AudioService (real playback is not
# reliable in headless CI); the swell and its ducking are tested against the
# real AudioService in tests/autoload/audio_service_test.gd.
extends GdUnitTestSuite

const AudioTuningScript := preload("res://scripts/audio/audio_tuning.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_FILE := "user://test_crowd_tuning.tres"
const REACTIONS := [&"crowd_cheer", &"crowd_roar_td", &"crowd_gasp", &"crowd_boo"]


## A SackDetector that calls every carrier a sack.
class FakeSacks:
	extends SackDetector

	func is_sack(_carrier: Node3D) -> bool:
		return true


class Recorder:
	extends RefCounted
	var log: Array[String] = []

	func play_sfx(cue_id: StringName) -> bool:
		log.append(String(cue_id))
		return true

	func swell_crowd(db: float, _attack: float, _hold: float, _release: float) -> void:
		log.append("swell:%.1f" % db)


var _msec := 0


func before_test() -> void:
	_msec = 0


func after_test() -> void:
	DirAccess.remove_absolute(TUNING_FILE)


func test_reaction_cues_are_on_the_crowd_bus() -> void:
	var catalog := load("res://data/audio/sfx_catalog.tres") as SfxCatalog
	assert_array(catalog.validate()).is_empty()
	for cue_id: StringName in REACTIONS:
		var cue := catalog.find_cue(cue_id)
		assert_object(cue).is_not_null()
		assert_str(cue.bus).is_equal("Crowd")
		assert_bool(cue.loop).is_false()


func test_touchdown_cheers_and_swells_but_other_scores_do_not() -> void:
	var parts := _crowd()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	bus.match_scored.emit(1, MatchScore.Kind.SAFETY, 2, 6, 2)
	bus.match_scored.emit(0, MatchScore.Kind.TRY_RUN, 1, 7, 6)
	assert_array(rec.log).is_empty()
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_array(rec.log).is_equal(["crowd_roar_td", "swell:4.0"])
	_free(parts)


func test_game_momentum_adds_hype_db_to_the_swells() -> void:
	var parts := _crowd()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	(parts[0] as MatchCrowd).set_hype_db(3.0)
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_array(rec.log).is_equal(["crowd_roar_td", "swell:7.0"])
	(parts[0] as MatchCrowd).set_hype_db(-2.0)
	assert_float((parts[0] as MatchCrowd).get_hype_db()).is_equal(0.0)
	_free(parts)


func test_first_down_cheers_without_a_swell_and_new_drives_do_not() -> void:
	var parts := _crowd()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	bus.match_downs_changed.emit(0, 1, 25.0, 35.0)
	bus.match_downs_changed.emit(0, 2, 28.0, 35.0)
	assert_array(rec.log).is_empty()
	bus.match_downs_changed.emit(0, 1, 40.0, 50.0)
	assert_array(rec.log).is_equal(["crowd_cheer"])
	_free(parts)


func test_ball_and_tackle_moments_pick_the_right_reaction() -> void:
	var parts := _crowd()
	var crowd: MatchCrowd = parts[0]
	var rec: Recorder = parts[2]
	var ball := Ball.new()
	var tackle := Tackle.new()
	crowd.bind_ball(ball)
	crowd.bind_tackle(tackle)
	ball.wall_caught.emit(null)
	assert_array(rec.log).is_equal(["crowd_cheer", "swell:2.5"])
	_advance(10.0)
	rec.log.clear()
	ball.intercepted.emit(null)
	assert_array(rec.log).is_equal(["crowd_gasp", "swell:2.5"])
	_advance(10.0)
	rec.log.clear()
	tackle.forced_fumble.emit(null, null, Vector3.ZERO)
	assert_array(rec.log).is_equal(["crowd_gasp", "swell:2.5"])
	_advance(10.0)
	rec.log.clear()
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	assert_array(rec.log).is_equal(["crowd_gasp"])
	_advance(10.0)
	rec.log.clear()
	tackle.carrier_down.emit(null, Tackle.Outcome.WRAP)
	assert_array(rec.log).is_empty()
	ball.free()
	tackle.free()
	_free(parts)


func test_interception_boos_only_against_the_human_team() -> void:
	var parts := _crowd()
	var crowd: MatchCrowd = parts[0]
	var rec: Recorder = parts[2]
	var ball := Ball.new()
	crowd.bind_ball(ball)
	crowd.human_team = 0
	var defender := BallCatcher.new()
	defender.team = 1
	ball.intercepted.emit(defender)
	assert_array(rec.log).is_equal(["crowd_boo", "swell:2.5"])
	_advance(10.0)
	rec.log.clear()
	defender.team = 0
	ball.intercepted.emit(defender)
	assert_array(rec.log).is_equal(["crowd_gasp", "swell:2.5"])
	defender.free()
	ball.free()
	_free(parts)


func test_a_sack_gasps_and_a_sack_that_was_a_big_hit_gasps_once() -> void:
	var parts := _crowd()
	var crowd: MatchCrowd = parts[0]
	var rec: Recorder = parts[2]
	var tackle := Tackle.new()
	var sacks := FakeSacks.new()
	crowd.bind_tackle(tackle)
	crowd.bind_sacks(sacks)
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	assert_array(rec.log).is_empty()
	sacks.sacked.emit(null, null, 5.0)
	assert_array(rec.log).is_equal(["crowd_gasp", "swell:2.5"])
	tackle.free()
	sacks.free()
	_free(parts)


func test_a_repeat_inside_the_cooldown_is_dropped_then_plays_again() -> void:
	var parts := _crowd()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	_advance(3.9)
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 12, 0)
	assert_array(rec.log).is_equal(["crowd_roar_td", "swell:4.0"])
	_advance(0.2)
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 12, 0)
	assert_array(rec.log).is_equal(["crowd_roar_td", "swell:4.0", "crowd_roar_td", "swell:4.0"])
	_free(parts)


func test_gap_drops_equal_or_lower_priority_but_a_bigger_moment_plays() -> void:
	var parts := _crowd()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	var tackle := Tackle.new()
	parts[0].bind_tackle(tackle)
	# A big hit (0) right after a touchdown (2) is one moment: dropped.
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	_advance(0.5)
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	assert_array(rec.log).is_equal(["crowd_roar_td", "swell:4.0"])
	# After the gap the same hit plays.
	_advance(1.1)
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	assert_array(rec.log).is_equal(["crowd_roar_td", "swell:4.0", "crowd_gasp"])
	# A bigger moment inside the gap plays (touchdown over the hit).
	_advance(10.0)
	rec.log.clear()
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	_advance(0.5)
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_array(rec.log).is_equal(["crowd_gasp", "crowd_roar_td", "swell:4.0"])
	tackle.free()
	_free(parts)


func test_exit_tree_disconnects_everything() -> void:
	var parts := _crowd()
	var crowd: MatchCrowd = parts[0]
	var bus: Node = parts[1]
	var ball := Ball.new()
	crowd.bind_ball(ball)
	remove_child(crowd)
	assert_bool(bus.match_scored.is_connected(crowd._on_scored)).is_false()
	assert_bool(bus.match_downs_changed.is_connected(crowd._on_downs_changed)).is_false()
	assert_bool(ball.intercepted.is_connected(crowd._on_intercepted)).is_false()
	ball.free()
	crowd.free()
	bus.free()


func _advance(seconds: float) -> void:
	_msec += int(seconds * 1000.0)


## [MatchCrowd, Events, Recorder]; cooldown 4 s, gap 1.5 s, swells 4 / 2.5 dB.
func _crowd() -> Array:
	var tuning := AudioTuningScript.new()
	tuning.crowd_reaction_cooldown_sec = 4.0
	tuning.crowd_reaction_gap_sec = 1.5
	tuning.crowd_swell_score_db = 4.0
	tuning.crowd_swell_big_play_db = 2.5
	ResourceSaver.save(tuning, TUNING_FILE)
	var bus := EventsScript.new()
	var rec := Recorder.new()
	var crowd := MatchCrowd.new()
	crowd.events = bus
	crowd.audio = rec
	crowd.tuning_path = TUNING_FILE
	crowd.now_msec = func() -> int: return _msec
	add_child(crowd)
	return [crowd, bus, rec]


func _free(parts: Array) -> void:
	parts[0].free()
	parts[1].free()
