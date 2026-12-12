# One shared record of a contact between two bodies (issue #554): what kind, who hit
# whom, how fast they met, and from what angle. Tackle and Blocking emit it next to
# their own signals (which stay), so sound, juice, stats and replay can read one shape.
# Pure data, no scene access. Works for any team size (bodies are passed in, not counted).
class_name ContactEvent
extends RefCounted

## What kind of contact it was. Add a kind here when a new emitter joins.
enum Kind { TACKLE, BLOCK }

var kind: Kind = Kind.TACKLE
## The body that made the contact (the tackler, the blocker). May be null in tests.
var actor: Node3D
## The body that took it (the carrier, the defender). May be null in tests.
var target: Node3D
## How fast the two bodies met, in m/s (0 when unknown).
var closing_speed_mps := 0.0
## Angle in degrees between the actor's heading and the line to the target (0 head-on,
## 180 from behind the actor's back). 0 when unknown.
var angle_deg := 0.0
## HitTier.Tier for a tackle that put the carrier down. LIGHT for other kinds.
var tier: int = HitTier.Tier.LIGHT
## Tackle.Outcome for a tackle, else Tackle.Outcome.NONE.
var outcome: int = Tackle.Outcome.NONE
## Block only: seconds the defender is held.
var hold_s := 0.0


static func tackle(p_actor: Node3D, p_target: Node3D, p_outcome: int, p_tier: int,
		p_closing_speed_mps: float, p_angle_deg := NAN) -> ContactEvent:
	var e := ContactEvent.new()
	e.kind = Kind.TACKLE
	e.actor = p_actor
	e.target = p_target
	e.outcome = p_outcome
	e.tier = p_tier
	e.closing_speed_mps = p_closing_speed_mps
	# NAN (the default) reads the angle from the bodies now. A measured value
	# rides in when the caller captured it before the bodies' velocities could
	# change (#669).
	e.angle_deg = p_angle_deg if not is_nan(p_angle_deg) \
			else approach_angle_deg(p_actor, p_target)
	return e


static func block(p_blocker: Node3D, p_defender: Node3D, p_hold_s: float) -> ContactEvent:
	var e := ContactEvent.new()
	e.kind = Kind.BLOCK
	e.actor = p_blocker
	e.target = p_defender
	e.hold_s = p_hold_s
	e.closing_speed_mps = _closing(p_blocker, p_defender)
	e.angle_deg = approach_angle_deg(p_blocker, p_defender)
	return e


## Angle between the actor's planar velocity and the line to the target, in degrees.
## 0 when either body is missing or the actor is standing still.
static func approach_angle_deg(actor_node: Node3D, target_node: Node3D) -> float:
	var a := actor_node as CharacterBody3D
	if a == null or target_node == null or not a.is_inside_tree() \
			or not target_node.is_inside_tree():
		return 0.0
	var heading := Vector2(a.velocity.x, a.velocity.z)
	var line := Vector2(target_node.global_position.x - a.global_position.x,
			target_node.global_position.z - a.global_position.z)
	return ContactGate.angle_deg(heading, line)


static func _closing(a_node: Node3D, b_node: Node3D) -> float:
	var a := a_node as CharacterBody3D
	var b := b_node as CharacterBody3D
	if a == null or b == null:
		return 0.0
	return Vector2(b.velocity.x - a.velocity.x, b.velocity.z - a.velocity.z).length()
