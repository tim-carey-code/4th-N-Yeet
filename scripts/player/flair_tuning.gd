# Numbers for the arcade flair motions (issue #394): signature style runs, taunts and
# touchdown celebrations. All values are GUESSES for the designer to tune by eye.
# The game-designer/technical-artist own data/players/flair_tuning.tres.
class_name FlairTuning
extends Resource

@export_group("Style run (Turbo + Style held)")
## FlairPose.StyleRun values in the order bodies pick them (by roster index).
@export var style_run_order: Array[int] = []
## Seconds to blend into and out of a style run.
@export var style_run_blend_s: float = 0.0
## Through the legs: how far the body folds forward at the bottom of each stride, and
## how far it drops, in degrees and meters.
@export var through_legs_pitch_deg: float = 0.0
@export var through_legs_drop_m: float = 0.0
## Backwards: lean back in degrees (the body turns a half circle).
@export var backwards_lean_deg: float = 0.0
## Dance: hip sway in degrees and bounce in meters.
@export var dance_sway_deg: float = 0.0
@export var dance_bob_m: float = 0.0

@export_group("Taunt")
## FlairPose.Taunt values in the order bodies pick them.
@export var taunt_order: Array[int] = []
## High step: knee-drive bounce in meters. Chest thump: lean back in degrees.
@export var high_step_bob_m: float = 0.0
@export var chest_thump_pitch_deg: float = 0.0
## Ball spin: full turns over the taunt.
@export var ball_spin_turns: float = 0.0

@export_group("Touchdown celebration")
## FlairPose.Celebration values in the order bodies pick them.
@export var celebration_order: Array[int] = []
## How long one celebration plays; the match holds the next play call this long
## unless MatchSetup says otherwise.
@export var celebration_s: float = 0.0
## Spike: lunge pitch in degrees and drop in meters.
@export var spike_pitch_deg: float = 0.0
@export var spike_drop_m: float = 0.0
## Spike: seconds from the celebration start when the ball leaves the hand
## (the clip's release mark and ball.gd's drawn bounce share this number).
@export var spike_release_s: float = 0.9
## Backflip: hop height in meters. Arcade pose: lean back in degrees and roll in degrees.
@export var backflip_hop_m: float = 0.0
@export var arcade_pose_lean_deg: float = 0.0
@export var arcade_pose_roll_deg: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	_check_order(errors, "style_run_order", style_run_order, FlairPose.StyleRun.size())
	_check_order(errors, "taunt_order", taunt_order, FlairPose.Taunt.size())
	_check_order(errors, "celebration_order", celebration_order, FlairPose.Celebration.size())
	if style_run_blend_s <= 0.0 or celebration_s <= 0.0:
		errors.append("style_run_blend_s and celebration_s must be above 0")
	for pair: Array in [["through_legs_pitch_deg", through_legs_pitch_deg],
			["through_legs_drop_m", through_legs_drop_m], ["backwards_lean_deg", backwards_lean_deg],
			["dance_sway_deg", dance_sway_deg], ["dance_bob_m", dance_bob_m],
			["high_step_bob_m", high_step_bob_m], ["chest_thump_pitch_deg", chest_thump_pitch_deg],
			["ball_spin_turns", ball_spin_turns], ["spike_pitch_deg", spike_pitch_deg],
			["spike_drop_m", spike_drop_m], ["spike_release_s", spike_release_s],
			["backflip_hop_m", backflip_hop_m],
			["arcade_pose_lean_deg", arcade_pose_lean_deg], ["arcade_pose_roll_deg", arcade_pose_roll_deg]]:
		if float(pair[1]) < 0.0:
			errors.append("%s cannot be negative" % pair[0])
	return errors


static func _check_order(errors: PackedStringArray, field: String, order: Array[int], count: int) -> void:
	if order.is_empty():
		errors.append("%s needs at least one entry" % field)
	for id in order:
		if id < 0 or id >= count:
			errors.append("%s has an unknown value %d" % [field, id])
