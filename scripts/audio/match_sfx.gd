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
## A move beat just reported this contest; the whiff cue stays quiet for it.
var _move_beat_this_contest := false
## Teams in Yeet mode right now; the fire loop runs while any is (#925).
var _yeet_teams := {}


func _ready() -> void:
	var bus := _bus()
	bus.match_phase_changed.connect(_on_phase_changed)
	bus.match_scored.connect(_on_scored)
	bus.yeet_meter_activated.connect(_on_yeet_activated)
	bus.yeet_meter_ended.connect(_on_yeet_ended)


func _exit_tree() -> void:
	var bus := _bus()
	if bus.match_phase_changed.is_connected(_on_phase_changed):
		bus.match_phase_changed.disconnect(_on_phase_changed)
	if bus.match_scored.is_connected(_on_scored):
		bus.match_scored.disconnect(_on_scored)
	if bus.yeet_meter_activated.is_connected(_on_yeet_activated):
		bus.yeet_meter_activated.disconnect(_on_yeet_activated)
	if bus.yeet_meter_ended.is_connected(_on_yeet_ended):
		bus.yeet_meter_ended.disconnect(_on_yeet_ended)
	_audio().stop_loop(&"crowd_bed")
	_stop_yeet_loop()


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
	# A grab's first contact sounds its hit at once (tackle feel), not when it ends.
	tackle.grab_started.connect(func(carrier: Node3D, tackler: Node3D, _window_s: float) -> void:
		var tier := HitTier.grab_contact_tier(carrier, tackler, tackle.hit_tier_tuning)
		_cue(HIT_CUES.get(tier, &"tackle"))
		_duck_for_hit(tier))
	tackle.carrier_down.connect(_on_carrier_down)
	tackle.contact_made.connect(_on_contact_made)
	tackle.tackle_resolved.connect(_on_tackle_resolved)
	tackle.wall_pinned.connect(func(_carrier: Node3D, _defender: Node3D) -> void: _cue(&"wall_hit"))
	tackle.move_beat_tackle.connect(func(_carrier: Node3D, _tackler: Node3D, _move: int) -> void:
		_move_beat_this_contest = true
		_cue_limited(&"move_beat", tuning.move_cue_cooldown_sec))


## Block contact (#247): one soft pop, however many blocks start at once.
func bind_blocking(blocking: Blocking) -> void:
	blocking.contact_made.connect(func(event: ContactEvent) -> void:
		if event.kind == ContactEvent.Kind.BLOCK:
			_cue_limited(&"block_hit", tuning.block_hit_cooldown_sec))


## One player's own moves (#247): bind every body of both rosters.
func bind_player(body: PlayerController) -> void:
	var cd := func(cue_id: StringName) -> void: _cue_limited(cue_id, tuning.move_cue_cooldown_sec)
	body.juked.connect(func(_side: int) -> void: cd.call(&"juke"))
	body.spun.connect(func() -> void: cd.call(&"spin"))
	body.dove.connect(func() -> void: cd.call(&"dive"))
	body.hurdled.connect(func() -> void: cd.call(&"hurdle"))
	body.wall_jumped.connect(func() -> void: cd.call(&"wall_jump"))
	body.fence_bounced.connect(func(_impact_mps: float) -> void: cd.call(&"fence_bounce"))
	# Moves with a staged sound from the #250 pack.
	body.jumped.connect(func() -> void: cd.call(&"jump"))
	body.swatted.connect(func() -> void: cd.call(&"swat"))
	body.stiff_armed.connect(func() -> void: cd.call(&"stiff_arm"))
	body.trucked.connect(func() -> void: cd.call(&"truck"))
	body.ankle_broken.connect(func() -> void: cd.call(&"ankle_break"))
	body.taunted.connect(func() -> void: cd.call(&"bark_taunt"))
	body.celebrated.connect(func(_kind: int) -> void: cd.call(&"bark_celebrate"))
	# Footsteps, landings and wall touches come from the body's visual (#550).
	var visual := body.get_node_or_null("Visual") as PlayerVisual
	if visual != null:
		bind_visual(visual)


## Plays the sound cue of each data event a PlayerVisual fires (#550). The cue and the
## moment are in the animation event table; this only adds the cooldown. The human's
## runner has a cooldown of its own, so the field of AI runners never eats his steps;
## everyone else shares one.
func bind_visual(visual: PlayerVisual) -> void:
	visual.anim_event.connect(_on_anim_event.bind(visual))


func _on_anim_event(event: AnimEvent, _world_pos: Vector3, _speed_mps: float,
		visual: PlayerVisual) -> void:
	if event.cue_id == &"":
		return
	var cooldown := tuning.footstep_cooldown_sec if event.clip != AnimEventTable.LAND \
			and event.clip != AnimEventTable.WALL_TOUCH else tuning.impact_cue_cooldown_sec
	var own := is_instance_valid(visual) and visual.controller != null \
			and visual.controller.human_controlled
	_cue_limited(event.cue_id, cooldown, visual.get_instance_id() if own else 0)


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
			_stop_yeet_loop()


func _on_yeet_activated(team: int) -> void:
	_cue(&"yeet_cash_in")
	# The fire loop burns under Yeet mode (#925); a second team joining keeps it going.
	if _yeet_teams.is_empty():
		_audio().start_loop(&"yeet_mode_loop")
	_yeet_teams[team] = true


func _on_yeet_ended(team: int) -> void:
	_yeet_teams.erase(team)
	if _yeet_teams.is_empty():
		_audio().stop_loop(&"yeet_mode_loop")


func _stop_yeet_loop() -> void:
	if not _yeet_teams.is_empty():
		_yeet_teams.clear()
		_audio().stop_loop(&"yeet_mode_loop")


func _on_scored(_team: int, kind: int, _points: int, _score_0: int, _score_1: int) -> void:
	_cue(&"score_sting")
	if kind == MatchScore.Kind.TOUCHDOWN:
		_cue(&"whistle_score")


## The cue for each hit tier (#471). SOLID and HEAVY are the two cues that were
## here before; the monster hit adds a low thud layer (HIT_LAYERS).
const HIT_CUES := {
	HitTier.Tier.LIGHT: &"tackle_light",
	HitTier.Tier.SOLID: &"tackle",
	HitTier.Tier.HEAVY: &"big_hit",
	HitTier.Tier.MONSTER: &"big_hit_monster",
}
const HIT_LAYERS := {HitTier.Tier.MONSTER: &"hit_thud"}


## A wrap or big hit puts the carrier down: the cue (and any layer) for its tier.
func _on_contact_made(event: ContactEvent) -> void:
	if event.kind != ContactEvent.Kind.TACKLE:
		return
	_cue(HIT_CUES.get(event.tier, &"tackle"))
	if HIT_LAYERS.has(event.tier):
		_cue(HIT_LAYERS[event.tier])
	_duck_for_hit(event.tier)


## A big hit briefly ducks the music and crowd (#250); the depths are in tuning.
func _duck_for_hit(tier: int) -> void:
	var a := _audio()
	if not a.has_method("duck_for_hit") or tier < 0:
		return
	var music := _tier_value(tuning.hit_duck_music_db, tier)
	var crowd := _tier_value(tuning.hit_duck_crowd_db, tier)
	if music >= 0.0 and crowd >= 0.0:
		return
	a.duck_for_hit(music, crowd, tuning.hit_duck_attack_sec,
			_tier_value(tuning.hit_duck_hold_sec, tier), tuning.hit_duck_release_sec)


static func _tier_value(values: PackedFloat32Array, tier: int) -> float:
	return values[tier] if tier < values.size() else 0.0


## A wall pin downs the carrier with no hit tier; wraps and big hits sound from
## hit_landed.
func _on_carrier_down(_carrier: Node3D, outcome: int) -> void:
	if outcome == Tackle.Outcome.WALL_PIN:
		_cue(&"tackle")


## A grab that did not bring the carrier down: a stumble scuff, or a whiff swish
## (unless a carrier move already made the move-beat cue for it).
func _on_tackle_resolved(_carrier: Node3D, _tackler: Node3D, outcome: int) -> void:
	var beat := _move_beat_this_contest
	_move_beat_this_contest = false
	match outcome:
		Tackle.Outcome.STUMBLE:
			_cue_limited(&"stumble", tuning.contact_cue_cooldown_sec)
		Tackle.Outcome.BROKEN_TACKLE:
			if not beat:
				_cue_limited(&"tackle_whiff", tuning.contact_cue_cooldown_sec)


func _cue(cue_id: StringName) -> void:
	_audio().play_sfx(cue_id)


## Plays the cue unless the same cue played less than cooldown_s ago.
func _cue_limited(cue_id: StringName, cooldown_s: float, owner_id := 0) -> void:
	var now: float = cooldown_clock.call()
	# A cooldown is per cue, and per runner when `owner_id` names one (#550).
	var key = cue_id if owner_id == 0 else "%s#%d" % [cue_id, owner_id]
	if now < float(_next_ok_s.get(key, -INF)):
		return
	_next_ok_s[key] = now + cooldown_s
	_cue(cue_id)


func _bus() -> EventsBus:
	return events if events != null else Events


func _audio() -> Object:
	return audio if audio != null else AudioService
