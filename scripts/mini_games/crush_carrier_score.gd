# Scoreboard for Crush the Carrier: one score per player, no teams. Pure
# bookkeeping with no nodes, so tests can drive it directly.
# - The carrier earns points every second he holds the ball, faster the longer
#   one run lasts (carry_points_per_sec + carry_ramp_per_sec * seconds held).
# - A hitter earns points for a down (wrap or big hit), more by hit tier and
#   for a wall slam, and for knocking the ball loose.
# - The carrier earns points for beating a tackle, doubled for a style move.
class_name CrushCarrierScore
extends RefCounted

## A player's score changed. reason_key is a translation key for the popup.
signal scored(player: int, points: int, reason_key: StringName)

var tuning: CrushCarrierTuning
var scores: Array[int] = []
## Seconds the current carrier has held the ball in this run, -1 for nobody.
var carrier := -1
var held_sec := 0.0
var _carry_bank := 0.0


func _init(p_tuning: CrushCarrierTuning, players: int) -> void:
	tuning = p_tuning
	scores.resize(players)
	scores.fill(0)


## Sets who holds the ball now (-1 for nobody). A new holder starts a new run.
func set_carrier(player: int) -> void:
	if player == carrier:
		return
	carrier = player
	held_sec = 0.0
	_carry_bank = 0.0


## Points per second for a run that has lasted held seconds.
func carry_rate(held: float) -> float:
	return tuning.carry_points_per_sec \
			+ tuning.carry_ramp_per_sec * clampf(held, 0.0, tuning.carry_ramp_cap_sec)


## Advances the carrier's run. Whole points go on the board as they add up.
## Returns the points awarded this step.
func advance_carry(delta: float) -> int:
	if carrier < 0 or carrier >= scores.size() or delta <= 0.0:
		return 0
	_carry_bank += carry_rate(held_sec) * delta
	held_sec += delta
	var whole := floori(_carry_bank)
	if whole <= 0:
		return 0
	_carry_bank -= whole
	scores[carrier] += whole
	return whole


## The hitter brought the carrier down. outcome is a Tackle.Outcome, tier a
## HitTier.Tier (-1 when none landed). Returns the points.
func record_down(hitter: int, outcome: int, tier: int, wall_slam := false) -> int:
	var pts := tuning.points_big_hit if outcome == Tackle.Outcome.BIG_HIT else tuning.points_wrap
	if tier >= 0 and tier < tuning.points_by_tier.size():
		pts += tuning.points_by_tier[tier]
	if wall_slam:
		pts += tuning.points_wall_slam
	var key := &"HUD_CRUSH_EVT_BIG_HIT" if outcome == Tackle.Outcome.BIG_HIT else &"HUD_CRUSH_EVT_TACKLE"
	if wall_slam:
		key = &"HUD_CRUSH_EVT_WALL_SLAM"
	return _add(hitter, pts, key)


## The hitter knocked the ball loose (tackle fumble or strip).
func record_forced_fumble(hitter: int) -> int:
	return _add(hitter, tuning.points_forced_fumble, &"HUD_CRUSH_EVT_FUMBLE")


## The carrier beat a tackle; style when he did it with a style move.
func record_beat_tackle(player: int, style: bool) -> int:
	var pts := float(tuning.points_beat_tackle) * (tuning.style_beat_multiplier if style else 1.0)
	return _add(player, roundi(pts), &"HUD_CRUSH_EVT_STYLE_ESCAPE" if style else &"HUD_CRUSH_EVT_ESCAPE")


## Player indices from best to worst score. Ties keep the lower index first.
func standings() -> Array[int]:
	var order: Array[int] = []
	for i in scores.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return scores[a] > scores[b] or (scores[a] == scores[b] and a < b))
	return order


## 1-based place of a player (players tied on score share the better place).
func place_of(player: int) -> int:
	if player < 0 or player >= scores.size():
		return 0
	var better := 0
	for s in scores:
		if s > scores[player]:
			better += 1
	return better + 1


func _add(player: int, pts: int, key: StringName) -> int:
	if player < 0 or player >= scores.size() or pts <= 0:
		return 0
	scores[player] += pts
	scored.emit(player, pts, key)
	return pts
