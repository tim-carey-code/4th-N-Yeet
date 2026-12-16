class_name MatchAnnouncer
extends Node
## Queues announcer callouts for the match's big moments (issue #167). The
## line list, with each line's moment and priority, is
## assets/audio/announcer/README.md.
##
## It only listens: Events (scores and down changes) and, through bind_ball()
## and bind_tackle(), the Ball's and Tackle's own signals (interceptions, wall
## catches and forced fumbles are not on Events). It never changes gameplay.
## Lines go through AudioService.queue_announcer_line() (or the object passed
## in `audio`; tests pass a recorder).
##
## Spam guards: a per-line cooldown (audio_tuning.tres callout_cooldown_sec)
## blocks repeats of the same line, different lines never block each other,
## and the queue cap (max_queued_lines) keeps lines from piling up. When the
## queue is full a priority-1 line pushes through by clearing the waiting
## lines (the one playing is never cut); a priority-0 line is dropped.
##
## Sacks (#180) come from the match's SackDetector (#226) through
## bind_sacks(). A sack that was also a big hit gets the sack line only.

const EventsBus := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/audio/audio_tuning.tres"
const CATALOG_PATH := "res://data/audio/announcer_catalog.tres"

## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## What queues the lines. Null means the AudioService autoload.
var audio: Object = null
var tuning_path: String = TUNING_PATH
var catalog_path: String = CATALOG_PATH
## Where "now" comes from, in msec, for the cooldowns. Null means the engine
## clock; tests pass a fake.
var now_msec: Callable = Callable()

var _tuning: AudioTuning
var _catalog: AnnouncerCatalog
var _ball: Ball = null
var _tackle: Tackle = null
var _sacks: SackDetector = null
## The last down and distance call, to hear a first down (a drive's first play
## is not a conversion) and a fourth down. Offense -1 means "no call yet".
var _last_offense := -1
var _last_down := 0
## Line id -> the msec it last played.
var _last_played_msec: Dictionary = {}


func _ready() -> void:
	if not now_msec.is_valid():
		now_msec = Callable(Time, "get_ticks_msec")
	_load_tuning()
	_load_catalog()
	var bus := _bus()
	bus.match_scored.connect(_on_scored)
	bus.match_downs_changed.connect(_on_downs_changed)


func _exit_tree() -> void:
	var bus := _bus()
	if bus.match_scored.is_connected(_on_scored):
		bus.match_scored.disconnect(_on_scored)
	if bus.match_downs_changed.is_connected(_on_downs_changed):
		bus.match_downs_changed.disconnect(_on_downs_changed)
	if _ball != null:
		if _ball.intercepted.is_connected(_on_intercepted):
			_ball.intercepted.disconnect(_on_intercepted)
		if _ball.wall_caught.is_connected(_on_wall_caught):
			_ball.wall_caught.disconnect(_on_wall_caught)
	if _tackle != null:
		if _tackle.forced_fumble.is_connected(_on_forced_fumble):
			_tackle.forced_fumble.disconnect(_on_forced_fumble)
		if _tackle.carrier_down.is_connected(_on_carrier_down):
			_tackle.carrier_down.disconnect(_on_carrier_down)
	if _sacks != null and is_instance_valid(_sacks) and _sacks.sacked.is_connected(_on_sacked):
		_sacks.sacked.disconnect(_on_sacked)
	# Waiting callouts would otherwise leak into whatever runs after the match;
	# the line that is playing finishes, it is at most a couple of seconds.
	_audio().clear_announcer_queue()


func bind_ball(ball: Ball) -> void:
	_ball = ball
	ball.intercepted.connect(_on_intercepted)
	ball.wall_caught.connect(_on_wall_caught)


func bind_tackle(tackle: Tackle) -> void:
	_tackle = tackle
	tackle.forced_fumble.connect(_on_forced_fumble)
	tackle.carrier_down.connect(_on_carrier_down)


func bind_sacks(sacks: SackDetector) -> void:
	_sacks = sacks
	sacks.sacked.connect(_on_sacked)


func _on_scored(_team: int, kind: int, _points: int, _score_0: int, _score_1: int) -> void:
	if kind == MatchScore.Kind.TOUCHDOWN:
		_callout(&"touchdown")


func _on_downs_changed(offense: int, down: int, _spot_yd: float, _line_to_gain_yd: float) -> void:
	var same_drive := offense == _last_offense
	if same_drive and down == 1 and _last_down > 1:
		# The drive converted: same team, back to 1st.
		_callout(&"first_down")
	elif same_drive and down == 4 and _last_down != 4:
		# The drive stalled on 4th (a new drive also shows down 1, not 4).
		_callout(&"fourth_down")
	_last_offense = offense
	_last_down = down


func _on_intercepted(_catcher: BallCatcher) -> void:
	_callout(&"interception")


func _on_wall_caught(_catcher: BallCatcher) -> void:
	_callout(&"wall_catch")


func _on_forced_fumble(_carrier: Node3D, _tackler: Node3D, _velocity: Vector3) -> void:
	_callout(&"forced_fumble")


func _on_carrier_down(carrier: Node3D, outcome: int) -> void:
	if outcome == Tackle.Outcome.BIG_HIT and not _is_sack(carrier):
		_callout(&"big_hit")


func _on_sacked(_passer: Node3D, _tackler: Node3D, _loss_yd: float) -> void:
	_callout(&"sack")


func _is_sack(carrier: Node3D) -> bool:
	return _sacks != null and is_instance_valid(_sacks) and _sacks.is_sack(carrier)


## Checks the cooldown and queue room, then queues. Returns true when queued.
func _callout(line_id: StringName) -> bool:
	if not _tuning.announcer_enabled:
		return false
	var line := _catalog.find_line(line_id)
	if line == null or line.stream == null:
		push_warning("MatchAnnouncer: no announcer line for %s" % line_id)
		return false
	var last: float = _last_played_msec.get(line_id, -INF)
	if _now_msec() - last < _tuning.callout_cooldown_sec * 1000.0:
		return false
	var audio := _audio()
	if audio.get_queued_line_count() >= _tuning.max_queued_lines:
		if line.priority < 1:
			return false
		# A big moment pushes through: drop the waiting lines, keep the one
		# that is playing.
		audio.clear_announcer_queue()
	if not audio.queue_announcer_line(line.stream, line_id):
		return false
	_last_played_msec[line_id] = _now_msec()
	return true


func _load_tuning() -> void:
	if ResourceLoader.exists(tuning_path):
		_tuning = load(tuning_path) as AudioTuning
	if _tuning == null:
		push_error("MatchAnnouncer: missing or invalid tuning at %s, using built-in values" % tuning_path)
		_tuning = AudioTuning.new()


func _load_catalog() -> void:
	if ResourceLoader.exists(catalog_path):
		_catalog = load(catalog_path) as AnnouncerCatalog
	if _catalog == null:
		push_error("MatchAnnouncer: missing or invalid announcer catalog at %s, no callouts" % catalog_path)
		_catalog = AnnouncerCatalog.new()
	for problem in _catalog.validate():
		push_error("MatchAnnouncer: announcer catalog %s: %s" % [catalog_path, problem])


func _bus() -> EventsBus:
	return events if events != null else Events


func _audio() -> Object:
	return audio if audio != null else AudioService


func _now_msec() -> int:
	return now_msec.call()
