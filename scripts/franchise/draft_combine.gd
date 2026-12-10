# Deterministic Draft Combine Measurables & Standouts generator (issue #363).
# Derives 40-yard dash (s), vertical jump (in), 20-yd shuttle (s), and bench
# press reps from a Prospect's ratings + seeded noise without ever leaking exact
# hidden `potential`.
class_name DraftCombine
extends RefCounted


static func evaluate(prospect: FranchiseProspects.Prospect, seed_value: int = 1) -> Dictionary:
	if prospect == null:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, prospect.id])
	var spd := float(prospect.ratings.get("speed", 70))
	var acc := float(prospect.ratings.get("acceleration", 70))
	var agi := float(prospect.ratings.get("agility", 70))
	var jmp := float(prospect.ratings.get("jumping", 70))
	var str_r := float(prospect.ratings.get("strength", 70))

	var forty_s := snappedf(clampf(5.15 - (spd - 50.0) * 0.015 - (acc - 50.0) * 0.004 + rng.randf_range(-0.06, 0.06), 4.22, 5.45), 0.01)
	var vert_in := snappedf(clampf(28.0 + (jmp - 50.0) * 0.30 + rng.randf_range(-1.5, 1.5), 24.0, 46.0), 0.5)
	var shuttle_s := snappedf(clampf(4.55 - (agi - 50.0) * 0.012 + rng.randf_range(-0.06, 0.06), 3.85, 4.95), 0.01)
	var bench_reps := clampi(roundi(14.0 + (str_r - 50.0) * 0.45 + rng.randf_range(-2.0, 2.0)), 6, 42)
	var badge := _standout_badge(forty_s, vert_in, shuttle_s, bench_reps)
	return {
		"prospect_id": prospect.id,
		"forty_s": forty_s,
		"vertical_in": vert_in,
		"shuttle_s": shuttle_s,
		"bench_reps": bench_reps,
		"standout": badge,
	}


static func evaluate_pool(pool: Array[FranchiseProspects.Prospect], seed_value: int = 1) -> Dictionary:
	var out := {}
	for p in pool:
		if p != null:
			out[p.id] = evaluate(p, seed_value)
	return out


static func _standout_badge(forty_s: float, vert_in: float, shuttle_s: float, bench_reps: int) -> StringName:
	if forty_s <= 4.38:
		return &"BURNER"
	if vert_in >= 39.0:
		return &"SKY_HIGH"
	if shuttle_s <= 4.02:
		return &"ANKLE_BREAKER"
	if bench_reps >= 29:
		return &"POWERHOUSE"
	return &""
