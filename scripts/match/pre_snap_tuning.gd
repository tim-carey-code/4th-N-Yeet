# Pre-snap audibles, flip play and the line of scrimmage clamp (issue #165,
# docs/gdd/05 and docs/gdd/06). Values live in data/match/pre_snap_tuning.tres.
class_name PreSnapTuning
extends Resource

@export_group("Audibles")
## The saved offensive audibles, in strip order (GDD 06 defaults: Slant Flat,
## Inside Zone, HB Screen, Four Verts). Only the ones in the playbook are offered.
@export var offense_audibles: Array[Play] = []
## The saved defensive audibles (GDD 06 defaults: Cover 1 Man, Cover 3,
## Cover 0 All Out, Prevent).
@export var defense_audibles: Array[Play] = []
## Most plays on the audible strip (GDD 06: 4 per side).
@export_range(1, 8) var audible_count: int = 4

@export_group("Line of scrimmage")
## Closest a defender may stand to the line of scrimmage before the snap, in
## yards (the neutral zone). GUESS: 1 yd, the depth of the shallowest defensive
## formation slot, so nobody lined up is moved by it.
@export_range(0.0, 5.0) var los_gap_yd: float = 1.0
## Closest an offensive player may stand to the line of scrimmage before the
## snap, in yards behind the line (issue #235). GUESS: 0 yd, so linemen set on
## the line itself but nobody crosses it.
@export_range(0.0, 5.0) var offense_los_gap_yd: float = 0.0

@export_group("HUD")
## How long the "FLIPPED" / "AUDIBLE" callout stays on screen, in seconds.
@export_range(0.1, 5.0) var callout_s: float = 1.5


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for p: Play in offense_audibles:
		if p == null or not p.is_offense():
			errors.append("offense_audibles holds a missing or non-offense play")
	for p: Play in defense_audibles:
		if p == null or p.is_offense():
			errors.append("defense_audibles holds a missing or offense play")
	if audible_count < 1:
		errors.append("audible_count must be at least 1")
	if los_gap_yd < 0.0:
		errors.append("los_gap_yd must not be negative")
	if offense_los_gap_yd < 0.0:
		errors.append("offense_los_gap_yd must not be negative")
	return errors
