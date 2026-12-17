# Tuning for laterals and loose balls (issue #31, docs/gdd/03 and 04).
# Starting values for the game-designer; every number lives in
# data/rules/lateral_tuning.tres.
class_name LateralTuning
extends Resource

## The most slack "level" can have, in meters: more would allow forward pitches.
const MAX_LEVEL_TOLERANCE_M := 0.5

@export_group("Pitch")
## Farthest teammate a lateral can go to, in meters.
@export var max_range_m: float = 12.0
## Horizontal pitch speed in m/s before lifting the arc to its minimum height.
@export var pitch_speed_mps: float = 10.0
## Minimum height gained above the release point, in meters.
@export var pitch_min_rise_m: float = 1.3
## Scatter radius at max_range_m, in meters. Short pitches scale down linearly.
@export var pitch_scatter_m: float = 1.8
## Multiplies scatter when an opponent is inside ai_threat_radius_m.
@export var pitch_pressure_multiplier: float = 1.5
## How far ahead of the carrier (toward the goal he attacks) a teammate can be
## and still count as level, in meters. 0 means level or behind only.
@export var level_tolerance_m: float = 0.0

@export_group("Catch")
## Chance to catch a lateral at Catching 0 (0 to 1).
@export_range(0.0, 1.0) var catch_base: float = 0.70
## Extra catch chance at Catching 100 (0 to 1).
@export_range(0.0, 1.0) var catch_rating_weight: float = 0.20

## Pitch rework (#867). A pitch that passes within this many meters (flat) of
## its teammate's hands, late in its flight, is played there, so a runner who
## outruns or overruns the aim point still meets it. 0 turns it off.
@export var pitch_hands_reach_m: float = 0.0
## How far from where the pitch comes down (flat, meters) the teammate can still
## reach it. 0 uses the ball's catch_radius_m (the old rule).
@export var pitch_arrival_reach_m: float = 0.0

@export_group("Loose ball")
## Bounce of the loose ball's physics material (0 to 1). GDD 04: high bounce.
@export_range(0.0, 1.0) var loose_bounce: float = 0.6
## Friction of the loose ball's physics material (0 to 1).
@export_range(0.0, 1.0) var loose_friction: float = 0.5
## Mass of the loose ball, in kilograms.
@export var loose_mass_kg: float = 0.42
## GUESS (tune by feel, #547): linear damping of the loose ball, per second (0 = none).
@export var loose_linear_damp: float = 0.15
## GUESS: angular damping of the loose ball, per second. Stops endless rolling spin.
@export var loose_angular_damp: float = 0.8
## GUESS: a loose ball touching the ground and slower than this, in m/s, comes to rest and stays still.
@export var loose_rest_speed_mps: float = 0.25
## GUESS: a loose ball hitting the ground slower than this, in m/s, does not rebound.
@export var loose_bounce_gate_mps: float = 1.0
## Maximum lateral/upward oblong football bounce kick speed (m/s) on turf impact (0 = off).
@export var oblong_bounce_kick_mps: float = 0.0
## Share of the pitch's velocity a dropped lateral keeps when it comes loose.
@export_range(0.0, 1.0) var drop_speed_keep: float = 0.65
## How close (flat) a player must be to a loose ball to pick it up, in meters.
@export var recover_radius_m: float = 1.0
## A loose ball higher than this can't be picked up yet, in meters.
@export var recover_height_m: float = 1.0
## GUESS (#556, playtest to tune): share of a passing runner's flat velocity added to
## a loose ball on a brush. 0 turns the feature off (default).
@export_range(0.0, 1.0) var runner_nudge_factor: float = 0.0
## GUESS: a runner must be at least this fast to nudge the loose ball, in m/s.
@export var runner_nudge_min_speed_mps: float = 5.0
## GUESS: how close (flat) a runner must pass to nudge the loose ball, in meters.
## Inside recover_radius_m the runner picks the ball up instead.
@export var runner_nudge_radius_m: float = 1.6

@export_group("AI")
## Distance in meters at which an opponent pressures the pitch and prompts AI to pitch.
@export var ai_threat_radius_m: float = 2.5
## Chance an AI carrier pitches when threatened, per decision (0 to 1).
@export_range(0.0, 1.0) var ai_lateral_chance: float = 0.35
## Seconds between an AI carrier's lateral decisions.
@export var ai_decision_interval_s: float = 0.5
## Haymaker: a CPU carrier held in a grab pitches with this chance (once per grab),
## between ai_grab_lateral_min_s and ai_grab_lateral_max_s into the grab, when a
## teammate can take it.
@export_range(0.0, 1.0) var ai_grab_lateral_chance: float = 0.0
@export var ai_grab_lateral_min_s: float = 0.15
@export var ai_grab_lateral_max_s: float = 0.45

@export_group("Designed Toss")
## GUESS (game-designer to confirm, #384): every number in this group is a first pass.
## Base clean-catch chance on a designed toss sweep pitch (0..1; ~1.0 by default).
@export_range(0.0, 1.0) var toss_catch_base: float = 1.0
## QB throw_accuracy at or below this threshold introduces pitch mishandle risk.
@export var toss_low_accuracy_threshold: int = 50
## Maximum extra mishandle chance when QB throw_accuracy <= threshold (0..1).
@export_range(0.0, 1.0) var toss_low_accuracy_penalty: float = 0.10
## Extra mishandle chance when the defense has an active Yeet Meter (0..1, 1-5%).
@export_range(0.0, 1.0) var toss_defense_yeet_penalty: float = 0.03
## GUESS: seconds to lead the swinging RB when aiming a designed toss pitch.
@export var toss_lead_time_s: float = 0.22
## GUESS (game-designer to tune): the most a pitch leads a running teammate, in seconds of
## his run. The ball is aimed where he will be when it arrives, up to this long ahead of him.
## 0 turns the lead off and aims at where he is now.
@export var lead_max_time_s: float = 1.5
## GUESS (game-designer to tune): the most a pitch may land upfield of where it was thrown
## from, in metres, when the carrier is running upfield. 0 keeps "never forward of the
## release point".
@export var max_forward_allow_m: float = 4.0
## GUESS: a designed toss catch counts within catch_radius_m times this (1 to 3),
## since the runner is moving at speed when the ball arrives.
@export var toss_reach_multiplier: float = 1.6


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["max_range_m", "pitch_speed_mps", "loose_mass_kg", "recover_radius_m",
			"recover_height_m", "ai_threat_radius_m", "ai_decision_interval_s"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	if ai_grab_lateral_min_s < 0.0 or ai_grab_lateral_max_s < ai_grab_lateral_min_s:
		errors.append("ai_grab_lateral_min_s must be >= 0 and not above ai_grab_lateral_max_s")
	for key: String in ["loose_linear_damp", "loose_angular_damp", "loose_rest_speed_mps",
			"loose_bounce_gate_mps", "oblong_bounce_kick_mps"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and nonnegative" % key)
	if not is_finite(pitch_min_rise_m) or pitch_min_rise_m < 0.0:
		errors.append("pitch_min_rise_m must be finite and nonnegative")
	if not is_finite(pitch_scatter_m) or pitch_scatter_m < 0.0:
		errors.append("pitch_scatter_m must be finite and nonnegative")
	if not is_finite(pitch_pressure_multiplier) or pitch_pressure_multiplier < 1.0:
		errors.append("pitch_pressure_multiplier must be finite and at least 1")
	# GDD 03: never forward. A little slack for "level" only.
	if level_tolerance_m < 0.0 or level_tolerance_m > MAX_LEVEL_TOLERANCE_M:
		errors.append("level_tolerance_m must be between 0 and %s" % MAX_LEVEL_TOLERANCE_M)
	for key: String in ["catch_base", "catch_rating_weight", "loose_bounce", "loose_friction",
			"drop_speed_keep", "ai_lateral_chance"]:
		var v := float(get(key))
		if v < 0.0 or v > 1.0:
			errors.append("%s must be between 0 and 1" % key)
	if catch_base + catch_rating_weight > 1.0:
		errors.append("catch_base + catch_rating_weight must be 1 or less")
	if toss_catch_base < 0.0 or toss_catch_base > 1.0:
		errors.append("toss_catch_base must be between 0 and 1")
	# Issue #384: low-accuracy risk is capped at 10%, defense Yeet risk is 1 to 5%.
	if toss_low_accuracy_penalty < 0.0 or toss_low_accuracy_penalty > 0.10:
		errors.append("toss_low_accuracy_penalty must be between 0 and 0.10")
	if toss_defense_yeet_penalty < 0.01 or toss_defense_yeet_penalty > 0.05:
		errors.append("toss_defense_yeet_penalty must be between 0.01 and 0.05")
	if not is_finite(toss_reach_multiplier) or toss_reach_multiplier < 1.0 or toss_reach_multiplier > 3.0:
		errors.append("toss_reach_multiplier must be between 1 and 3")
	if toss_low_accuracy_threshold < 0 or toss_low_accuracy_threshold > 99:
		errors.append("toss_low_accuracy_threshold must be between 0 and 99")
	if runner_nudge_factor < 0.0 or runner_nudge_factor > 1.0:
		errors.append("runner_nudge_factor must be between 0 and 1")
	if not is_finite(runner_nudge_min_speed_mps) or runner_nudge_min_speed_mps < 0.0:
		errors.append("runner_nudge_min_speed_mps must be finite and nonnegative")
	if not is_finite(runner_nudge_radius_m) or runner_nudge_radius_m <= 0.0:
		errors.append("runner_nudge_radius_m must be positive")
	if not is_finite(toss_lead_time_s) or toss_lead_time_s < 0.0:
		errors.append("toss_lead_time_s must be finite and nonnegative")
	if not is_finite(max_forward_allow_m) or max_forward_allow_m < 0.0:
		errors.append("max_forward_allow_m must be finite and nonnegative")
	if not is_finite(lead_max_time_s) or lead_max_time_s < 0.0:
		errors.append("lead_max_time_s must be finite and nonnegative")
	return errors
