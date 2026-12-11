# Tuning for hit-size tiers (issue #470): where LIGHT, SOLID, HEAVY and MONSTER
# start, and how much hit-stop and camera shake each one gets. Values live in
# data/match/hit_tier_tuning.tres. EVERY number in that file is a first GUESS for
# the game-designer to tune by feel. Script defaults are 0.0 on purpose, so a
# missing field in the data shows up in validate().
class_name HitTierTuning
extends Resource

## Closing speed (m/s) at which a hit becomes SOLID, HEAVY and MONSTER. LIGHT is
## everything below the first value. Must rise.
@export var tier_min_closing_mps: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0])
## Closing speed added per +1.0 of tackler advantage (negative advantage takes
## away), so a mismatch reads as a bigger or smaller hit.
@export var advantage_bonus_mps: float = 0.0
## A wrap never reads above this tier (HitTier.Tier value). A wrap is a grab.
@export var wrap_max_tier: int = 0
## A big hit never reads below this tier (HitTier.Tier value).
@export var big_hit_min_tier: int = 0
## Real seconds of hit-stop per tier: LIGHT, SOLID, HEAVY, MONSTER.
@export var hit_stop_sec: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
## Peak camera shake in meters per tier.
@export var shake_m: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
## Tier a sack counts as for hit-stop and shake (HitTier.Tier value).
@export var sack_tier: int = 0


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if tier_min_closing_mps.size() != 3:
		errors.append("tier_min_closing_mps needs 3 values")
	else:
		if tier_min_closing_mps[0] <= 0.0:
			errors.append("tier_min_closing_mps must be positive")
		for i in 2:
			if tier_min_closing_mps[i + 1] <= tier_min_closing_mps[i]:
				errors.append("tier_min_closing_mps must rise")
	for key: String in ["hit_stop_sec", "shake_m"]:
		var values: PackedFloat32Array = get(key)
		if values.size() != HitTier.COUNT:
			errors.append("%s needs %d values" % [key, HitTier.COUNT])
			continue
		for i in HitTier.COUNT:
			if values[i] <= 0.0 and key == "hit_stop_sec":
				errors.append("hit_stop_sec must be positive")
				break
			if values[i] < 0.0:
				errors.append("%s cannot be negative" % key)
				break
		for i in HitTier.COUNT - 1:
			if values[i + 1] < values[i]:
				errors.append("%s must not fall as the tier rises" % key)
				break
	for key: String in ["wrap_max_tier", "big_hit_min_tier", "sack_tier"]:
		if int(get(key)) < 0 or int(get(key)) >= HitTier.COUNT:
			errors.append("%s is not a tier" % key)
	if advantage_bonus_mps < 0.0:
		errors.append("advantage_bonus_mps cannot be negative")
	return errors
