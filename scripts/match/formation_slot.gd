# One player's spot in a formation (docs/gdd/06-play-calling-audibles-and-playbooks.md).
#
# Formation space, in yards, from the team's own point of view:
#   x = sideways from the ball, + is the team's right.
#   y = depth from the line of scrimmage, + is back toward the team's own goal.
class_name FormationSlot
extends Resource

## Position name, e.g. &"QB", &"WR1", &"CB2". Unique within a formation.
@export var role: StringName = &""
@export var offset_yd: Vector2 = Vector2.ZERO
## Can catch a forward pass on normal plays.
@export var eligible_receiver: bool = false
## Receiver button slot shown over this player's head (1, 2, 3...). 0 means none.
## Buttons map to slots, not players, so 11v11 can add more later.
@export var receiver_button: int = 0


func mirrored() -> FormationSlot:
	var copy := FormationSlot.new()
	copy.role = role
	copy.offset_yd = Vector2(-offset_yd.x, offset_yd.y)
	copy.eligible_receiver = eligible_receiver
	copy.receiver_button = receiver_button
	return copy
