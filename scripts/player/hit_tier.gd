# Hit-size tiers (issue #470, docs/gdd/05 and 11): how hard a tackle landed, from
# closing speed, the tackler's advantage and the outcome. Pure and node-free, so
# the juice (hit-stop, shake), the sounds and the tests all read the same answer.
class_name HitTier
extends RefCounted

enum Tier { LIGHT, SOLID, HEAVY, MONSTER }
const COUNT := 4


## The tier of a tackle that put the carrier down. `closing_speed_mps` is how
## fast the two bodies met, `advantage` the tackler's edge in [-1, 1] (see
## Tackle.tackler_advantage). A WRAP is capped at wrap_max_tier, a BIG_HIT never
## reads below big_hit_min_tier. Other outcomes are LIGHT.
static func classify(closing_speed_mps: float, advantage: float, outcome: int,
		t: HitTierTuning) -> Tier:
	if t == null or t.tier_min_closing_mps.size() != 3:
		return Tier.LIGHT
	var effective := closing_speed_mps + clampf(advantage, -1.0, 1.0) * t.advantage_bonus_mps
	var tier := Tier.LIGHT
	for i in 3:
		if effective >= t.tier_min_closing_mps[i]:
			tier = (i + 1) as Tier
	if outcome == Tackle.Outcome.WRAP:
		tier = mini(tier, t.wrap_max_tier) as Tier
	elif outcome == Tackle.Outcome.BIG_HIT:
		tier = maxi(tier, t.big_hit_min_tier) as Tier
	elif not (outcome == Tackle.Outcome.WALL_PIN):
		return Tier.LIGHT
	return tier


## How fast two bodies meet, in m/s: the size of their relative velocity when both
## are moving bodies, else the sum of the contest speeds (the best we know).
static func closing_speed(carrier_node: Variant, tackler_node: Variant,
		carrier_speed_mps: float, tackler_speed_mps: float) -> float:
	var a := carrier_node as CharacterBody3D
	var b := tackler_node as CharacterBody3D
	if a != null and b != null:
		var rel := Vector2(b.velocity.x - a.velocity.x, b.velocity.z - a.velocity.z)
		return rel.length()
	return maxf(carrier_speed_mps, 0.0) + maxf(tackler_speed_mps, 0.0)


## The tier of a grab's first contact (tackle feel): how hard the two bodies met
## when the wrap grabbed him, read as a wrap. Juice and sound use it so the hit
## lands when the arms do, not when the grab ends.
static func grab_contact_tier(carrier_node: Variant, tackler_node: Variant, t: HitTierTuning) -> Tier:
	return classify(closing_speed(carrier_node, tackler_node, 0.0, 0.0), 0.0, Tackle.Outcome.WRAP, t)
