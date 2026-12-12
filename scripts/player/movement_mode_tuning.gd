# Opt-in movement mode, role speed cap, turn-rate cap, and directional cone
# scaling for PlayerMovement (#607 / #623 / #624).
# Values in data/players/movement_mode_tuning.tres are game-designer GUESS defaults.
class_name MovementModeTuning
extends Resource

enum Mode { FREE_RUN, LIMITED_TURN, STOP }

## Default top-speed cap share for non-carrier roles (route runners, blockers, etc.).
@export_range(0.1, 1.0) var default_role_speed_cap: float = 0.78
## Top-speed cap share for the ball carrier.
@export_range(0.1, 1.0) var carrier_speed_cap: float = 0.92
## Top-speed cap share for defenders pursuing a ball carrier in the open.
@export_range(0.1, 1.0) var pursuit_speed_cap: float = 0.95
## Turn cap in LIMITED_TURN mode at minimum agility and standing still (deg/s).
@export var limited_turn_deg_s_min: float = 360.0
## Turn cap in LIMITED_TURN mode at maximum agility and standing still (deg/s).
@export var limited_turn_deg_s_max: float = 600.0
## Fraction of standing turn cap remaining when at full speed in LIMITED_TURN mode.
@export_range(0.1, 1.0) var limited_turn_speed_floor_scale: float = 0.6
## Angle from facing within which movement counts as forward (degrees).
@export_range(10.0, 90.0) var forward_cone_deg: float = 70.0
## Angle from facing up to which movement counts as lateral/side-step (degrees).
@export_range(70.0, 170.0) var side_cone_deg: float = 120.0
## Speed multiplier when moving laterally relative to facing.
@export_range(0.1, 1.0) var side_speed_scale: float = 0.92
## Speed multiplier when backpedaling relative to facing.
@export_range(0.1, 1.0) var backpedal_speed_scale: float = 0.85


## Role top-speed cap share for carrier, pursuing defender, or other roles.
func speed_cap_for_role(is_carrier: bool, is_pursuing: bool = false) -> float:
	if is_carrier:
		return carrier_speed_cap
	if is_pursuing:
		return pursuit_speed_cap
	return default_role_speed_cap


## Turn-rate cap (deg/s) for LIMITED_TURN mode, scaled by agility (0..1) and speed (0..1).
func turn_cap_deg_s(agility_share: float, speed_share: float) -> float:
	var agi := clampf(agility_share, 0.0, 1.0)
	var spd := clampf(speed_share, 0.0, 1.0)
	var stand_cap := lerpf(limited_turn_deg_s_min, limited_turn_deg_s_max, agi)
	var speed_scale := lerpf(1.0, limited_turn_speed_floor_scale, spd)
	return stand_cap * speed_scale


## Directional speed multiplier based on angle (degrees) between facing and run direction.
func direction_speed_scale(angle_deg: float) -> float:
	var a := absf(angle_deg)
	if a <= forward_cone_deg:
		return 1.0
	if a <= side_cone_deg:
		return side_speed_scale
	return backpedal_speed_scale


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(default_role_speed_cap) or default_role_speed_cap <= 0.0 or default_role_speed_cap > 1.0:
		errors.append("default_role_speed_cap must be in (0, 1]")
	if not is_finite(carrier_speed_cap) or carrier_speed_cap <= 0.0 or carrier_speed_cap > 1.0:
		errors.append("carrier_speed_cap must be in (0, 1]")
	if not is_finite(pursuit_speed_cap) or pursuit_speed_cap <= 0.0 or pursuit_speed_cap > 1.0:
		errors.append("pursuit_speed_cap must be in (0, 1]")
	if not is_finite(limited_turn_deg_s_min) or limited_turn_deg_s_min <= 0.0:
		errors.append("limited_turn_deg_s_min must be positive")
	if not is_finite(limited_turn_deg_s_max) or limited_turn_deg_s_max < limited_turn_deg_s_min:
		errors.append("limited_turn_deg_s_max must be >= limited_turn_deg_s_min")
	if not is_finite(limited_turn_speed_floor_scale) or limited_turn_speed_floor_scale <= 0.0 or limited_turn_speed_floor_scale > 1.0:
		errors.append("limited_turn_speed_floor_scale must be in (0, 1]")
	if not is_finite(forward_cone_deg) or forward_cone_deg <= 0.0 or forward_cone_deg >= side_cone_deg:
		errors.append("forward_cone_deg must be > 0 and < side_cone_deg")
	if not is_finite(side_cone_deg) or side_cone_deg > 180.0:
		errors.append("side_cone_deg must be <= 180")
	if not is_finite(side_speed_scale) or side_speed_scale <= 0.0 or side_speed_scale > 1.0:
		errors.append("side_speed_scale must be in (0, 1]")
	if not is_finite(backpedal_speed_scale) or backpedal_speed_scale <= 0.0 or backpedal_speed_scale > 1.0:
		errors.append("backpedal_speed_scale must be in (0, 1]")
	return errors
