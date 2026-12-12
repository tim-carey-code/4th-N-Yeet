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
