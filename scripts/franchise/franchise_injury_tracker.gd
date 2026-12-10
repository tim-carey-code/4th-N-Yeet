# Optional multi-week injury & rehab tracker for Franchise (issue #360).
# Keyed by jersey int, JSON-safe, deterministic with seeded RNG.
class_name FranchiseInjuryTracker
extends RefCounted

enum Status { HEALTHY, BRUISED, OUT }

const DEFAULT_TUNING := preload("res://data/franchise/injury_tuning.tres")

var tuning: FranchiseInjuryTuning
## jersey (int) -> {status: Status, weeks_left: int, label: String}
var entries: Dictionary = {}


func _init(p_tuning: FranchiseInjuryTuning = DEFAULT_TUNING) -> void:
	tuning = p_tuning if p_tuning != null else DEFAULT_TUNING


func status_of(jersey: int) -> Status:
	if not entries.has(jersey):
		return Status.HEALTHY
	return int((entries[jersey] as Dictionary).get("status", Status.HEALTHY)) as Status


func weeks_left(jersey: int) -> int:
	if not entries.has(jersey):
		return 0
	return int((entries[jersey] as Dictionary).get("weeks_left", 0))


func is_available(jersey: int) -> bool:
	return status_of(jersey) != Status.OUT


func rating_penalty(jersey: int) -> int:
	return tuning.bruised_rating_penalty if status_of(jersey) == Status.BRUISED else 0


func injure(jersey: int, status: Status, weeks: int, label := "Sprained Ankle") -> void:
	if status == Status.HEALTHY or weeks <= 0:
		entries.erase(jersey)
		return
	entries[jersey] = {"status": status, "weeks_left": weeks, "label": label}


## Seeded post-game injury roll across active starters. Returns newly injured jerseys.
func roll_post_game(starters: Array[int], rng: RandomNumberGenerator) -> Array[int]:
	var hurt: Array[int] = []
	if tuning == null or not tuning.enabled or rng == null:
		return hurt
	for jersey: int in starters:
		if not is_available(jersey):
			continue
		if rng.randf() < tuning.base_injury_chance_per_game:
			var roll := rng.randf()
			if roll < 0.5:
				injure(jersey, Status.BRUISED, tuning.minor_weeks_out, "Bruised Ribs")
			elif roll < 0.85:
				injure(jersey, Status.OUT, tuning.moderate_weeks_out, "Hamstring Pull")
			else:
				injure(jersey, Status.OUT, tuning.major_weeks_out, "High Ankle Sprain")
			hurt.append(jersey)
	return hurt


## Decrements recovery timers by 1 week; clears recovered players.
func advance_week() -> Array[int]:
	var recovered: Array[int] = []
	for jersey in entries.keys():
		var e: Dictionary = entries[jersey]
		var left := int(e.get("weeks_left", 0)) - 1
		if left <= 0:
			entries.erase(jersey)
			recovered.append(int(jersey))
		else:
			e["weeks_left"] = left
			entries[jersey] = e
	return recovered


func clear_all() -> void:
	entries.clear()


func to_dict() -> Dictionary:
	var out := {}
	for j in entries:
		out[str(j)] = (entries[j] as Dictionary).duplicate()
	return out


static func from_dict(d: Dictionary, p_tuning: FranchiseInjuryTuning = DEFAULT_TUNING) -> FranchiseInjuryTracker:
	var t := FranchiseInjuryTracker.new(p_tuning)
	for k in d:
		var v: Variant = d[k]
		if v is Dictionary:
			var status := int((v as Dictionary).get("status", Status.HEALTHY)) as Status
			var weeks := int((v as Dictionary).get("weeks_left", 0))
			var label := str((v as Dictionary).get("label", ""))
			t.injure(int(str(k)), status, weeks, label)
	return t
