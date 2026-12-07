# What one player does on a play (docs/gdd/06-play-calling-audibles-and-playbooks.md,
# docs/gdd/07-ai-play-calling-players-and-difficulty.md).
#
# Waypoints follow the GDD 06 play data format: yards relative to the player's
# own starting spot, x = toward the middle of the field (toward the ball), y =
# downfield. So the same numbers work on either side and a flipped play needs no
# changes, except for players lined up on the ball (x = 0), whose +x is the
# team's right. Play.waypoints_in_formation_space() does the conversion.
# The zone landmark is an absolute spot in formation space (see formation_slot.gd).
class_name PlayAssignment
extends Resource

enum Kind {
	ROUTE, ## Run the waypoints, then attack the ball if thrown to.
	BLOCK, ## Block the most dangerous rusher in the zone.
	CARRY, ## Take the handoff or pitch and run the waypoints.
	QB_DROP, ## Drop back along the waypoints and read receivers.
	MAN, ## Cover target_role.
	ZONE, ## Drop to zone_landmark_yd and cover the area.
	BLITZ, ## Rush the passer along the waypoints.
}

const OFFENSE_KINDS: Array[PlayAssignment.Kind] = [PlayAssignment.Kind.ROUTE, PlayAssignment.Kind.BLOCK, PlayAssignment.Kind.CARRY, PlayAssignment.Kind.QB_DROP]
const DEFENSE_KINDS: Array[PlayAssignment.Kind] = [PlayAssignment.Kind.MAN, PlayAssignment.Kind.ZONE, PlayAssignment.Kind.BLITZ]
## Kinds that move along waypoints, so they need at least one.
const WAYPOINT_KINDS: Array[PlayAssignment.Kind] = [PlayAssignment.Kind.ROUTE, PlayAssignment.Kind.CARRY, PlayAssignment.Kind.QB_DROP, PlayAssignment.Kind.BLITZ]

@export var role: StringName = &""
@export var kind: PlayAssignment.Kind = PlayAssignment.Kind.ROUTE
@export var waypoints_yd: PackedVector2Array = PackedVector2Array()
## The opposing role to cover, for MAN.
@export var target_role: StringName = &""
## Where to drop, for ZONE, in formation space.
@export var zone_landmark_yd: Vector2 = Vector2.ZERO


## This assignment for the flipped play. lined_up_on_ball is true when the
## player's slot has x = 0, whose waypoints are not relative to the middle.
func mirrored(lined_up_on_ball: bool) -> PlayAssignment:
	var copy: PlayAssignment = duplicate()
	if lined_up_on_ball:
		var points := PackedVector2Array()
		for point: Vector2 in waypoints_yd:
			points.append(Vector2(-point.x, point.y))
		copy.waypoints_yd = points
	copy.zone_landmark_yd = Vector2(-zone_landmark_yd.x, zone_landmark_yd.y)
	return copy
