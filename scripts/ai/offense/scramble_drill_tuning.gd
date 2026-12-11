# Scramble-drill "Get Open" tuning (issue #474): how a receiver finds open grass
# once his route is over or the QB leaves the pocket. Off unless `enabled`; the
# data file is data/difficulty/scramble_drill_default.tres (numbers are guesses
# for the game-designer). Distances are yards.
class_name ScrambleDrillTuning
extends Resource

## Turns the drill on. Off, a receiver behaves exactly as before.
@export var enabled: bool = false
## How far from himself a receiver looks for a spot, per retarget.
@export var reach_yd: float = 0.0
## Spots tried per retarget, spread evenly around him (at least 4).
@export var candidate_count: int = 0
## A spot, and the run to it, must stay this far from every defender when any spot can.
@export var defender_clearance_yd: float = 0.0
## Spots stay this far inside the sidelines.
@export var sideline_margin_yd: float = 0.0
## A receiver this far past the line or more counts as deep.
@export var deep_depth_yd: float = 0.0
## A short receiver stays within this distance of the QB.
@export var qb_tether_yd: float = 0.0
## Seconds between retargets for an average (50) awareness receiver.
@export var reaction_s: float = 0.0
## How much awareness changes that: at 0 the wait grows by this share, at 100 it shrinks by it (0 to 1).
@export_range(0.0, 1.0) var awareness_scale: float = 0.0
## Weight of the QB-relative move (deep: cross against him, short: mirror him) against openness.
@export var qb_move_weight: float = 0.0
## Weight of space around the spot (distance to the nearest defender, capped at the clearance).
@export var open_weight: float = 0.0
## Deep receivers: weight of working back toward the nearer sideline.
@export var sideline_weight: float = 0.0
## Distance, in yards, at which a receiver counts as having reached his spot.
@export var arrival_yd: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["reach_yd", "defender_clearance_yd", "deep_depth_yd", "qb_tether_yd",
			"reaction_s", "arrival_yd"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0 or (enabled and v <= 0.0):
			errors.append("%s must be finite, and positive while the drill is on" % key)
	for key: String in ["sideline_margin_yd", "qb_move_weight", "open_weight", "sideline_weight"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and 0 or more" % key)
	if candidate_count < 0 or (enabled and candidate_count < 4):
		errors.append("candidate_count must be at least 4 while the drill is on")
	if enabled and open_weight + qb_move_weight + sideline_weight <= 0.0:
		errors.append("at least one scoring weight must be positive while the drill is on")
	if not is_finite(awareness_scale) or awareness_scale < 0.0 or awareness_scale > 1.0:
		errors.append("awareness_scale must be between 0 and 1")
	return errors


## Seconds until this receiver looks again: reaction_s, faster for a high
## awareness rating (0 to 100) and slower for a low one.
func reaction_for(awareness: float) -> float:
	var share := clampf(awareness, 0.0, 100.0) / 100.0
	return maxf(reaction_s * lerpf(1.0 + awareness_scale, 1.0 - awareness_scale, share), 0.05)
