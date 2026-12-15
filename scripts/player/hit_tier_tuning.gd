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
## Peak opacity (0 to 1) of the white screen flash per tier (#785). 0 is no flash.
## It fades out over PresentationJuiceTuning.flash_sec and is off with screen shake.
@export var flash_alpha: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

@export_group("Hit cam (slow-mo and camera punch-in, #472)")
## Hits at this tier or above get the slow-mo and punch-in (HitTier.Tier value).
@export var hit_cam_min_tier: int = 0
## Engine.time_scale during the slow-mo, which starts when the hit-stop ends.
@export_range(0.05, 1.0) var slow_mo_scale: float = 0.0
## Real seconds the slow-mo lasts.
@export var slow_mo_sec: float = 0.0
## How far the field of view narrows at the peak of the punch-in, in degrees.
@export var punch_in_fov_deg: float = 0.0
## Real seconds to reach the peak, and to ease back to the normal framing.
@export var punch_in_in_sec: float = 0.0
@export var punch_in_ease_sec: float = 0.0
## The slow-mo and punch-in can fire again only after this many more plays have
## started (0 means every qualifying hit). A guess: needs a CEO call.
@export var hit_cam_cooldown_plays: int = 0

@export_group("Hit tiers")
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
	for key: String in ["hit_stop_sec", "shake_m", "flash_alpha"]:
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
	for i in mini(flash_alpha.size(), HitTier.COUNT):
		if flash_alpha[i] > 1.0:
			errors.append("flash_alpha cannot be above 1")
			break
	for key: String in ["wrap_max_tier", "big_hit_min_tier", "sack_tier"]:
		if int(get(key)) < 0 or int(get(key)) >= HitTier.COUNT:
			errors.append("%s is not a tier" % key)
	if hit_cam_min_tier < 0 or hit_cam_min_tier >= HitTier.COUNT:
		errors.append("hit_cam_min_tier is not a tier")
	for key: String in ["slow_mo_sec", "punch_in_in_sec", "punch_in_ease_sec"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	if slow_mo_scale < 0.01 or slow_mo_scale > 1.0:
		errors.append("slow_mo_scale must be between 0.01 and 1")
	if punch_in_fov_deg < 0.0 or punch_in_fov_deg > 30.0:
		errors.append("punch_in_fov_deg must be between 0 and 30")
	if hit_cam_cooldown_plays < 0:
		errors.append("hit_cam_cooldown_plays cannot be negative")
	if advantage_bonus_mps < 0.0:
		errors.append("advantage_bonus_mps cannot be negative")
	return errors
