# Tuning values for offensive Player AI v0 (issue #24, docs/gdd/07).
# Every threshold, time window and potential-field weight lives in data/difficulty/.
class_name OffenseAITuning
extends Resource

## Distance (yards) at which a player considers a waypoint reached.
@export var waypoint_arrival_yd: float = 0.0
## Default running speed (yards/sec) when no player rating overrides it (~8 m/s).
@export var default_player_speed_yd_s: float = 0.0
## Time (seconds) the QB spends evaluating each receiver in read_order.
@export var qb_read_window_s: float = 0.0
## Minimum flat distance (yards) to the nearest defender for a receiver to be open.
@export var qb_open_separation_yd: float = 0.0
## Distance (yards) at which a rusher puts the QB under pressure.
@export var qb_pressure_radius_yd: float = 0.0
## Forward cone clearance (yards) needed for the QB to see an open scramble lane.
@export var qb_scramble_lane_clear_yd: float = 0.0
## Minimum awareness rating (0 to 100) for a boxed-in QB to throw the ball away.
@export var qb_throw_away_awareness_min: float = 0.0
## Maximum horizontal throw distance (yards) the AI QB will attempt.
@export var qb_max_throw_distance_yd: float = 0.0
## Chance (0 to 1) the QB correctly spots an open receiver on a read (GDD 07).
@export var qb_read_accuracy: float = 0.0
## Radius (yards) around a blocker to scan for threatening rushers.
@export var blocker_zone_radius_yd: float = 0.0
## Distance (yards) at which a blocker engages a rusher.
@export var blocker_engage_distance_yd: float = 0.0
## Potential-field pull weight toward the opponent's end zone.
@export var carrier_goal_pull: float = 0.0
## Potential-field repulsion strength pushing a carrier away from defenders.
@export var carrier_defender_repulsion: float = 0.0
## Maximum distance (yards) at which defenders affect the carrier potential field.
@export var carrier_defender_range_yd: float = 0.0
## Distance (yards) from a wall where soft inward repulsion starts.
@export var carrier_wall_margin_yd: float = 0.0
## Repulsion weight keeping AI carriers from getting stuck against walls.
@export var carrier_wall_repulsion: float = 0.0
## Maximum handoff distance (yards) between QB and ball carrier on run plays.
@export var handoff_distance_yd: float = 0.0


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if waypoint_arrival_yd <= 0.0:
		errors.append("waypoint arrival distance must be positive")
	if default_player_speed_yd_s <= 0.0:
		errors.append("default player speed must be positive")
	if qb_read_window_s <= 0.0:
		errors.append("QB read window must be positive")
	if qb_open_separation_yd <= 0.0:
		errors.append("QB open separation must be positive")
	if qb_pressure_radius_yd <= 0.0 or qb_scramble_lane_clear_yd <= 0.0:
		errors.append("QB pressure and scramble lane radii must be positive")
	if qb_throw_away_awareness_min < 0.0 or qb_throw_away_awareness_min > 100.0:
		errors.append("QB throw-away awareness must be between 0 and 100")
	if qb_max_throw_distance_yd <= 0.0:
		errors.append("QB max throw distance must be positive")
	if qb_read_accuracy < 0.0 or qb_read_accuracy > 1.0:
		errors.append("QB read accuracy must be between 0 and 1")
	if blocker_zone_radius_yd <= 0.0 or blocker_engage_distance_yd <= 0.0:
		errors.append("blocker zone and engage distances must be positive")
	if carrier_goal_pull <= 0.0 or carrier_defender_repulsion < 0.0 or carrier_defender_range_yd <= 0.0:
		errors.append("carrier potential field parameters must be valid")
	if carrier_wall_margin_yd <= 0.0 or carrier_wall_repulsion < 0.0:
		errors.append("carrier wall margin and repulsion must be valid")
	if handoff_distance_yd <= 0.0:
		errors.append("handoff distance must be positive")
	return errors
