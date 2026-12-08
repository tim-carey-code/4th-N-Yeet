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

## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## What plays the cues. Null means the AudioService autoload.
var audio: Object = null


func _ready() -> void:
	var bus := _bus()
	bus.match_phase_changed.connect(_on_phase_changed)
	bus.match_scored.connect(_on_scored)


func _exit_tree() -> void:
	var bus := _bus()
	if bus.match_phase_changed.is_connected(_on_phase_changed):
		bus.match_phase_changed.disconnect(_on_phase_changed)
	if bus.match_scored.is_connected(_on_scored):
		bus.match_scored.disconnect(_on_scored)
	_audio().stop_loop(&"crowd_bed")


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
	match phase:
		Phase.PLAY_CALL:
			_audio().start_loop(&"crowd_bed")
		Phase.LIVE:
			if previous == Phase.PRE_SNAP:
				_cue(&"snap")
		Phase.WHISTLE:
			_cue(&"whistle")
		Phase.GAME_END:
			_audio().stop_loop(&"crowd_bed")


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
