class_name MatchCrowd
extends Node
## Crowd reactions for the match's big moments (issue #249): a cheer, gasp or
## boo stinger on the Crowd bus, plus a short swell of the crowd bed. The cue
## list is assets/audio/sfx/README.md.
##
## It only listens: Events (scores and down changes) and, through bind_ball(),
## bind_tackle() and bind_sacks(), the Ball's, Tackle's and SackDetector's own
## signals. It never changes gameplay. Cues and swells go through AudioService
## (or the object passed in `audio`; tests pass a recorder with play_sfx and
## swell_crowd).
##
## Spam guards (audio_tuning.tres): each reaction has a cooldown, and after any
## reaction a short gap drops reactions of equal or lower priority, so a
## touchdown that is also a first down is one cheer. A higher priority moment
## (a touchdown over a big hit) still plays inside the gap.
## Announcer ducking is not handled here: the stingers are on the Crowd bus and
## the swell is on the bed loop, so AudioService's bus duck covers both.

const EventsBus := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/audio/audio_tuning.tres"

const CHEER := &"crowd_cheer"
const ROAR := &"crowd_roar_td"
const GASP := &"crowd_gasp"
const BOO := &"crowd_boo"

enum Swell { NONE, BIG_PLAY, SCORE }

## Extra swell dB from game momentum, set by the match (#378).
var _hype_db := 0.0
## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## What plays the cues. Null means the AudioService autoload.
var audio: Object = null
var tuning_path: String = TUNING_PATH
## Where "now" comes from, in msec. Null means the engine clock; tests pass a fake.
var now_msec: Callable = Callable()
## The human's team, or -1 (no one to boo for).
var human_team := -1

var _tuning: AudioTuning
var _ball: Ball = null
var _tackle: Tackle = null
var _sacks: SackDetector = null
var _last_offense := -1
var _last_down := 0
## Reaction id -> the msec it last played.
var _last_played_msec: Dictionary = {}
var _last_any_msec := -INF
var _last_priority := -1


func _ready() -> void:
	if not now_msec.is_valid():
		now_msec = Callable(Time, "get_ticks_msec")
	_load_tuning()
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
		_react(ROAR, 2, Swell.SCORE)


func _on_downs_changed(offense: int, down: int, _spot_yd: float, _line_to_gain_yd: float) -> void:
	if offense == _last_offense and down == 1 and _last_down > 1:
		# The drive converted: same team, back to 1st.
		_react(CHEER, 0, Swell.NONE)
	_last_offense = offense
	_last_down = down


func _on_wall_caught(_catcher: BallCatcher) -> void:
	_react(CHEER, 1, Swell.BIG_PLAY)


func _on_intercepted(catcher: BallCatcher) -> void:
	# A defender caught it. Against the human's team the crowd boos, otherwise
	# it gasps.
	var against_home := human_team >= 0 and catcher != null and catcher.team != human_team
	_react(BOO if against_home else GASP, 1, Swell.BIG_PLAY)


func _on_forced_fumble(_carrier: Node3D, _tackler: Node3D, _velocity: Vector3) -> void:
	_react(GASP, 1, Swell.BIG_PLAY)


func _on_carrier_down(carrier: Node3D, outcome: int) -> void:
	# A sack that was also a big hit is the sack's reaction only.
	if outcome == Tackle.Outcome.BIG_HIT and not _is_sack(carrier):
		_react(GASP, 0, Swell.NONE)


func _on_sacked(_passer: Node3D, _tackler: Node3D, _loss_yd: float) -> void:
	_react(GASP, 1, Swell.BIG_PLAY)


func _is_sack(carrier: Node3D) -> bool:
	return _sacks != null and is_instance_valid(_sacks) and _sacks.is_sack(carrier)


## Checks the cooldown and the gap, then plays. Returns true when it played.
func _react(cue_id: StringName, priority: int, swell: Swell) -> bool:
	var now := _now_msec()
	var last: float = _last_played_msec.get(cue_id, -INF)
	if now - last < _tuning.crowd_reaction_cooldown_sec * 1000.0:
		return false
	if now - _last_any_msec < _tuning.crowd_reaction_gap_sec * 1000.0 \
			and priority <= _last_priority:
		return false
	if not _audio().play_sfx(cue_id):
		return false
	_last_played_msec[cue_id] = now
	_last_any_msec = now
	_last_priority = priority
	var swell_db := _swell_db(swell)
	if swell_db > 0.0:
		_audio().swell_crowd(swell_db, _tuning.crowd_swell_attack_sec,
				_tuning.crowd_swell_hold_sec, _tuning.crowd_swell_release_sec)
	return true


## Game momentum (#378): extra dB on every swell while the crowd is worked up.
func set_hype_db(db: float) -> void:
	_hype_db = maxf(db, 0.0)


func get_hype_db() -> float:
	return _hype_db


func _swell_db(swell: Swell) -> float:
	match swell:
		Swell.SCORE:
			return maxf(_tuning.crowd_swell_score_db, 0.0) + _hype_db
		Swell.BIG_PLAY:
			return maxf(_tuning.crowd_swell_big_play_db, 0.0) + _hype_db
	return 0.0


func _load_tuning() -> void:
	if ResourceLoader.exists(tuning_path):
		_tuning = load(tuning_path) as AudioTuning
	if _tuning == null:
		push_error("MatchCrowd: missing or invalid tuning at %s, using built-in values" % tuning_path)
		_tuning = AudioTuning.new()


func _bus() -> EventsBus:
	return events if events != null else Events


func _audio() -> Object:
	return audio if audio != null else AudioService


func _now_msec() -> int:
	return now_msec.call()
