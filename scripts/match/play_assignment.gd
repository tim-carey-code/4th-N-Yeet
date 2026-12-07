# What one player does on a play (docs/gdd/06-play-calling-audibles-and-playbooks.md,
# docs/gdd/07-ai-play-calling-players-and-difficulty.md).
# Points use formation space (see formation_slot.gd): y is depth from the line of
# scrimmage, + toward the team's own goal, so a route downfield has negative y.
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

@export var role: StringName = &""
@export var kind: PlayAssignment.Kind = PlayAssignment.Kind.ROUTE
@export var waypoints_yd: PackedVector2Array = PackedVector2Array()
## The opposing role to cover, for MAN.
@export var target_role: StringName = &""
## Where to drop, for ZONE.
@export var zone_landmark_yd: Vector2 = Vector2.ZERO


func mirrored() -> PlayAssignment:
	var copy := PlayAssignment.new()
	copy.role = role
	copy.kind = kind
	var points := PackedVector2Array()
	for point: Vector2 in waypoints_yd:
		points.append(Vector2(-point.x, point.y))
	copy.waypoints_yd = points
	copy.target_role = target_role
	copy.zone_landmark_yd = Vector2(-zone_landmark_yd.x, zone_landmark_yd.y)
	return copy
