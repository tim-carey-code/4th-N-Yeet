# Player movement and turbo values (issue #17). Starting values come from
# docs/gdd/04-field-walls-and-physics.md (top speed, turbo, time to top speed)
# and docs/gdd/05-core-gameplay-and-controls.md (turbo bar). The game-designer
# owns the data file, data/players/movement_tuning.tres. Fatigue is not here
# yet (out of scope for #17).
class_name MovementTuning
extends Resource

## Top running speed without turbo, in m/s (GDD 04: 8.0, 6.5 to 9.0 by rating).
@export var top_speed_mps: float = 0.0
## Seconds to go from standing to top speed (GDD 04: 1.2, 0.8 to 1.8 by rating).
## Acceleration is top_speed_mps / time_to_top_speed_s.
@export var time_to_top_speed_s: float = 0.0
## Immediate first-step share of target speed when starting from a standstill or
## exiting a reversal stop (#414), so cuts and starts off the line feel snappy.
@export_range(0.0, 0.5) var launch_speed_share: float = 0.0
## Seconds to go from top speed to a stop when the stick is let go.
## Guess (GDD has no value), game-designer to tune.
@export var time_to_stop_s: float = 0.0
## Maximum heading change per second during a running cut.
@export var cut_turn_rate_deg_s: float = 720.0
## Multiplier on cut_turn_rate_deg_s at full turbo top speed (carving wider at speed, #492).
@export var sprint_turn_rate_scale: float = 1.0
## Share of top_speed_mps where the carve starts (#492). Below it a runner turns at the full
## cut rate; the rate then eases down to sprint_turn_rate_scale at full turbo speed. 1.0
## starts it at top speed, so only turbo carves.
@export_range(0.0, 1.0) var carve_start_speed_share: float = 1.0
## Share of speed retained through a 90-degree cut before acceleration.
@export var cut_speed_retention: float = 0.8
## Sharp stick pulls above this angle (and below reversal_angle_deg) trigger a
## brief Plant/Cut state before bursting out in the new direction.
@export var plant_angle_deg: float = 95.0
## Minimum running speed (m/s) required to trigger a Plant/Cut.
@export var plant_min_speed_mps: float = 3.5
## Seconds spent in the Plant/Cut speed drop (0 disables).
@export var plant_duration_s: float = 0.0
## Share of entry speed held during the foot-plant (0 to 1).
@export var plant_speed_scale: float = 0.55
## Speed burst multiplier applied when exploding out of a Plant/Cut (1 = none).
@export var cut_boost_scale: float = 1.15
## Seconds the post-cut burst lasts.
@export var cut_boost_duration_s: float = 0.25
## Larger turns brake to a stop before accelerating the other way.
@export var reversal_angle_deg: float = 155.0
## Reversal braking relative to ordinary stick-release deceleration.
@export var reversal_brake_multiplier: float = 2.5
## Speed multiplier while turbo is held and the bar is not empty (GDD 04: 1.2x).
@export var turbo_multiplier: float = 1.0
## Share of a full turbo bar drained per second of turbo (GDD 05: about 0.25).
@export var turbo_drain_per_s: float = 0.0
## Share of a full turbo bar refilled per second while walking (GDD 05: "slowly").
## Guess (GDD has no value), game-designer to tune.
@export var turbo_walk_refill_per_s: float = 0.0
## A player at or under this share of top speed, not using turbo, is walking.
## Guess (GDD has no value), game-designer to tune.
@export var walk_speed_share: float = 0.0
## Downward acceleration that keeps players on the turf, in m/s^2.
@export var gravity_mps2: float = 0.0
## Maximum angular rate at which player facing turns toward movement, in rad/s (0 = instant).
@export var facing_turn_rate_rad_per_s: float = 0.0
## A QB behind the line, human or CPU (#654), keeps facing upfield (#418) until his run is this
## far sideways: the sine of the angle off upfield (0.707 is 45 degrees).
## Guess, game-designer to tune.
@export var pocket_scramble_side_sin: float = 0.0
## With turbo pressed and not running backwards, he turns to face his run once it
## is more than this far off upfield: the cosine of the angle (0.707 is 45 degrees).
## Guess, game-designer to tune.
@export var pocket_scramble_turbo_cos: float = 0.0
## A human QB moving sideways in the pocket without turbo stays facing upfield and
## shuffles (#704), ball ready to throw; with turbo he turns and runs. Off, a
## sideways run past pocket_scramble_side_sin turns him with or without turbo.
@export var pocket_shuffle_without_turbo: bool = false
## Share of his full speed a shuffling pocket QB slides at (#704): the stick is
## scaled by this, so the shuffle stays quick chop steps instead of a sideways
## sprint. Turbo breaks out at full speed.
@export_range(0.05, 1.0) var pocket_shuffle_speed_share: float = 1.0
## Share of his full speed a human pocket QB moves at without turbo (#704), so
## he works the pocket in short steps; turbo breaks out at full speed.
@export_range(0.05, 1.0) var pocket_move_speed_share: float = 1.0
## Seconds he keeps that pace after throwing from it (#704), so he does not
## sprint off mid follow-through.
@export_range(0.0, 2.0) var pocket_move_after_throw_s: float = 0.0
## Share of his full speed a thrower keeps through his windup (#704): he plants
## his back foot and steps into the throw instead of throwing at a full run.
## 1 turns the plant off.
@export_range(0.05, 1.0) var throw_plant_speed_share: float = 1.0
## Seconds he keeps the plant's pace after the ball leaves his hand (#704), so
## he does not sprint off while his front foot is still planted. Keep it at least
## as long as qb_throw_plant holds that foot down after the release (0.2 s).
@export_range(0.0, 1.0) var throw_plant_after_s: float = 0.0
## Pocket facing (#704): above 0, a QB in the pocket turns to face where he moves,
## any way but back, with or without turbo, and stays square to the line (the
## skip drop) only while his run is within this many degrees of straight back.
## 0 keeps the older rules (square unless he runs sideways or turbos).
@export_range(0.0, 90.0) var pocket_back_window_deg: float = 0.0
## The back window leans this many degrees toward the QB's throwing hand (#704).
@export_range(-45.0, 45.0) var pocket_back_window_lean_deg: float = 0.0
## Seconds a scrambling pocket QB can stand still before he turns square again
## (#704), so a quick stop or cut does not flip his facing upfield and back.
@export var pocket_scramble_hold_s: float = 0.0
## Once a QB has turned to face his scramble, he keeps facing his run until it points
## further back than this (dot with upfield; -0.35 is about 110 degrees off upfield),
## so a run that drifts a little behind square does not flip him back upfield (#654).
## Must sit behind PlayerController.POCKET_BACKWARD_DOT, where the release starts.
## Guess, game-designer to tune.
@export_range(-1.0, 0.0) var pocket_relock_dot: float = -0.35


## Acceleration toward a faster target speed, in m/s^2.
func acceleration() -> float:
	return top_speed_mps / time_to_top_speed_s


## Deceleration toward a slower target speed, in m/s^2.
func deceleration() -> float:
	return top_speed_mps / time_to_stop_s


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(pocket_scramble_hold_s) or pocket_scramble_hold_s < 0.0:
		errors.append("pocket_scramble_hold_s must not be negative")
	if not is_finite(pocket_move_speed_share) or pocket_move_speed_share <= 0.0 or pocket_move_speed_share > 1.0:
		errors.append("pocket_move_speed_share must be above 0 and at most 1")
	if not is_finite(pocket_move_after_throw_s) or pocket_move_after_throw_s < 0.0:
		errors.append("pocket_move_after_throw_s must not be negative")
	if not is_finite(throw_plant_speed_share) or throw_plant_speed_share <= 0.0 or throw_plant_speed_share > 1.0:
		errors.append("throw_plant_speed_share must be above 0 and at most 1")
	if not is_finite(throw_plant_after_s) or throw_plant_after_s < 0.0:
		errors.append("throw_plant_after_s must not be negative")
	if not is_finite(pocket_back_window_deg) or pocket_back_window_deg < 0.0 or pocket_back_window_deg > 90.0:
		errors.append("pocket_back_window_deg must be between 0 and 90")
	if not is_finite(pocket_back_window_lean_deg) or absf(pocket_back_window_lean_deg) > 45.0:
		errors.append("pocket_back_window_lean_deg must be between -45 and 45")
	if top_speed_mps <= 0.0:
		errors.append("top speed must be positive")
	if time_to_top_speed_s <= 0.0:
		errors.append("time to top speed must be positive")
	if not is_finite(launch_speed_share) or launch_speed_share < 0.0 or launch_speed_share > 0.5:
		errors.append("launch speed share must be between 0 and 0.5")
	if not is_finite(pocket_scramble_side_sin) or pocket_scramble_side_sin <= 0.0 \
			or pocket_scramble_side_sin > 1.0:
		errors.append("pocket scramble side sin must be above 0 and at most 1")
	if not is_finite(pocket_scramble_turbo_cos) or pocket_scramble_turbo_cos < -1.0 \
			or pocket_scramble_turbo_cos > 1.0:
		errors.append("pocket scramble turbo cos must be between -1 and 1")
	if not is_finite(pocket_relock_dot) or pocket_relock_dot < -1.0 \
			or pocket_relock_dot > PlayerController.POCKET_BACKWARD_DOT:
		errors.append("pocket relock dot must be between -1 and the pocket backward dot")
	if time_to_stop_s <= 0.0:
		errors.append("time to stop must be positive")
	if not is_finite(cut_turn_rate_deg_s) or cut_turn_rate_deg_s <= 0.0:
		errors.append("cut turn rate must be finite and positive")
	if not is_finite(sprint_turn_rate_scale) or sprint_turn_rate_scale <= 0.0 or sprint_turn_rate_scale > 1.0:
		errors.append("sprint turn rate scale must be above 0 and at most 1")
	if not is_finite(carve_start_speed_share) or carve_start_speed_share < 0.0 or carve_start_speed_share > 1.0:
		errors.append("carve start speed share must be between 0 and 1")
	if not is_finite(cut_speed_retention) or cut_speed_retention <= 0.0 or cut_speed_retention > 1.0:
		errors.append("cut speed retention must be above 0 and at most 1")
	if not is_finite(plant_angle_deg) or plant_angle_deg < 45.0 or plant_angle_deg > 180.0:
		errors.append("plant angle must be between 45 and 180 degrees")
	if not is_finite(plant_min_speed_mps) or plant_min_speed_mps < 0.0:
		errors.append("plant min speed cannot be negative")
	if not is_finite(plant_duration_s) or plant_duration_s < 0.0:
		errors.append("plant duration cannot be negative")
	if not is_finite(plant_speed_scale) or plant_speed_scale <= 0.0 or plant_speed_scale > 1.0:
		errors.append("plant speed scale must be above 0 and at most 1")
	if not is_finite(cut_boost_scale) or cut_boost_scale < 1.0:
		errors.append("cut boost scale must be at least 1")
	if not is_finite(cut_boost_duration_s) or cut_boost_duration_s < 0.0:
		errors.append("cut boost duration cannot be negative")
	if not is_finite(reversal_angle_deg) or reversal_angle_deg <= 90.0 or reversal_angle_deg > 180.0:
		errors.append("reversal angle must be above 90 and at most 180 degrees")
	if not is_finite(reversal_brake_multiplier) or reversal_brake_multiplier < 1.0:
		errors.append("reversal brake multiplier must be finite and at least 1")
	if turbo_multiplier < 1.0:
		errors.append("turbo multiplier must be at least 1")
	if turbo_drain_per_s <= 0.0:
		errors.append("turbo drain must be positive")
	if turbo_walk_refill_per_s < 0.0:
		errors.append("turbo walk refill cannot be negative")
	if walk_speed_share < 0.0 or walk_speed_share > 1.0:
		errors.append("walk speed share must be between 0 and 1")
	if gravity_mps2 < 0.0:
		errors.append("gravity cannot be negative")
	if not is_finite(facing_turn_rate_rad_per_s) or facing_turn_rate_rad_per_s < 0.0:
		errors.append("facing turn rate cannot be negative")
	return errors
