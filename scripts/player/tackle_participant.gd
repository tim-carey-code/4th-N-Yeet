# One player's physical and rating inputs to a tackle contest (issue #21).
# Pure data so Tackle.resolve_contest() can be called from live gameplay,
# unit tests, and headless AI-vs-AI sims without scene nodes.
class_name TackleParticipant
extends RefCounted

## Kilograms in one pound. Unit conversion, not a tuning value.
const LB_TO_KG: float = 0.45359237

## Player mass in kilograms (docs/gdd/08: 160 to 330 lb).
var mass_kg: float = 95.0
## Current movement speed in m/s (docs/gdd/04: 6.5 to 9.0 m/s, 1.2x turbo).
var speed_mps: float = 0.0
## Carrier ratings (0 to 100, docs/gdd/08).
var break_tackle: float = 50.0
var strength: float = 50.0
## Tackler ratings (0 to 100, docs/gdd/08).
var tackling: float = 50.0
var hit_power: float = 50.0


static func lb_to_kg(pounds: float) -> float:
	return pounds * LB_TO_KG


## Linear momentum magnitude (mass x speed) in kg * m/s.
func momentum() -> float:
	return maxf(mass_kg, 0.0) * maxf(speed_mps, 0.0)


static func create(mass_in_kg: float, speed: float, p_break_tackle: float = 50.0,
		p_strength: float = 50.0, p_tackling: float = 50.0, p_hit_power: float = 50.0) -> TackleParticipant:
	var p := TackleParticipant.new()
	p.mass_kg = mass_in_kg
	p.speed_mps = speed
	p.break_tackle = p_break_tackle
	p.strength = p_strength
	p.tackling = p_tackling
	p.hit_power = p_hit_power
	return p
