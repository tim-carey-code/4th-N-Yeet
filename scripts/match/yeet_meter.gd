# The Yeet Meter state (issue #164, GDD 03 and 11): one meter per team, 0 to
# tuning.max_value. Big plays fill it; a full meter can be cashed in for one
# possession (+10% speed, break-tackle and catching, one unstoppable carrier
# move or one guaranteed strip). No scene nodes, so the match, the AI and
# headless sims share it. MatchYeetMeter feeds it from the match and forwards
# its signals to Events.
class_name YeetMeter
extends RefCounted

## A meter's value or active state changed.
signal changed(team: int)
## A team earned meter points (#515): the points really added (after the cap), what
## kind of play paid them (a key like &"wall_slam" the HUD turns into a trick name),
## and whether it was a style play. Fires after `changed`.
signal awarded(team: int, kind: StringName, amount: float, style: bool)
## A team cashed in.
signal activated(team: int)
## A team cashed in at Tier 2 (Super Yeet, #478).
signal super_activated(team: int)
## A team's cash-in ended (possession changed, it ran long, or reset()).
signal ended(team: int)
## A team cashed in while the other was in Yeet mode (#789): both are off, the
## cash-in is spent. `ended` has already fired for the other team.
signal clashed(team: int)

## What fills the meter.
enum Event { TOUCHDOWN, WALL_CATCH, MOVE_BEAT_TACKLE, HURDLE_OR_TRUCK, BIG_HIT, FORCED_FUMBLE,
		INTERCEPTION, SACK, WALL_JUKE, LATERAL, TAUNT, WALL_SLAM, HOTSPOT }

## The kind key each event pays under (the `awarded` signal and the HUD's trick names).
const EVENT_KINDS := {
	Event.TOUCHDOWN: &"touchdown",
	Event.WALL_CATCH: &"wall_catch",
	Event.MOVE_BEAT_TACKLE: &"move_beat_tackle",
	Event.HURDLE_OR_TRUCK: &"hurdle_or_truck",
	Event.BIG_HIT: &"big_hit",
	Event.FORCED_FUMBLE: &"forced_fumble",
	Event.INTERCEPTION: &"interception",
	Event.SACK: &"sack",
	Event.WALL_JUKE: &"wall_juke",
	Event.LATERAL: &"lateral",
	Event.TAUNT: &"taunt",
	Event.WALL_SLAM: &"wall_slam",
	Event.HOTSPOT: &"hotspot",
}

var tuning: YeetMeterTuning
## Meter off (the GDD 12 gameplay option): nothing fills or activates.
var enabled := true

var _values: Array[float] = []
var _active: Array[bool] = []
var _super_active: Array[bool] = []
## Plays played since each team cashed in.
var _active_plays: Array[int] = []
## The team with the ball when each team cashed in.
var _active_offense: Array[int] = []
## Each team gained this play, so idle decay skips it.
var _gained: Array[bool] = []
## Taunt awards already earned by each team this play (#270, caps farming).
var _taunts_this_play: Array[int] = []
## The team with the ball now, -1 until the rules announce it.
var _offense := -1
## Cash-in extras still unspent this activation.
var _unstoppable_left: Array[bool] = []
var _strip_left: Array[bool] = []


func _init(p_tuning: YeetMeterTuning = null, team_count := 2) -> void:
	tuning = p_tuning if p_tuning != null else preload("res://data/rules/yeet_meter_tuning.tres")
	for i in team_count:
		_values.append(0.0)
		_active.append(false)
		_super_active.append(false)
		_active_plays.append(0)
		_active_offense.append(-1)
		_gained.append(false)
		_taunts_this_play.append(0)
		_unstoppable_left.append(false)
		_strip_left.append(false)


func team_count() -> int:
	return _values.size()


## The team currently on offense, or -1 until set_offense() is called.
func get_offense() -> int:
	return _offense


## Meter points, 0 to tuning.max_value.
func get_value(team: int) -> float:
	return _values[team] if _valid(team) else 0.0


## Maximum meter value (100% for Tier 1, or 200% when Tier 2 is enabled).
func max_cap() -> float:
	return tuning.max_value * tuning.tier2_max_multiplier if tuning.tier2_enabled else tuning.max_value


## Threshold required to trigger Tier-2 Super Yeet.
func tier2_threshold() -> float:
	return tuning.max_value * tuning.tier2_max_multiplier


## Meter as 0.0 to 1.0 (or up to tier2_max_multiplier when Tier 2 is enabled), for the HUD.
func get_fraction(team: int) -> float:
	return get_value(team) / tuning.max_value


## True when the meter is high enough to cash in (and not already cashed in).
func is_ready(team: int) -> bool:
	return enabled and _valid(team) and not _active[team] \
			and _values[team] >= tuning.max_value * tuning.activation_share


## True when the meter has reached Tier-2 Super Yeet threshold (and not already cashed in).
func is_tier2_ready(team: int) -> bool:
	return enabled and tuning.tier2_enabled and _valid(team) and not _active[team] \
			and _values[team] >= tier2_threshold()


## True while holding past 100% (Tier-2 overcharge).
func is_overcharged(team: int) -> bool:
	return _valid(team) and tuning.tier2_enabled and _values[team] > tuning.max_value


func is_active(team: int) -> bool:
	return _valid(team) and _active[team]


func is_super_active(team: int) -> bool:
	return _valid(team) and _active[team] and _super_active[team]


## Meter points an event is worth (before the style multiplier).
func fill_for(event: int) -> float:
	match event:
		Event.TOUCHDOWN: return tuning.fill_touchdown
		Event.WALL_CATCH: return tuning.fill_wall_catch
		Event.MOVE_BEAT_TACKLE: return tuning.fill_move_beat_tackle
		Event.HURDLE_OR_TRUCK: return tuning.fill_hurdle_or_truck
		Event.BIG_HIT: return tuning.fill_big_hit
		Event.FORCED_FUMBLE: return tuning.fill_forced_fumble
		Event.INTERCEPTION: return tuning.fill_interception
		Event.SACK: return tuning.fill_sack
		Event.WALL_JUKE: return tuning.fill_wall_juke
		Event.LATERAL: return tuning.fill_lateral
		Event.TAUNT: return tuning.fill_taunt
		Event.WALL_SLAM: return tuning.fill_wall_slam
		Event.HOTSPOT: return tuning.fill_hotspot
	return 0.0


## A big play by a team. Returns the points added (0 when off, capped, or an
## unknown team or event). A style move pays style_fill_multiplier times, and a
## move chained with others on the carry (combo, from CarrierMoves.combo_count)
## pays combo_multiplier(combo) times on top of that.
func add_event(team: int, event: int, style := false, combo := 1) -> float:
	if not enabled or not _valid(team):
		return 0.0
	if event == Event.TAUNT:
		if _taunts_this_play[team] >= tuning.max_taunts_per_play:
			return 0.0
		_taunts_this_play[team] += 1
	var amount := fill_for(event) * (tuning.style_fill_multiplier if style else 1.0) \
			* combo_multiplier(combo)
	return add_points(team, amount, EVENT_KINDS.get(event, &""), style)


## The fill multiplier for the nth move chained on one carry: 1 for the first
## (or no combo), then combo_fill_step more for each move after it, up to
## combo_fill_max_multiplier.
func combo_multiplier(combo: int) -> float:
	if combo <= 1:
		return 1.0
	return clampf(1.0 + tuning.combo_fill_step * float(combo - 1), 1.0, tuning.combo_fill_max_multiplier)


## Adds raw points, capped at max_cap(). Returns what was really added. `kind` and
## `style` only label the `awarded` signal for the HUD.
func add_points(team: int, points: float, kind: StringName = &"", style := false) -> float:
	if not enabled or not _valid(team) or points <= 0.0:
		return 0.0
	if _active[team]:
		# A hot team earns only active_fill_share while its own mode is on (#789);
		# a style play keeps style_active_fill_share (decision 0022).
		points *= active_share(style)
		if points <= 0.0:
			return 0.0
	var before := _values[team]
	_values[team] = minf(before + points, max_cap())
	_gained[team] = true
	var added := _values[team] - before
	if added != 0.0:
		changed.emit(team)
		awarded.emit(team, kind, added, style)
	return added


## The share of a fill a team in its own Yeet mode still earns (#789, 0022).
func active_share(style := false) -> float:
	var share := tuning.active_fill_share
	if style:
		share = maxf(share, tuning.style_active_fill_share)
	return clampf(share, 0.0, 1.0)


## Cashes in a full meter: the meter empties and the boost starts. At Tier 2
## threshold, activates Super Yeet. Returns false when the meter is not ready.
func activate(team: int) -> bool:
	if not is_ready(team):
		return false
	var is_super := is_tier2_ready(team)
	if tuning.cancel_when_both_active and _other_active(team):
		# Decision 0021: two teams in Yeet mode cancel out and both end.
		_values[team] = 0.0
		changed.emit(team)
		for other in _values.size():
			if other != team and _active[other]:
				_end(other)
		clashed.emit(team)
		return true
	_values[team] = 0.0
	_active[team] = true
	_super_active[team] = is_super
	_active_plays[team] = 0
	_active_offense[team] = _offense
	_unstoppable_left[team] = true
	_strip_left[team] = true
	changed.emit(team)
	activated.emit(team)
	if is_super:
		super_activated.emit(team)
	return true


## Drains Tier-2 overcharge (>100%) on a turnover (INT or lost fumble) and
## optionally awards bonus meter points to the opponent. Returns points drained.
func on_turnover(offense_team: int) -> float:
	if not enabled or not tuning.tier2_enabled or not _valid(offense_team):
		return 0.0
	if _values[offense_team] <= tuning.max_value:
		return 0.0
	var overcharge := _values[offense_team] - tuning.max_value
	var drained := overcharge * clampf(tuning.tier2_turnover_drain_share, 0.0, 1.0)
	if drained > 0.0:
		_values[offense_team] = maxf(_values[offense_team] - drained, tuning.max_value)
		changed.emit(offense_team)
	if tuning.tier2_turnover_opponent_bonus > 0.0:
		for other in _values.size():
			if other != offense_team:
				add_points(other, tuning.tier2_turnover_opponent_bonus)
	return drained


## The rules announced who has the ball for the next normal play. A cash-in
## ends when possession changes from what it was at activation.
func set_offense(offense: int) -> void:
	_offense = offense
	for team in _values.size():
		if _active[team] and _active_offense[team] != offense:
			_end(team)


## A play is over (the match is back at PLAY_CALL): idle meters decay, and a
## cash-in that has run max_active_plays ends.
func end_play() -> void:
	for team in _values.size():
		if _active[team]:
			_active_plays[team] += 1
			var play_cap := tuning.tier2_max_active_plays if (_super_active[team] and tuning.tier2_max_active_plays > 0) else tuning.max_active_plays
			if _active_plays[team] >= play_cap:
				_end(team)
		elif not _gained[team] and _values[team] > 0.0 and _values[team] != tuning.max_value and _values[team] < max_cap():
			var floor_val := tuning.max_value if _values[team] > tuning.max_value else 0.0
			_values[team] = maxf(_values[team] - tuning.decay_per_idle_play, floor_val)
			changed.emit(team)
		_gained[team] = false
		_taunts_this_play[team] = 0


## Empties every meter and ends every cash-in (a new game).
func reset() -> void:
	for team in _values.size():
		var was_active := _active[team]
		_values[team] = 0.0
		_active[team] = false
		_super_active[team] = false
		_unstoppable_left[team] = false
		_strip_left[team] = false
		_gained[team] = false
		_taunts_this_play[team] = 0
		_active_plays[team] = 0
		changed.emit(team)
		if was_active:
			ended.emit(team)
	_offense = -1


## 1.0 plus the rating bonus (or tier2_rating_bonus for Super Yeet) while active, else 1.0.
func rating_scale(team: int) -> float:
	if not is_active(team):
		return 1.0
	return 1.0 + (tuning.tier2_rating_bonus if _super_active[team] else tuning.rating_bonus)


## 1.0 plus human_speed_bonus (or tier2_human_speed_bonus for Super Yeet) while active, else 1.0.
func human_speed_scale(team: int) -> float:
	if not is_active(team):
		return 1.0
	return 1.0 + (tuning.tier2_human_speed_bonus if _super_active[team] else tuning.human_speed_bonus)


## The active team's carrier shrugs off the next tackle: true once per cash-in.
func consume_unstoppable(team: int) -> bool:
	if not is_active(team) or not _unstoppable_left[team]:
		return false
	_unstoppable_left[team] = false
	return true


## The active team's defender's next strip is guaranteed: true once per cash-in.
func consume_guaranteed_strip(team: int) -> bool:
	if not is_active(team) or not _strip_left[team]:
		return false
	_strip_left[team] = false
	return true


func _end(team: int) -> void:
	_active[team] = false
	_super_active[team] = false
	_unstoppable_left[team] = false
	_strip_left[team] = false
	changed.emit(team)
	ended.emit(team)


func _other_active(team: int) -> bool:
	for other in _active.size():
		if other != team and _active[other]:
			return true
	return false


func _valid(team: int) -> bool:
	return team >= 0 and team < _values.size()
