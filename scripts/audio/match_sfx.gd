class_name MatchSfx
extends Node
## Plays the match's sound effects (issue #131). The cue list, with each cue's
## event, bus and source, is assets/audio/sfx/README.md.
##
## It only listens: Events (phase changes and scores) and, through bind_ball(),
## bind_tackle(), bind_blocking() and bind_player(), the Ball's, Tackle's,
## Blocking's and each player's own signals (throws, catches, fumbles and
## moves are not on Events; #247). It never changes gameplay. Sounds go through AudioService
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
## Cooldowns for the cues that can fire in bursts (#247).
var tuning: AudioTuning = preload("res://data/audio/audio_tuning.tres")
## Seconds now, for the cooldowns. Tests swap it for a fake clock.
var cooldown_clock: Callable = func() -> float: return Time.get_ticks_msec() / 1000.0
var _phase: int = Phase.NONE
var _last_play_clock_second := -1

var _next_ok_s := {}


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
	# Tackle.forced_fumble makes the match call ball.fumble(), so `fumbled` alone
	# gives the one fumble sound. A throw-away emits thrown_away and incomplete:
	# the throw, then a soft thud.
	ball.fumbled.connect(func() -> void: _cue(&"fumble"))
	ball.incomplete.connect(func() -> void: _cue(&"incomplete"))
	ball.lateraled.connect(func(_from: BallCatcher, _to: BallCatcher) -> void: _cue(&"lateral"))


func bind_tackle(tackle: Tackle) -> void:
	tackle.carrier_down.connect(_on_carrier_down)
	tackle.wall_pinned.connect(func(_carrier: Node3D, _defender: Node3D) -> void: _cue(&"wall_hit"))
	tackle.move_beat_tackle.connect(func(_carrier: Node3D, _tackler: Node3D, _move: int) -> void:
		_cue_limited(&"move_beat", tuning.move_cue_cooldown_sec))


## Block contact (#247): one soft pop, however many blocks start at once.
func bind_blocking(blocking: Blocking) -> void:
	blocking.block_engaged.connect(func(_blocker: PlayerController, _defender: PlayerController,
			_hold_s: float) -> void: _cue_limited(&"block_hit", tuning.block_hit_cooldown_sec))


## One player's own moves (#247): bind every body of both rosters.
func bind_player(body: PlayerController) -> void:
	var cd := func(cue_id: StringName) -> void: _cue_limited(cue_id, tuning.move_cue_cooldown_sec)
	body.juked.connect(func(_side: int) -> void: cd.call(&"juke"))
	body.spun.connect(func() -> void: cd.call(&"spin"))
	body.dove.connect(func() -> void: cd.call(&"dive"))
	body.hurdled.connect(func() -> void: cd.call(&"hurdle"))
	body.wall_jumped.connect(func() -> void: cd.call(&"wall_jump"))
	body.fence_bounced.connect(func(_impact_mps: float) -> void: cd.call(&"fence_bounce"))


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


## Plays the cue unless the same cue played less than cooldown_s ago.
func _cue_limited(cue_id: StringName, cooldown_s: float) -> void:
	var now: float = cooldown_clock.call()
	if now < float(_next_ok_s.get(cue_id, -INF)):
		return
	_next_ok_s[cue_id] = now + cooldown_s
	_cue(cue_id)


func _bus() -> EventsBus:
	return events if events != null else Events


func _audio() -> Object:
	return audio if audio != null else AudioService
