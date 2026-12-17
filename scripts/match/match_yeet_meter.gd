class_name MatchYeetMeter
extends Node
## Wires the Yeet Meter (issue #164, GDD 03 and 05) into a match: it feeds the
## YeetMeter from the match's big plays, cashes in, applies the boost and
## announces the meter on Events (yeet_meter_changed, _activated, _ended).
##
## Fills: touchdowns (Events.match_scored), wall catches and interceptions (the
## Ball; a completed style pass too, #461), big hits and forced fumbles (the
## Tackle), carrier moves that beat a tackler or finish a taunt (the body's
## move_recorded record, #636), each credited to the team that made the play (a
## move chained with others on the carry fills more, see YeetMeter.combo_multiplier),
## and sacks (the SackDetector, #226) credited to the sacker's team. A wall run or
## wall jump touching a hotspot pays one big fill per play (issue #516) and opens
## a short window: the carrier's next move that beats a tackle pays
## hotspot_combo_bonus and announces itself on hotspot_combo_paid for the bigger
## banner.
##
## Cashing in: the human presses the yeet button (the `yeet` action of their
## slot) while the offense is lined up or the play is live; CPU teams cash in
## on their own when they line up with a full meter. The boost lasts the drive
## (decision 0021, #789): speed, catching and unlimited turbo here; in Tackle the
## carrier breaks every one-on-one tackle and a hot defense forces fumbles far
## more often; in Blocking a hot defense sheds blocks fast. MatchJuice turns the
## cash-in into a moment (freeze, push-in, flash, banner, tint).
##
## It only adds to play while a cash-in is on; with the meter empty nothing in
## the match changes, so headless AI sims run as before.

const EventsBus := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

## The kind key each StyleAwardRules award pays under (#515).
const AWARD_KINDS := {
	StyleAwardRules.Award.STYLE_RUN_PER_SECOND: &"style_run",
	StyleAwardRules.Award.LATERAL_CHAIN_BONUS: &"lateral_chain",
	StyleAwardRules.Award.FOURTH_DOWN_STOP: &"fourth_down_stop",
	StyleAwardRules.Award.BANK_PASS: &"bank_pass",
	StyleAwardRules.Award.WALL_SLAM: &"wall_slam",
	StyleAwardRules.Award.TAUNT_COMPLETED: &"taunt",
	StyleAwardRules.Award.WALL_JUKE: &"wall_juke",
	StyleAwardRules.Award.STYLE_PASS: &"style_pass",
	StyleAwardRules.Award.QUICK_SIX: &"quick_six",
	StyleAwardRules.Award.STYLE_TOUCHDOWN: &"style_td",
}

## The bus to use. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
var tuning: YeetMeterTuning = preload("res://data/rules/yeet_meter_tuning.tres")
var style_rules: StyleAwardRules = preload("res://data/rules/style_award_rules.tres")
var hotspot_tuning: WallHotspotTuning = preload("res://data/rules/wall_hotspot_tuning.tres")
## The team a human plays, or -1 for none. Humans cash in by button, CPUs by themselves.
var human_team := -1
## The InputService slot of that human.
var human_slot := 0

var meter: YeetMeter
var _rosters: Array = []
var _bound_players: Array[PlayerController] = []
var _ball: Ball = null
var _tackle: Tackle = null
var _sacks: SackDetector = null
var _phase: int = Phase.NONE
var _connected_bus: EventsBus = null
var _laterals_this_play: Array[int] = []
var _style_run_awarded_this_play: Array[float] = []
var _taunts_this_play: Array[int] = []
var _last_offense := -1
var _last_down := 0
var _turnover_or_score_this_play := false
## Seconds the ball has been live this play, for the Quick Six window (#537).
var _live_s := 0.0
## Per team: did it make a style play this play (any style award), for the Style TD bonus.
var _style_this_play: Array[bool] = []

## A carrier move beat a tackle inside the hotspot combo window (issue #516):
## the bonus is paid and juice raises the bigger HOTSPOT <MOVE>! banner. A
## hand-off between match nodes, so it stays off the Events bus.
signal hotspot_combo_paid(carrier: Node3D, move: int)
## A style move beat a tackler (decision 0022): MatchJuice plays the style beat
## moment. points is what the meter really took (0 when capped).
signal style_beat_paid(carrier: Node3D, move: int, points: float)

## Set once a hotspot was paid this play: one award per play (issue #516).
var _hotspot_paid_this_play := false
## Seconds left of the hotspot combo window, and the carrier it belongs to.
var _hotspot_combo_left_s := 0.0
var _hotspot_carrier: Node3D = null


func _ready() -> void:
	for e in tuning.validate():
		push_error("yeet_meter_tuning: %s" % e)
	if style_rules == null:
		push_error("style_award_rules: missing")
	else:
		for e in style_rules.validate():
			push_error("style_award_rules: %s" % e)
	if hotspot_tuning == null:
		push_error("wall_hotspot_tuning: missing")
	else:
		for e in hotspot_tuning.validate():
			push_error("wall_hotspot_tuning: %s" % e)
	if meter == null:
		meter = YeetMeter.new(tuning)
	_reset_play_style_tracking()
	meter.changed.connect(_on_meter_changed)
	meter.awarded.connect(_on_awarded)
	meter.activated.connect(_on_activated)
	meter.ended.connect(_on_ended)
	meter.clashed.connect(_on_clashed)
	_connected_bus = _bus()
	_connected_bus.match_scored.connect(_on_scored)
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_downs_changed.connect(_on_downs_changed)


func _exit_tree() -> void:
	_unbind()
	if is_instance_valid(_connected_bus):
		if _connected_bus.match_scored.is_connected(_on_scored):
			_connected_bus.match_scored.disconnect(_on_scored)
		if _connected_bus.match_phase_changed.is_connected(_on_phase_changed):
			_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		if _connected_bus.match_downs_changed.is_connected(_on_downs_changed):
			_connected_bus.match_downs_changed.disconnect(_on_downs_changed)
	_connected_bus = null


func _physics_process(delta: float) -> void:
	_sync_active_speed_scales()
	_tick_play_clock(delta)
	_tick_style_runs(delta)
	_tick_hotspot_window(delta)
	if human_team < 0 or (_phase != Phase.PRE_SNAP and _phase != Phase.LIVE):
		return
	var action := InputService.action_name(human_slot, &"yeet")
	if InputMap.has_action(action) and Input.is_action_just_pressed(action):
		meter.activate(human_team)


## Each team's bodies, indexed by team, so the boost reaches their speed and hands.
func bind_rosters(rosters: Array) -> void:
	_unbind_rosters()
	_rosters = rosters
	for team_roster: Variant in _rosters:
		for body: Variant in team_roster:
			var player := body as PlayerController
			if player == null:
				continue
			player.move_recorded.connect(_on_move_recorded.bind(player))
			player.hotspot_hit.connect(_on_hotspot_hit)
			_bound_players.append(player)


func bind_ball(ball: Ball) -> void:
	_ball = ball
	ball.wall_caught.connect(_on_wall_caught)
	ball.bank_passed.connect(_on_bank_passed)
	ball.intercepted.connect(_on_intercepted)
	ball.lateral_caught.connect(_on_lateral_caught)
	ball.style_passed.connect(_on_style_passed)
	ball.recovered.connect(_on_ball_recovered)


## Sacks fill the sacker's team's meter (#226).
func bind_sacks(sacks: SackDetector) -> void:
	_sacks = sacks
	sacks.sacked.connect(_on_sacked)


func _on_sacked(_passer: Node3D, tackler: Node3D, _loss_yd: float) -> void:
	var team := team_of(tackler)
	if team >= 0:
		add_sack(team)


func bind_tackle(tackle: Tackle) -> void:
	_tackle = tackle
	tackle.yeet = meter
	tackle.team_of = team_of
	tackle.carrier_down.connect(_on_carrier_down)
	tackle.forced_fumble.connect(_on_forced_fumble)
	tackle.wall_iframes_beat_tackle.connect(_on_wall_iframes_beat_tackle)
	tackle.wall_pinned.connect(_on_wall_pinned)
	tackle.wall_slam_tackle.connect(_on_wall_slam_tackle)


## Lets go of the ball, rosters and tackle (they may outlive this node).
func _unbind() -> void:
	_unbind_rosters()
	if _ball != null and is_instance_valid(_ball):
		_ball.wall_caught.disconnect(_on_wall_caught)
		_ball.bank_passed.disconnect(_on_bank_passed)
		_ball.intercepted.disconnect(_on_intercepted)
		_ball.lateral_caught.disconnect(_on_lateral_caught)
		_ball.style_passed.disconnect(_on_style_passed)
		if _ball.recovered.is_connected(_on_ball_recovered):
			_ball.recovered.disconnect(_on_ball_recovered)
	_ball = null
	if _tackle != null and is_instance_valid(_tackle):
		_tackle.carrier_down.disconnect(_on_carrier_down)
		_tackle.forced_fumble.disconnect(_on_forced_fumble)
		_tackle.wall_iframes_beat_tackle.disconnect(_on_wall_iframes_beat_tackle)
		if _tackle.wall_pinned.is_connected(_on_wall_pinned):
			_tackle.wall_pinned.disconnect(_on_wall_pinned)
		if _tackle.wall_slam_tackle.is_connected(_on_wall_slam_tackle):
			_tackle.wall_slam_tackle.disconnect(_on_wall_slam_tackle)
		_tackle.yeet = null
		_tackle.team_of = Callable()
	_tackle = null
	if _sacks != null and is_instance_valid(_sacks) and _sacks.sacked.is_connected(_on_sacked):
		_sacks.sacked.disconnect(_on_sacked)
	_sacks = null


func _on_wall_caught(catcher: BallCatcher) -> void:
	if catcher == null:
		return
	meter.add_event(catcher.team, YeetMeter.Event.WALL_CATCH)


func _on_bank_passed(catcher: BallCatcher, style_bonus: float) -> void:
	if catcher == null:
		return
	if style_rules != null and style_rules.bank_pass > 0.0:
		add_bank_pass(catcher.team)
	else:
		meter.add_points(catcher.team, style_bonus, &"bank_pass", true)


func _on_intercepted(catcher: BallCatcher) -> void:
	if catcher == null:
		return
	_turnover_or_score_this_play = true
	var offense_team := _turnover_offense_team(catcher.team)
	if offense_team >= 0:
		meter.on_turnover(offense_team)
	meter.add_event(catcher.team, YeetMeter.Event.INTERCEPTION)


func _on_ball_recovered(catcher: BallCatcher, by_defense: bool) -> void:
	if by_defense:
		_turnover_or_score_this_play = true
	if not by_defense or catcher == null:
		return
	var offense_team := _turnover_offense_team(catcher.team)
	if offense_team >= 0:
		meter.on_turnover(offense_team)


func _turnover_offense_team(defender_team: int) -> int:
	var offense := meter.get_offense()
	if offense >= 0 and offense != defender_team:
		return offense
	if defender_team >= 0 and defender_team < meter.team_count() and meter.team_count() == 2:
		return 1 - defender_team
	return -1


func _on_lateral_caught(catcher: BallCatcher) -> void:
	if catcher == null:
		return
	meter.add_event(catcher.team, YeetMeter.Event.LATERAL)
	_ensure_play_style_capacity(catcher.team)
	if catcher.team >= 0 and catcher.team < _laterals_this_play.size():
		_laterals_this_play[catcher.team] += 1
		if _laterals_this_play[catcher.team] >= 2:
			award_style(catcher.team, StyleAwardRules.Award.LATERAL_CHAIN_BONUS)


## A completed style pass (#461): the catcher's team, paid via StyleAwardRules.
func _on_style_passed(catcher: BallCatcher, style_bonus: float) -> void:
	if catcher == null:
		return
	if style_rules != null and style_rules.style_pass > 0.0:
		add_style_pass(catcher.team)
	elif style_bonus > 0.0:
		meter.add_points(catcher.team, style_bonus, &"style_pass", true)


## A carrier move resolved (#636). Two results score: beating a tackle, and a
## taunt that ran its full duration. Every other result still arrives as a
## record, so the scorer and later readers see it, but it pays nothing. `player`
## is bound by bind_rosters(), so it arrives after the signal's own argument.
func _on_move_recorded(record: CarrierMoveRecord, player: PlayerController) -> void:
	if record == null:
		return
	if record.kind == CarrierMoves.State.TAUNT and record.result == CarrierMoveRecord.Result.COMPLETED:
		_award_completed_taunt(player)
	elif record.result == CarrierMoveRecord.Result.BEAT_TACKLE:
		_award_beat_tackle(player, record)


func _award_completed_taunt(player: PlayerController) -> void:
	var team := team_of(player)
	if team < 0:
		return
	if style_rules != null:
		_ensure_play_style_capacity(team)
		if _taunts_this_play[team] >= tuning.max_taunts_per_play:
			return
		_taunts_this_play[team] += 1
		award_style(team, StyleAwardRules.Award.TAUNT_COMPLETED)
	else:
		meter.add_event(team, YeetMeter.Event.TAUNT)


func _unbind_rosters() -> void:
	for player in _bound_players:
		if is_instance_valid(player):
			for announced: Signal in [player.move_recorded, player.hotspot_hit]:
				for conn in announced.get_connections():
					if conn["callable"].get_object() == self:
						announced.disconnect(conn["callable"])
	_bound_players.clear()


## A big hit credits the defense: the other team than the carrier's.
func _on_carrier_down(carrier: Node3D, outcome: int) -> void:
	if outcome != Tackle.Outcome.BIG_HIT:
		return
	var team := team_of(carrier)
	if team >= 0:
		meter.add_event(1 - team, YeetMeter.Event.BIG_HIT)


func _on_forced_fumble(_carrier: Node3D, tackler: Node3D, _velocity: Vector3) -> void:
	meter.add_event(team_of(tackler), YeetMeter.Event.FORCED_FUMBLE)


## A move beat a tackle (#636): the record carries whether it was the style
## version and the combo it landed on, so nothing reads live move state here.
func _award_beat_tackle(carrier: Node3D, record: CarrierMoveRecord) -> void:
	if _hotspot_combo_left_s > 0.0 and carrier == _hotspot_carrier \
			and _event_for_move(record.kind) >= 0:
		_hotspot_combo_left_s = 0.0
		_hotspot_carrier = null
		_pay_hotspot_combo(carrier, record.kind)
	var event := _event_for_move(record.kind)
	if event >= 0:
		var paid := 0.0
		if record.style and style_rules != null:
			paid = meter.add_points(team_of(carrier),
					meter.fill_for(event) * style_rules.style_move_multiplier * meter.combo_multiplier(record.combo),
					YeetMeter.EVENT_KINDS.get(event, &""), true)
		else:
			paid = meter.add_event(team_of(carrier), event, record.style, record.combo)
		if record.style:
			style_beat_paid.emit(carrier, record.kind, paid)


## A wall run or wall jump touched a hotspot (issue #516): the carrier's team
## gets one big fill per play and a short combo window opens for that carrier.
func _on_hotspot_hit(carrier: Node3D) -> void:
	if _hotspot_paid_this_play:
		return
	var team := team_of(carrier)
	if team < 0:
		return
	_hotspot_paid_this_play = true
	_hotspot_carrier = carrier
	_hotspot_combo_left_s = hotspot_tuning.hotspot_combo_s if hotspot_tuning != null else 0.0
	meter.add_event(team, YeetMeter.Event.HOTSPOT)


## Closes the hotspot combo window when its seconds run out.
func _tick_hotspot_window(delta: float) -> void:
	if _hotspot_combo_left_s <= 0.0:
		return
	_hotspot_combo_left_s = maxf(_hotspot_combo_left_s - delta, 0.0)
	if _hotspot_combo_left_s == 0.0:
		_hotspot_carrier = null


## Pays the hotspot combo bonus (issue #516) on top of the move's own fill and
## tells juice to raise the bigger HOTSPOT <MOVE>! banner.
func _pay_hotspot_combo(carrier: Node3D, move: int) -> void:
	var team := team_of(carrier)
	if team < 0:
		return
	if tuning.hotspot_combo_bonus > 0.0:
		meter.add_points(team, tuning.hotspot_combo_bonus, &"hotspot_combo", true)
	hotspot_combo_paid.emit(carrier, move)


## A wall jump's i-frames made a tackler whiff (#277): the carrier's team.
func _on_wall_iframes_beat_tackle(carrier: Node3D, _tackler: Node3D) -> void:
	var team := team_of(carrier)
	if team >= 0:
		if style_rules != null:
			meter.add_points(team, style_rules.wall_juke * style_rules.style_move_multiplier, &"wall_juke", true)
		else:
			meter.add_event(team, YeetMeter.Event.WALL_JUKE, true)


## A tackle drove the carrier into a sideline wall (#475): the tackler's team,
## paid as a style play.
func _on_wall_slam_tackle(_carrier: Node3D, tackler: Node3D, _wall: int) -> void:
	var team := team_of(tackler)
	if team >= 0:
		if style_rules != null:
			meter.add_points(team, style_rules.wall_slam * style_rules.style_move_multiplier, &"wall_slam", true)
		else:
			meter.add_event(team, YeetMeter.Event.WALL_SLAM, true)


## A pass rusher took the QB down (#226).
func add_sack(team: int) -> void:
	meter.add_event(team, YeetMeter.Event.SACK)


## Awards style points from StyleAwardRules for the given Award enum (#481).
func award_style(team: int, award: int) -> float:
	if style_rules == null or meter == null:
		return 0.0
	var points := style_rules.award_for(award)
	if points <= 0.0:
		return 0.0
	return meter.add_points(team, points, AWARD_KINDS.get(award, &"style"), true)


func add_fourth_down_stop(team: int) -> float:
	return award_style(team, StyleAwardRules.Award.FOURTH_DOWN_STOP)


func add_bank_pass(team: int) -> float:
	return award_style(team, StyleAwardRules.Award.BANK_PASS)


func add_style_pass(team: int) -> float:
	return award_style(team, StyleAwardRules.Award.STYLE_PASS)


func add_wall_slam(team: int) -> float:
	return award_style(team, StyleAwardRules.Award.WALL_SLAM)


func _on_wall_pinned(_carrier: Node3D, defender: Node3D) -> void:
	var team := team_of(defender)
	if team >= 0:
		add_wall_slam(team)


## The team of a player body (its BallCatcher's team), or -1.
static func team_of(node: Variant) -> int:
	if typeof(node) != TYPE_OBJECT or not is_instance_valid(node) or not (node is Node):
		return -1
	var catcher: BallCatcher = null
	if node is BallCatcher:
		catcher = node
	else:
		for child in (node as Node).get_children():
			if child is BallCatcher:
				catcher = child
				break
	return catcher.team if catcher != null else -1


static func _event_for_move(move: int) -> int:
	match move:
		CarrierMoves.State.HURDLE, CarrierMoves.State.TRUCK:
			return YeetMeter.Event.HURDLE_OR_TRUCK
		CarrierMoves.State.JUKE, CarrierMoves.State.SPIN, CarrierMoves.State.STIFF_ARM:
			return YeetMeter.Event.MOVE_BEAT_TACKLE
	return -1


func _on_scored(team: int, kind: int, _points: int, _score_0: int, _score_1: int) -> void:
	_turnover_or_score_this_play = true
	if kind == MatchScore.Kind.TOUCHDOWN:
		# Decide both bonuses before paying either, so the Quick Six does not count as
		# the style play that earns the Style TD (#537).
		var quick := style_rules != null and style_rules.quick_six > 0.0 \
				and _live_s > 0.0 and _live_s <= style_rules.quick_six_max_s
		var styled := had_style_play(team)
		meter.add_event(team, YeetMeter.Event.TOUCHDOWN)
		if quick:
			award_style(team, StyleAwardRules.Award.QUICK_SIX)
		if styled:
			award_style(team, StyleAwardRules.Award.STYLE_TOUCHDOWN)


func _on_downs_changed(offense: int, down: int, _spot_yd: float, _line_to_gain_yd: float) -> void:
	if _last_offense >= 0 and offense != _last_offense and _last_down == 4 \
			and not _turnover_or_score_this_play:
		add_fourth_down_stop(offense)
	_last_offense = offense
	_last_down = down
	meter.set_offense(offense)


func _on_phase_changed(phase: int, previous: int, _is_try: bool) -> void:
	_phase = phase
	if phase == Phase.PLAY_CALL and previous != Phase.NONE:
		meter.end_play()
		_reset_play_style_tracking()
	elif phase == Phase.PRE_SNAP:
		_reset_play_style_tracking()
		for team in meter.team_count():
			if team != human_team:
				meter.activate(team)


func _on_meter_changed(team: int) -> void:
	_bus().yeet_meter_changed.emit(team, meter.get_fraction(team), meter.is_active(team))


func _on_awarded(team: int, kind: StringName, amount: float, style: bool) -> void:
	if style and kind != &"quick_six" and kind != &"style_td" and team >= 0:
		_ensure_play_style_capacity(team)
		_style_this_play[team] = true
	_bus().yeet_meter_awarded.emit(team, kind, amount, style)


func _on_activated(team: int) -> void:
	_apply_boost(team)
	_bus().yeet_meter_activated.emit(team)


func _on_ended(team: int) -> void:
	_apply_boost(team)
	_bus().yeet_meter_ended.emit(team)


func _on_clashed(team: int) -> void:
	_bus().yeet_meter_clashed.emit(team)


## Puts the team's current rating scale on its bodies' speed and hands.
func _apply_boost(team: int) -> void:
	var active := meter.is_active(team)
	if _ball != null and is_instance_valid(_ball) and team >= 0 and team < _ball.yeet_active_teams.size():
		_ball.yeet_active_teams[team] = active
	if team < 0 or team >= _rosters.size():
		return
	var scale := meter.rating_scale(team)
	var human_scale := meter.human_speed_scale(team)
	for body: Variant in _rosters[team]:
		var player := body as PlayerController
		if player == null or not is_instance_valid(player):
			continue
		player.yeet_active = active
		player.movement.speed_scale = human_scale if (active and player.human_controlled) else scale
		player.movement.turbo_unlimited = active and tuning.unlimited_turbo
		var catcher := player.get_catcher()
		if catcher != null:
			catcher.rating_scale = scale


## Keeps active-Yeet speed scales synced when human control switches mid-play (#450).
func _sync_active_speed_scales() -> void:
	if meter == null:
		return
	for team in mini(_rosters.size(), meter.team_count()):
		if not meter.is_active(team):
			continue
		var scale := meter.rating_scale(team)
		var human_scale := meter.human_speed_scale(team)
		for body: Variant in _rosters[team]:
			var player := body as PlayerController
			if player == null or not is_instance_valid(player):
				continue
			player.yeet_active = true
			player.movement.speed_scale = human_scale if player.human_controlled else scale
			player.movement.turbo_unlimited = tuning.unlimited_turbo


## Counts the seconds the ball has been live, for the Quick Six window (#537).
func _tick_play_clock(delta: float) -> void:
	if _phase == Phase.LIVE and delta > 0.0:
		_live_s += delta


## Seconds the ball has been live this play.
func live_seconds() -> float:
	return _live_s


## Did this team make a style play this play?
func had_style_play(team: int) -> bool:
	return team >= 0 and team < _style_this_play.size() and _style_this_play[team]


func _tick_style_runs(delta: float) -> void:
	if _phase != Phase.LIVE or delta <= 0.0 or style_rules == null or meter == null:
		return
	if style_rules.style_run_per_second <= 0.0:
		return
	for team in _rosters.size():
		_ensure_play_style_capacity(team)
		for body: Variant in _rosters[team]:
			var player := body as PlayerController
			if player == null or not is_instance_valid(player) or not player.is_style_running():
				continue
			var cap := style_rules.style_run_max_per_play
			var remaining := (cap - _style_run_awarded_this_play[team]) if cap > 0.0 else INF
			var pts := minf(style_rules.style_run_per_second * delta, maxf(remaining, 0.0))
			if pts > 0.0:
				var added := meter.add_points(team, pts, &"style_run", true)
				_style_run_awarded_this_play[team] += added
			break


func _reset_play_style_tracking() -> void:
	var count := meter.team_count() if meter != null else 2
	_laterals_this_play.resize(count)
	_style_run_awarded_this_play.resize(count)
	_taunts_this_play.resize(count)
	_style_this_play.resize(count)
	_live_s = 0.0
	for i in count:
		_style_this_play[i] = false
		_laterals_this_play[i] = 0
		_style_run_awarded_this_play[i] = 0.0
		_taunts_this_play[i] = 0
	_turnover_or_score_this_play = false
	_hotspot_paid_this_play = false
	_hotspot_combo_left_s = 0.0
	_hotspot_carrier = null


func _ensure_play_style_capacity(team: int) -> void:
	if team < 0:
		return
	while _laterals_this_play.size() <= team:
		_laterals_this_play.append(0)
	while _style_run_awarded_this_play.size() <= team:
		_style_run_awarded_this_play.append(0.0)
	while _taunts_this_play.size() <= team:
		_taunts_this_play.append(0)
	while _style_this_play.size() <= team:
		_style_this_play.append(false)


func _bus() -> EventsBus:
	return events if events != null else Events
