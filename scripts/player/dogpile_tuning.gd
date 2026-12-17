# Tuning for Dogpile (Haymaker, arcade feel): after a tackle, nearby defenders
# run in and dive onto the downed carrier, and his teammates jog over to the
# pile. Values live in data/players/dogpile_tuning.tres; every number there is
# a first GUESS for the game-designer to tune by feel.
class_name DogpileTuning
extends Resource

## Off: nobody piles on after the whistle.
@export var enabled: bool = false
## Defenders (and teammates) within this many metres of the downed carrier come over.
@export var radius_m: float = 0.0
## Most defenders who dive on the pile (the tackler and anyone already on a
## grab's pile are not counted; they are already there).
@export var max_divers: int = 0
## A diver leaves his feet when he is this close to the carrier (metres): about
## the length of a dive lunge, so he lands on the pile.
@export var dive_from_m: float = 0.0
## Divers aim at slots on a ring this far around the carrier (metres), spread
## evenly, so they land around the pile instead of on one spot.
@export var slot_radius_m: float = 0.0
## Each diver waits a random 0 to this many seconds in range before he dives, so
## they don't all leave their feet on the same frame.
@export var dive_stagger_s: float = 0.0
## Most of the carrier's teammates who jog over to the pile.
@export var max_crowd: int = 0
## Teammates stop this far from the carrier (metres), standing over the pile.
@export var crowd_stop_m: float = 0.0
## Extra seconds the whistle hold lasts when a dogpile forms, so the dives land
## on camera.
@export var extra_hold_s: float = 0.0


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for v: float in [radius_m, dive_from_m, crowd_stop_m, extra_hold_s, slot_radius_m, dive_stagger_s]:
		if not is_finite(v) or v < 0.0:
			errors.append("dogpile distances and times must be finite and not negative")
	if max_divers < 0 or max_crowd < 0:
		errors.append("dogpile counts cannot be negative")
	if enabled and radius_m <= 0.0:
		errors.append("radius_m must be positive when dogpiles are on")
	return errors
