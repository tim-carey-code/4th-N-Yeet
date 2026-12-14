# One body a drill spawns (issue #616). Positions are in metres relative to
# the drill's origin on the field, so the same drill runs on 7v7 and 11v11.
class_name DrillBodySpec
extends Resource

enum Role { CARRIER, TACKLER, RECEIVER, PASSER, DEFENDER }

@export var role: Role = Role.CARRIER
## Start position, metres from the drill origin (x across, z down the field).
@export var start: Vector3 = Vector3.ZERO
## Start facing, degrees about the up axis (0 faces +z, downfield).
@export var facing_deg: float = 0.0
## Measure start.x from the +x sideline wall, inward, instead of from the
## field centre. For wall drills, so they work on any arena width.
@export var anchor_right_wall: bool = false
## Index of a body this one runs at (turbo held), or -1 for none. The runner
## aims it every frame, like the dev sandbox's charging tackler.
@export var chase_target: int = -1
## When chasing: aim at where the target will be (the CPU defender's pursuit
## math in scripts/ai/defense/pursuit.gd, read only) instead of where it is.
@export var chase_lead: bool = false
