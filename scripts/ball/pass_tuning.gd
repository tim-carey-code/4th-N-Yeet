# Pass tuning from docs/gdd/04-field-walls-and-physics.md ("Starting tuning values").
# The game-designer owns the values; the data file is data/rules/pass_tuning.tres.
class_name PassTuning
extends Resource

## Downfield (horizontal) speed of a lob (tap), in m/s (docs/decisions/0010).
@export var lob_speed: float = 0.0
## Lowest peak height of a lob above the ground, in meters, so short lobs still
## float over defenders.
@export var lob_min_apex_m: float = 0.0
## Launch speed of a bullet (hold), in m/s.
@export var bullet_speed: float = 0.0
## Ball gravity as a multiple of the project's default gravity.
@export var gravity_scale: float = 1.0
## Passes that would stay in the air longer than this, in seconds, are not thrown.
@export var max_flight_time: float = 0.0
## Refinement passes when leading a moving receiver.
@export var lead_iterations: int = 0
## A lead whose arrival time still moves by more than this, in seconds, is rejected.
@export var lead_tolerance_s: float = 0.0
## Horizontal pass range at the lowest and highest throw-power ratings.
@export var min_throw_range_m: float = 28.0
@export var max_throw_range_m: float = 51.0
## Used when the thrower has no PlayerData.
@export var default_throw_power: int = 60

## A throw-away (#112) comes down this far, in meters, in front of the nearest
## wall. A guess for the game-designer.
@export var throw_away_inset_m: float = 1.0
## Wall throw (#172): how far a wall throw's landing may stray from the aimed
## receiver, in meters, flat — the accuracy penalty (docs/gdd/05: "Throw
## accuracy drops a little"). 0 is a perfect throw. A guess for the
## game-designer.
@export var wall_throw_scatter_m: float = 1.2
## Wall throw (#172): style points the throw pays, carried on the Ball's
## `wall_thrown` signal for the Yeet Meter (docs/gdd/05: "style points go up a
## lot"). A guess for the game-designer.
@export var wall_throw_style_bonus: float = 15.0
## Lead passing (#275): how far, in meters, the QB's stick at the throw moves the
## landing point from the receiver's predicted spot, at full stick. 0 turns it
## off. A guess for the game-designer.
@export var stick_lead_max_m: float = 2.0
## Lead passing (#275): a led landing stays this far, in meters, inside the
## walls so a lead pass never aims out of the stadium. A guess for the
## game-designer.
@export var stick_lead_wall_inset_m: float = 1.0
## Bank pass (#458): fraction of normal speed retained when bouncing off a wall
## (0.1 to 1.0).
@export var bank_pass_restitution: float = 0.0
## Bank pass (#458): style points awarded when a banked pass is caught.
@export var bank_pass_style_bonus: float = 0.0
## Bank pass (#458): maximum distance from the thrower to a wall-move-enabled
## sideline wall to attempt a bank pass, in meters.
@export var bank_pass_max_wall_dist_m: float = 0.0


## Gravity acting on the ball, in m/s^2.
func ball_gravity() -> float:
	var base: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	return base * gravity_scale


## A negative rating means the thrower has no roster data.
func max_range_m(throw_power: int = -1) -> float:
	var rating := default_throw_power if throw_power < 0 else throw_power
	var fraction := inverse_lerp(PlayerData.RATING_MIN, PlayerData.RATING_MAX, rating)
	return lerpf(min_throw_range_m, max_throw_range_m, clampf(fraction, 0.0, 1.0))


## Sanity checks on the values above; an empty array is a valid tuning.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(min_throw_range_m) or min_throw_range_m <= 0.0:
		errors.append("min_throw_range_m must be finite and positive")
	if not is_finite(max_throw_range_m) or max_throw_range_m <= 0.0 \
			or max_throw_range_m < min_throw_range_m:
		errors.append("max_throw_range_m must be finite, positive, and at least min_throw_range_m")
	if default_throw_power < PlayerData.RATING_MIN or default_throw_power > PlayerData.RATING_MAX:
		errors.append("default_throw_power must be within the player rating range")
	if wall_throw_scatter_m < 0.0:
		errors.append("wall_throw_scatter_m cannot be negative")
	if wall_throw_style_bonus < 0.0:
		errors.append("wall_throw_style_bonus cannot be negative")
	if stick_lead_max_m < 0.0:
		errors.append("stick_lead_max_m cannot be negative")
	if stick_lead_wall_inset_m < 0.0:
		errors.append("stick_lead_wall_inset_m cannot be negative")
	if not is_finite(bank_pass_restitution) or (bank_pass_restitution != 0.0 \
			and (bank_pass_restitution < 0.1 or bank_pass_restitution > 1.0)):
		errors.append("bank_pass_restitution must be 0.0 (off) or between 0.1 and 1.0")
	if not is_finite(bank_pass_style_bonus) or bank_pass_style_bonus < 0.0:
		errors.append("bank_pass_style_bonus cannot be negative")
	if not is_finite(bank_pass_max_wall_dist_m) or bank_pass_max_wall_dist_m < 0.0:
		errors.append("bank_pass_max_wall_dist_m cannot be negative")
	return errors
