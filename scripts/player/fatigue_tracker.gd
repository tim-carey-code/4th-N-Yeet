# Game-long player fatigue and 40% auto-sub tracker (issue #354, GDD 05).
# Pure RefCounted, roster-size agnostic (7v7 or 11v11), deterministic:
# - Tracks energy (1.0 fresh down to 0.0 exhausted) per roster index.
# - Heavy Turbo use drains energy during live play; low energy lowers top speed
#   and Turbo refill rate.
# - Bench players recover rapidly between plays; recommend_auto_subs() pairs
#   tired starters (< auto_sub_threshold) with the freshest bench players.
class_name FatigueTracker
extends RefCounted

const DEFAULT_TUNING := preload("res://data/players/fatigue_tuning.tres")

var tuning: FatigueTuning
var _energy: PackedFloat32Array = PackedFloat32Array()


func _init(roster_size: int = 10, p_tuning: FatigueTuning = DEFAULT_TUNING) -> void:
	tuning = p_tuning if p_tuning != null else DEFAULT_TUNING
	reset(roster_size)


func reset(roster_size: int = -1) -> void:
	var n := roster_size if roster_size >= 0 else _energy.size()
	_energy.resize(maxi(n, 0))
	_energy.fill(1.0)


func roster_count() -> int:
	return _energy.size()


## Current energy for roster index (1.0 fresh .. 0.0 exhausted).
func get_energy(index: int) -> float:
	if index < 0 or index >= _energy.size():
		return 1.0
	return _energy[index]


## Drains energy during live play while a player holds Turbo (stamina_rating
## 0..100 reduces drain slightly: 100 stamina = 0.75x drain, 50 = 1.0x).
func drain_turbo(index: int, delta: float, stamina_rating: float = 50.0) -> void:
	if index < 0 or index >= _energy.size() or delta <= 0.0 or tuning == null:
		return
	var stam_factor := clampf(1.0 - (stamina_rating - 50.0) / 200.0, 0.75, 1.25)
	_energy[index] = maxf(_energy[index] - tuning.turbo_fatigue_per_s * stam_factor * delta, 0.0)


## Applies end-of-play fatigue to on-field players and recovery to both groups.
func end_play(active_indices: Array[int], bench_indices: Array[int]) -> void:
	if tuning == null:
		return
	var net_active := tuning.on_field_recovery_per_play - tuning.base_play_fatigue
	for idx: int in active_indices:
		if idx >= 0 and idx < _energy.size():
			_energy[idx] = clampf(_energy[idx] + net_active, 0.0, 1.0)
	for idx: int in bench_indices:
		if idx >= 0 and idx < _energy.size():
			_energy[idx] = clampf(_energy[idx] + tuning.bench_recovery_per_play, 0.0, 1.0)


## Top-speed multiplier (min_speed_scale .. 1.0) from current energy.
func speed_scale(index: int) -> float:
	return _penalty_lerp(get_energy(index), tuning.min_speed_scale)


## Turbo-refill multiplier (min_turbo_refill_scale .. 1.0) from current energy.
func turbo_refill_scale(index: int) -> float:
	return _penalty_lerp(get_energy(index), tuning.min_turbo_refill_scale)


## Recommends auto-sub swaps [{out: int, in: int}] for any active player whose
## energy fell below auto_sub_threshold when a bench player is at least
## auto_sub_min_gain fresher. Pairs most tired starter with freshest bench.
func recommend_auto_subs(active_indices: Array[int], bench_indices: Array[int]) -> Array[Dictionary]:
	var swaps: Array[Dictionary] = []
	if tuning == null:
		return swaps
	var tired: Array[int] = []
	for idx: int in active_indices:
		if idx >= 0 and idx < _energy.size() and _energy[idx] < tuning.auto_sub_threshold:
			tired.append(idx)
	if tired.is_empty():
		return swaps
	tired.sort_custom(func(a: int, b: int) -> bool:
		return _energy[a] < _energy[b] if not is_equal_approx(_energy[a], _energy[b]) else a < b)
	var fresh: Array[int] = []
	for idx: int in bench_indices:
		if idx >= 0 and idx < _energy.size():
			fresh.append(idx)
	fresh.sort_custom(func(a: int, b: int) -> bool:
		return _energy[a] > _energy[b] if not is_equal_approx(_energy[a], _energy[b]) else a < b)
	var used_bench := 0
	for out_idx: int in tired:
		if used_bench >= fresh.size():
			break
		var in_idx := fresh[used_bench]
		if _energy[in_idx] - _energy[out_idx] >= tuning.auto_sub_min_gain:
			swaps.append({"out": out_idx, "in": in_idx})
			used_bench += 1
	return swaps


func _penalty_lerp(energy: float, min_scale: float) -> float:
	if tuning == null or tuning.penalty_threshold <= 0.0 or energy >= tuning.penalty_threshold:
		return 1.0
	var share := clampf(energy / tuning.penalty_threshold, 0.0, 1.0)
	return lerpf(min_scale, 1.0, share)
