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
## Horizontal aerodynamic drag coefficient (1/s) during forward pass flight (0 = none).
@export var air_drag: float = 0.0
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
## Throw on the run (#461): flat landing scatter radius, in meters, of a throw
## the QB makes at full run speed, compared to a set-stance throw (0 is
## perfect). Scales up linearly between the two speeds below. A guess for the
## game-designer.
@export var run_throw_scatter_m: float = 0.0
## Below this horizontal speed, in m/s, the QB counts as set: no run scatter.
@export var run_throw_min_speed_mps: float = 0.0
## At and above this speed, in m/s, the full run_throw_scatter_m applies.
@export var run_throw_full_speed_mps: float = 0.0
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

## Tipped passes (#476): an incomplete pass that a leaping defender gets a hand
## on stays alive as a short deflected arc that anyone can catch or intercept.
## Turns tips on.
@export var tip_enabled: bool = false
## Chance that an incomplete pass a leaping defender could reach is tipped (0 to 1).
@export var tip_chance: float = 0.0
## Launch speed of the deflected ball, in m/s.
@export var tip_pop_speed_mps: float = 0.0
## Share of that speed that goes straight up (0 to 1): the rest carries on the
## pass's own direction.
@export var tip_up_share: float = 0.0
## The tip turns the ball up to this many degrees either side of the pass's direction.
@export_range(0.0, 90.0) var tip_deflect_deg: float = 0.0
## Multiplies the receiver's catch chance on a tipped ball (1 changes nothing).
@export var tip_catch_scale: float = 1.0
## Live deflections (#866). tip_chance is for a defender who gets a hand on a
## pass but doesn't pick it; a swatting (leaping) defender uses this instead.
@export_range(0.0, 1.0) var swat_tip_chance: float = 0.0
## Chance a receiver who drops a ball he had in reach bobbles it up live.
@export_range(0.0, 1.0) var bobble_chance: float = 0.0
## Most times one pass can be knocked up live before it must come down.
@export var tip_max: int = 1
## Each further pop on the same pass multiplies its chance by this.
@export_range(0.0, 1.0) var tip_decay: float = 1.0
## Anyone whose hands come this close (flat, meters) to a popped ball can play
## it: catch, pick, or knock it up again. Also how close a swatting defender's
## hands must come to a pass on its way.
@export var tip_hands_reach_m: float = 1.0
## A popped ball is dead (incomplete) when it comes down to this height, meters.
@export var tip_ground_y_m: float = 0.15
## A contested ball (a receiver and a defender can both reach it) pops up live
## off their hands this share of the time before anyone rolls to catch it: the
## arcade toss-up. Counts against tip_max and is scaled by tip_decay like a tip.
@export_range(0.0, 1.0) var contest_pop_chance: float = 0.0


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
	if not is_finite(run_throw_scatter_m) or run_throw_scatter_m < 0.0:
		errors.append("run_throw_scatter_m must be finite and nonnegative")
	if not is_finite(run_throw_min_speed_mps) or run_throw_min_speed_mps < 0.0:
		errors.append("run_throw_min_speed_mps must be finite and nonnegative")
	if not is_finite(run_throw_full_speed_mps) or run_throw_full_speed_mps < run_throw_min_speed_mps:
		errors.append("run_throw_full_speed_mps must be finite and at least run_throw_min_speed_mps")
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
	if not is_finite(tip_chance) or tip_chance < 0.0 or tip_chance > 1.0:
		errors.append("tip_chance must be between 0 and 1")
	if not is_finite(tip_pop_speed_mps) or tip_pop_speed_mps < 0.0 \
			or (tip_enabled and tip_pop_speed_mps <= 0.0):
		errors.append("tip_pop_speed_mps must be finite, nonnegative and positive while tips are on")
	if not is_finite(tip_up_share) or tip_up_share < 0.0 or tip_up_share > 1.0 \
			or (tip_enabled and tip_up_share <= 0.0):
		errors.append("tip_up_share must be between 0 and 1, and above 0 while tips are on")
	if not is_finite(tip_deflect_deg) or tip_deflect_deg < 0.0 or tip_deflect_deg > 90.0:
		errors.append("tip_deflect_deg must be between 0 and 90")
	if not is_finite(air_drag) or air_drag < 0.0:
		errors.append("air_drag must be finite and nonnegative")
	if tip_max < 0 or tip_hands_reach_m <= 0.0 or tip_ground_y_m < 0.0:
		errors.append("tip_max cannot be negative; tip_hands_reach_m must be positive; tip_ground_y_m nonnegative")
	if not is_finite(tip_catch_scale) or tip_catch_scale <= 0.0:
		errors.append("tip_catch_scale must be finite and positive")
	return errors
