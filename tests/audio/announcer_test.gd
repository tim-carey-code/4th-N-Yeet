# Tests for the announcer callouts (issue #167): the shipped catalog and its
# files, and MatchAnnouncer's event-to-line mapping, cooldowns, queue
# priority and teardown. Real playback is not asserted (not reliable in
# headless CI); a Recorder fake stands in for AudioService's queue API.
extends GdUnitTestSuite

const AnnouncerCatalogScript := preload("res://scripts/audio/announcer_catalog.gd")
const AnnouncerLineScript := preload("res://scripts/audio/announcer_line.gd")
const AudioTuningScript := preload("res://scripts/audio/audio_tuning.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const TUNING_FILE := "user://test_announcer_tuning.tres"
const ANNOUNCER_DIR := "res://assets/audio/announcer/"
const README_FILE := "res://assets/audio/announcer/README.md"
## The issue's budget: total under 1 MB, each line under 2 s.
const MAX_TOTAL_BYTES := 1024 * 1024
const MAX_LINE_SECONDS := 2.0
const REQUIRED := [&"touchdown", &"first_down", &"fourth_down", &"interception",
		&"forced_fumble", &"big_hit", &"wall_catch", &"sack"]


## A SackDetector that calls every carrier a sack, or none.
class FakeSacks:
	extends SackDetector
	var all_sacks := true

	func is_sack(_carrier: Node3D) -> bool:
		return all_sacks


## Stands in for AudioService's announcer queue (the calls MatchAnnouncer
## makes). Logs every call so tests can assert the order.
class Recorder:
	extends RefCounted
	var log: Array[String] = []
	var pending: Array[String] = []
	var max_queued := 3

	func queue_announcer_line(_stream: AudioStream, line_id: StringName = &"") -> bool:
		if pending.size() >= max_queued:
			return false
		pending.append(String(line_id))
		log.append("queue:" + line_id)
		return true

	func get_queued_line_count() -> int:
		return pending.size()

	func clear_announcer_queue(_stop_current: bool = false) -> void:
		log.append("clear")
		pending.clear()

	func is_announcer_playing() -> bool:
		return false


var _catalog: AnnouncerCatalog
var _msec := 0


func before_test() -> void:
	_catalog = load("res://data/audio/announcer_catalog.tres") as AnnouncerCatalog
	_msec = 0


func after_test() -> void:
	DirAccess.remove_absolute(TUNING_FILE)


func test_catalog_is_valid_and_has_every_required_line() -> void:
	assert_array(_catalog.validate()).is_empty()
	for line_id: StringName in REQUIRED:
		assert_object(_catalog.find_line(line_id)).is_not_null()


func test_every_wav_on_disk_is_in_the_catalog_and_listed_in_the_readme() -> void:
	var readme := FileAccess.get_file_as_string(README_FILE)
	var in_catalog := {}
	for line in _catalog.lines:
		in_catalog[line.stream.resource_path.get_file()] = true
		assert_str(readme).contains("`%s`" % line.id)
	for file in DirAccess.get_files_at(ANNOUNCER_DIR):
		if file.get_extension() == "wav":
			assert_bool(in_catalog.has(file)).is_true()


func test_files_fit_the_budget() -> void:
	var total := 0
	for line in _catalog.lines:
		var wav := line.stream as AudioStreamWAV
		assert_object(wav).is_not_null()
		assert_bool(wav.stereo).is_false()
		assert_float(wav.get_length()).is_less(MAX_LINE_SECONDS)
		total += FileAccess.get_file_as_bytes(line.stream.resource_path).size()
	assert_int(total).is_less(MAX_TOTAL_BYTES)


func test_catalog_validate_reports_problems() -> void:
	var catalog := AnnouncerCatalogScript.new()
	var line := AnnouncerLineScript.new()
	line.id = &"x"
	catalog.lines = [line, line, null]
	assert_int(catalog.validate().size()).is_equal(4)


func test_scored_routes_only_touchdowns() -> void:
	var parts := _announcer()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_array(rec.log).is_equal(["queue:touchdown"])
	bus.match_scored.emit(1, MatchScore.Kind.SAFETY, 2, 6, 2)
	bus.match_scored.emit(0, MatchScore.Kind.TRY_RUN, 1, 7, 6)
	bus.match_scored.emit(1, MatchScore.Kind.TRY_PASS, 2, 7, 8)
	assert_array(rec.log).is_equal(["queue:touchdown"])
	parts[0].free()
	bus.free()


func test_downs_route_fourth_down_and_first_down_conversions() -> void:
	var parts := _announcer()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	# A drive's first play is down 1, not a conversion: no line.
	bus.match_downs_changed.emit(0, 1, 25.0, 35.0)
	bus.match_downs_changed.emit(0, 2, 28.0, 35.0)
	assert_array(rec.log).is_empty()
	# Stalled on 4th, same drive: fourth down.
	bus.match_downs_changed.emit(0, 4, 30.0, 35.0)
	assert_array(rec.log).is_equal(["queue:fourth_down"])
	# Converted (or a skipped line), same drive: first down.
	_msec += 6000
	bus.match_downs_changed.emit(0, 1, 36.0, 45.0)
	assert_array(rec.log).is_equal(["queue:fourth_down", "queue:first_down"])
	# A new drive (turnover) is down 1 again, but the other team has it: none.
	_msec += 6000
	bus.match_downs_changed.emit(1, 1, 25.0, 35.0)
	assert_array(rec.log).is_equal(["queue:fourth_down", "queue:first_down"])
	parts[0].free()
	bus.free()


func test_ball_and_tackle_route_their_lines() -> void:
	var parts := _announcer(8)
	var announcer: MatchAnnouncer = parts[0]
	var rec: Recorder = parts[2]
	var ball := Ball.new()
	var tackle := Tackle.new()
	announcer.bind_ball(ball)
	announcer.bind_tackle(tackle)
	ball.intercepted.emit(null)
	ball.wall_caught.emit(null)
	tackle.forced_fumble.emit(null, null, Vector3.ONE)
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	# A wrap tackle is not a big hit: no line.
	tackle.carrier_down.emit(null, Tackle.Outcome.WRAP)
	assert_array(rec.log).is_equal(["queue:interception", "queue:wall_catch",
			"queue:forced_fumble", "queue:big_hit"])
	ball.free()
	tackle.free()
	announcer.free()
	parts[1].free()


func test_a_sack_plays_the_sack_line_instead_of_big_hit() -> void:
	var parts := _announcer(8)
	var announcer: MatchAnnouncer = parts[0]
	var rec: Recorder = parts[2]
	var tackle := Tackle.new()
	var sacks := FakeSacks.new()
	announcer.bind_tackle(tackle)
	announcer.bind_sacks(sacks)
	# A big hit on the QB behind the line: the sack line only.
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	sacks.sacked.emit(null, null, 3.0)
	assert_array(rec.log).is_equal(["queue:sack"])
	# A big hit that is not a sack still gets its own line.
	sacks.all_sacks = false
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	assert_array(rec.log).is_equal(["queue:sack", "queue:big_hit"])
	remove_child(announcer)
	assert_bool(sacks.sacked.is_connected(announcer._on_sacked)).is_false()
	tackle.free()
	sacks.free()
	announcer.free()
	parts[1].free()


func test_cooldown_blocks_a_repeat_but_not_another_line() -> void:
	var parts := _announcer()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 6, 6)
	assert_array(rec.log).is_equal(["queue:touchdown"])
	# Another line never waits for touchdown's cooldown.
	bus.match_downs_changed.emit(0, 1, 25.0, 35.0)
	bus.match_downs_changed.emit(0, 2, 28.0, 35.0)
	bus.match_downs_changed.emit(0, 4, 30.0, 35.0)
	assert_array(rec.log).is_equal(["queue:touchdown", "queue:fourth_down"])
	# After the cooldown the same line plays again.
	_msec += 5001
	bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 6, 6)
	assert_array(rec.log).is_equal(["queue:touchdown", "queue:fourth_down", "queue:touchdown"])
	parts[0].free()
	bus.free()


func test_priority_line_pushes_through_a_full_queue() -> void:
	var parts := _announcer()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	# Three routine lines fill the queue (cooldowns are per line, so three
	# different ids all queue at once).
	bus.match_downs_changed.emit(0, 1, 25.0, 35.0)
	bus.match_downs_changed.emit(0, 4, 30.0, 35.0)
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	tackle_big_hit(parts[0])
	assert_array(rec.log).is_equal(["queue:fourth_down", "queue:touchdown", "queue:big_hit"])
	assert_int(rec.get_queued_line_count()).is_equal(3)
	# Another big moment clears the waiting lines and takes their place.
	_msec += 6000
	bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 6, 6)
	assert_array(rec.log).is_equal(["queue:fourth_down", "queue:touchdown", "queue:big_hit",
			"clear", "queue:touchdown"])
	assert_int(rec.get_queued_line_count()).is_equal(1)
	parts[0].free()
	bus.free()


func test_routine_line_is_dropped_when_the_queue_is_full() -> void:
	var parts := _announcer()
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	bus.match_downs_changed.emit(0, 1, 25.0, 35.0)
	bus.match_downs_changed.emit(0, 4, 30.0, 35.0)
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	tackle_big_hit(parts[0])
	assert_int(rec.get_queued_line_count()).is_equal(3)
	# A repeat big hit after its cooldown still finds no room and is dropped
	# without touching the queue.
	_msec += 6000
	tackle_big_hit(parts[0])
	assert_int(rec.get_queued_line_count()).is_equal(3)
	assert_array(rec.log).is_equal(["queue:fourth_down", "queue:touchdown", "queue:big_hit"])
	parts[0].free()
	bus.free()


func test_teardown_disconnects_everything_and_clears_the_queue() -> void:
	var parts := _announcer()
	var announcer: MatchAnnouncer = parts[0]
	var bus: Node = parts[1]
	var rec: Recorder = parts[2]
	var ball := Ball.new()
	var tackle := Tackle.new()
	announcer.bind_ball(ball)
	announcer.bind_tackle(tackle)
	bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_array(rec.pending).is_equal(["touchdown"])
	remove_child(announcer)
	assert_bool(bus.match_scored.is_connected(announcer._on_scored)).is_false()
	assert_bool(bus.match_downs_changed.is_connected(announcer._on_downs_changed)).is_false()
	assert_bool(ball.intercepted.is_connected(announcer._on_intercepted)).is_false()
	assert_bool(ball.wall_caught.is_connected(announcer._on_wall_caught)).is_false()
	assert_bool(tackle.forced_fumble.is_connected(announcer._on_forced_fumble)).is_false()
	assert_bool(tackle.carrier_down.is_connected(announcer._on_carrier_down)).is_false()
	# The waiting line was dropped with the match.
	assert_array(rec.pending).is_empty()
	assert_array(rec.log).is_equal(["queue:touchdown", "clear"])
	# And nothing reacts anymore.
	bus.match_scored.emit(1, MatchScore.Kind.TOUCHDOWN, 6, 6, 6)
	ball.intercepted.emit(null)
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	assert_array(rec.log).is_equal(["queue:touchdown", "clear"])
	ball.free()
	tackle.free()
	announcer.free()
	bus.free()


## A wrap-free helper: big hits arrive through the Tackle node.
func tackle_big_hit(announcer: MatchAnnouncer) -> void:
	var tackle := Tackle.new()
	announcer.bind_tackle(tackle)
	tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	tackle.free()


## Builds a MatchAnnouncer on its own Events bus with a Recorder queue and a
## frozen clock the test can advance. max_queued is the queue cap, in the
## tuning and in the Recorder. Returns [announcer, bus, recorder].
func _announcer(max_queued := 3) -> Array:
	var tuning := AudioTuningScript.new()
	tuning.callout_cooldown_sec = 5.0
	tuning.max_queued_lines = max_queued
	ResourceSaver.save(tuning, TUNING_FILE)
	var bus := EventsScript.new()
	var rec := Recorder.new()
	rec.max_queued = max_queued
	var announcer := MatchAnnouncer.new()
	announcer.events = bus
	announcer.audio = rec
	announcer.tuning_path = TUNING_FILE
	announcer.now_msec = func() -> int: return _msec
	add_child(announcer)
	return [announcer, bus, rec]


func test_shipped_tuning_has_the_announcer_off() -> void:
	# The announcer is cut for now: the shipped data plays no callouts.
	var tuning := load("res://data/audio/audio_tuning.tres") as AudioTuning
	assert_bool(tuning.announcer_enabled).is_false()
