# Tuning for ContactPop (Haymaker, exaggerated contact): how hard bodies squash and
# stretch on a hit and how big the impact burst is, per hit tier (LIGHT, SOLID,
# HEAVY, MONSTER). Values live in data/match/contact_pop_tuning.tres; every number
# there is a first GUESS for Tim's playtest.
class_name ContactPopTuning
extends Resource

## Off: no squash, stretch or burst.
@export var enabled: bool = false
## How far the hit body squashes, per tier: 0.2 = 20% shorter and 20% wider.
@export var squash: Array[float] = [0.0, 0.0, 0.0, 0.0]
## How far the hitter stretches, per tier (taller and thinner), as he drives in.
@export var stretch: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Seconds the body takes to spring back (with an overshoot), per tier.
@export var spring_s: Array[float] = [0.2, 0.2, 0.2, 0.2]
## Share of the tier's squash a block gets (blocks pop smaller than tackles).
@export_range(0.0, 1.0) var block_scale: float = 0.0
## Squash on a grab (the first wrap-up), as a share of the LIGHT tier.
@export_range(0.0, 2.0) var grab_scale: float = 0.0
## A carrier who breaks a tackle stretches tall by this; the bounced tackler squashes by it.
@export_range(0.0, 0.5) var broken_tackle_pop: float = 0.0
## Impact burst particles per tier (0 = none).
@export var burst_amount: Array[int] = [0, 0, 0, 0]
## Speed the burst flies out at, per tier (m/s).
@export var burst_speed_mps: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Height of the burst above the turf (metres): about chest height.
@export var burst_height_m: float = 1.0
@export var burst_lifetime_s: float = 0.45
@export var burst_size_m: float = 0.14
@export var burst_color: Color = Color(1.0, 0.95, 0.8, 0.9)


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for arr: Array in [squash, stretch, spring_s, burst_amount, burst_speed_mps]:
		if arr.size() != HitTier.COUNT:
			errors.append("every per-tier list needs %d entries" % HitTier.COUNT)
			return errors
	for i in HitTier.COUNT:
		if squash[i] < 0.0 or squash[i] > 0.6 or stretch[i] < 0.0 or stretch[i] > 0.6:
			errors.append("squash and stretch must be 0 to 0.6")
		if spring_s[i] <= 0.0:
			errors.append("spring_s must be positive")
		if burst_amount[i] < 0 or burst_speed_mps[i] < 0.0:
			errors.append("burst amount and speed cannot be negative")
	if burst_lifetime_s <= 0.0 or burst_size_m <= 0.0:
		errors.append("burst lifetime and size must be positive")
	return errors
