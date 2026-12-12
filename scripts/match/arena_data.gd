# Field dimensions for one arena, from docs/gdd/04-field-walls-and-physics.md.
# Football sizes are stored in yards (as designers think about them) and
# converted to meters here, since 1 Godot unit = 1 meter.
class_name ArenaData
extends Resource

## Meters in one yard. A unit conversion, not a tuning value.
const YARDS_TO_METERS: float = 0.9144

## Wall surface types (docs/gdd/04). Each has its own physics layer.
enum WallSurface {CONCRETE, PADDED, CHAINLINK}
## The four walls, in the order wall_surfaces lists them. The home end is behind
## the home goal line; left and right are as the home team attacks downfield
## (in the Field scene, left is +X and right is -X).
enum Wall {HOME_END, AWAY_END, LEFT_SIDE, RIGHT_SIDE}

## Distance between the two goal lines, in yards.
@export var field_length_yd: float = 0.0
## Width of the playing field between the painted sidelines, in yards.
@export var field_width_yd: float = 0.0
## Depth of each end zone, in yards.
@export var end_zone_depth_yd: float = 0.0
## Strip between each painted sideline and the wall, in yards. Still in play.
@export var apron_yd: float = 0.0
## Fixed first-down lines, as yards from the attacking team's own goal line
## (docs/decisions/0011). Leave empty to use first_down_distance_yd instead.
@export var first_down_lines_yd: PackedFloat32Array = PackedFloat32Array()
## Used when there are no fixed lines: the line to gain is this many yards past
## the line of scrimmage, which is the ball's spot on 1st down of each set.
@export var first_down_distance_yd: float = 0.0
## White yard lines are painted every this many yards between the goal lines.
@export var yard_marker_spacing_yd: float = 0.0
## Height of the enclosing walls, in meters.
@export var wall_height_m: float = 0.0
## No wall moves within this distance of a corner, in meters.
@export var corner_no_wall_moves_m: float = 0.0
## Surface of each wall (WallSurface values), in Wall order: home end, away end,
## left sideline, right sideline.
@export var wall_surfaces: PackedInt32Array = PackedInt32Array()
## Knockable street props (issue #557). They never block runners, and validate()
## keeps them off the play lanes.
@export var props: Array[PropData] = []

## Back strip of each end zone, in meters, where a prop may stand. The rest of the
## end zone is a play lane.
const PROP_END_ZONE_EDGE_M: float = 1.0


static func yd_to_m(yards: float) -> float:
	return yards * YARDS_TO_METERS


func field_length_m() -> float:
	return yd_to_m(field_length_yd)


func field_width_m() -> float:
	return yd_to_m(field_width_yd)


## Goal line to goal line plus both end zones, in meters.
func total_length_m() -> float:
	return yd_to_m(field_length_yd + 2.0 * end_zone_depth_yd)


## Wall to wall across the field, sidelines plus both aprons, in meters.
func total_width_m() -> float:
	return yd_to_m(field_width_yd + 2.0 * apron_yd)


## True if this arena uses fixed first-down lines; false if the line to gain
## is first_down_distance_yd past the line of scrimmage.
func uses_fixed_lines() -> bool:
	return not first_down_lines_yd.is_empty()


func first_down_lines_m() -> PackedFloat32Array:
	var lines := PackedFloat32Array()
	for yards: float in first_down_lines_yd:
		lines.append(yd_to_m(yards))
	return lines


## Problems with this arena's data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if field_length_yd <= 0.0 or field_width_yd <= 0.0:
		errors.append("field length and width must be positive")
	if end_zone_depth_yd <= 0.0:
		errors.append("end zone depth must be positive")
	if apron_yd < 0.0:
		errors.append("apron can't be negative")
	if wall_height_m <= 0.0:
		errors.append("wall height must be positive")
	if corner_no_wall_moves_m <= 0.0:
		errors.append("corner distance must be positive")
	if wall_surfaces.size() != Wall.size():
		errors.append("arena needs %d wall surfaces, has %d" % [Wall.size(), wall_surfaces.size()])
	for surface: int in wall_surfaces:
		if surface < 0 or surface >= WallSurface.size():
			errors.append("unknown wall surface %d" % surface)
	if 2.0 * corner_no_wall_moves_m >= minf(total_width_m(), total_length_m()) and total_width_m() > 0.0:
		errors.append("corner zones cover a whole wall")
	if yard_marker_spacing_yd <= 0.0:
		errors.append("yard line spacing must be positive")
	if first_down_lines_yd.is_empty() and first_down_distance_yd <= 0.0:
		errors.append("arena needs fixed first-down lines or a first-down distance")
	if not first_down_lines_yd.is_empty() and first_down_distance_yd != 0.0:
		errors.append("arena has both fixed first-down lines and a first-down distance; pick one")
	var previous := 0.0
	for yards: float in first_down_lines_yd:
		if yards <= previous:
			errors.append("first-down line %s is not after %s" % [yards, previous])
		if yards >= field_length_yd:
			errors.append("first-down line %s is not inside the field" % yards)
		previous = yards
	for i in props.size():
		var prop := props[i]
		if prop == null:
			errors.append("prop %d is missing" % i)
			continue
		for e in prop.validate():
			errors.append("prop %d: %s" % [i, e])
		if prop_in_play_lane(prop.position):
			errors.append("prop %d is on a play lane" % i)
		elif absf(prop.position.x) > total_width_m() / 2.0 or absf(prop.position.y) > total_length_m() / 2.0:
			errors.append("prop %d is outside the walls" % i)
	return errors


## True if a prop at `spot` (meters from the field centre, x across, z along)
## would stand on a play lane: between the sidelines, and not in the back strip of
## an end zone. Props may stand on the apron outside the sidelines and in the
## last PROP_END_ZONE_EDGE_M of each end zone.
func prop_in_play_lane(spot: Vector2) -> bool:
	if absf(spot.x) >= field_width_m() / 2.0:
		return false
	return absf(spot.y) < total_length_m() / 2.0 - PROP_END_ZONE_EDGE_M
