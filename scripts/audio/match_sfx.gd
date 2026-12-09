class_name MatchSfx
extends Node
## Plays the match's sound effects (issue #131). The cue list, with each cue's
## event, bus and source, is assets/audio/sfx/README.md.
##
## It only listens: Events (phase changes and scores) and, through bind_ball()
## and bind_tackle(), the Ball's and Tackle's own signals (throws and catches
## are not on Events). It never changes gameplay. Sounds go through AudioService
## (or the one passed in `audio`; tests pass a recorder with play_sfx,
## start_loop and stop_loop).

const EventsBus := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const HUD_TUNING := preload("res://data/ui/hud_tuning.tres")

## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## What plays the cues. Null means the AudioService autoload.
var audio: Object = null
## The match clock is read only.
var clock: MatchClock = null
var _phase: int = Phase.NONE
var _last_play_clock_second := -1


func _ready() -> void:
	var bus := _bus()
	bus.match_phase_changed.connect(_on_phase_changed)
	bus.match_scored.connect(_on_scored)
	bus.yeet_meter_activated.connect(_on_yeet_activated)


func _exit_tree() -> void:
	var bus := _bus()
	if bus.match_phase_changed.is_connected(_on_phase_changed):
		bus.match_phase_changed.disconnect(_on_phase_changed)
	if bus.match_scored.is_connected(_on_scored):
		bus.match_scored.disconnect(_on_scored)
	if bus.yeet_meter_activated.is_connected(_on_yeet_activated):
		bus.yeet_meter_activated.disconnect(_on_yeet_activated)
	_audio().stop_loop(&"crowd_bed")


func _process(_delta: float) -> void:
	if clock == null or (_phase != Phase.PLAY_CALL and _phase != Phase.PRE_SNAP):
		return
	var second := ceili(clock.get_play_clock_sec())
	if second == _last_play_clock_second:
		return
	_last_play_clock_second = second
	if second > 0 and second <= HUD_TUNING.play_clock_warning_sec:
		_cue(&"play_clock_tick")


func bind_ball(ball: Ball) -> void:
	ball.thrown.connect(func(_receiver: BallCatcher, _is_lob: bool) -> void: _cue(&"throw"))
	ball.thrown_away.connect(func(_landing: Vector3) -> void: _cue(&"throw"))
	ball.caught.connect(func(_catcher: BallCatcher) -> void: _cue(&"catch"))
	# No wall_caught line: a wall catch emits it together with `caught`, so
	# `caught` alone gives the one catch sound.
	ball.intercepted.connect(func(_catcher: BallCatcher) -> void: _cue(&"catch"))
	ball.lateral_caught.connect(func(_catcher: BallCatcher) -> void: _cue(&"catch"))


func bind_tackle(tackle: Tackle) -> void:
	tackle.carrier_down.connect(_on_carrier_down)
	tackle.wall_pinned.connect(func(_carrier: Node3D, _defender: Node3D) -> void: _cue(&"wall_hit"))


func _on_phase_changed(phase: int, previous: int, _is_try: bool) -> void:
	_phase = phase
	match phase:
		Phase.PLAY_CALL:
			_last_play_clock_second = -1
			_audio().start_loop(&"crowd_bed")
		Phase.LIVE:
			if previous == Phase.PRE_SNAP:
				_cue(&"snap")
		Phase.WHISTLE:
			_cue(&"whistle")
		Phase.GAME_END:
			_audio().stop_loop(&"crowd_bed")


func _on_yeet_activated(_team: int) -> void:
	_cue(&"yeet_cash_in")


func _on_scored(_team: int, _kind: int, _points: int, _score_0: int, _score_1: int) -> void:
	_cue(&"score_sting")


func _on_carrier_down(_carrier: Node3D, outcome: int) -> void:
	_cue(&"big_hit" if outcome == Tackle.Outcome.BIG_HIT else &"tackle")


func _cue(cue_id: StringName) -> void:
	_audio().play_sfx(cue_id)


func _bus() -> EventsBus:
	return events if events != null else Events


func _audio() -> Object:
	return audio if audio != null else AudioService
