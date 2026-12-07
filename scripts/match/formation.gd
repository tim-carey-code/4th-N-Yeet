# A formation: where each player lines up relative to the line of scrimmage
# (docs/gdd/06-play-calling-audibles-and-playbooks.md). The slot count comes from
# data, so the same code serves 7v7 and 11v11.
#
# Field space, in yards: y runs from one goal line (0) toward the other, x is
# sideways with 0 at the middle of the field. A team attacking toward +y has
# attack_dir = 1; a team attacking toward 0 has attack_dir = -1. The defense uses
# its own attack direction (minus the offense's), since its formation space also
# points back toward its own goal. Converting field yards to 3D meters is the
# caller's job (ArenaData): field x maps to 3D x and field y to 3D z.
# Positions are not clamped to the field; the caller keeps the ball where every
# slot fits between the walls.
class_name Formation
extends Resource

enum Side { OFFENSE, DEFENSE }

@export var display_name: String = ""
@export var side: Formation.Side = Formation.Side.OFFENSE
@export var slots: Array[FormationSlot] = []


func slot_count() -> int:
	return slots.size()


## The slot with this role, or null. Skips empty slots.
func slot_for(role: StringName) -> FormationSlot:
	for slot: FormationSlot in slots:
		if slot != null and slot.role == role:
			return slot
	return null


func has_role(role: StringName) -> bool:
	return slot_for(role) != null


## Converts a point in formation space to field space.
## ball_x_yd is where the ball sits sideways; los_yd is the line of scrimmage.
static func to_field(point_yd: Vector2, los_yd: float, attack_dir: int, ball_x_yd: float = 0.0) -> Vector2:
	assert(attack_dir == 1 or attack_dir == -1, "attack_dir must be 1 or -1")
	return Vector2(ball_x_yd + point_yd.x * attack_dir, los_yd - point_yd.y * attack_dir)


## Where each slot lines up on the field, in slot order. Empty slots are skipped;
## validate() reports them.
func positions_at(los_yd: float, attack_dir: int, ball_x_yd: float = 0.0) -> PackedVector2Array:
	var positions := PackedVector2Array()
	for slot: FormationSlot in slots:
		if slot != null:
			positions.append(to_field(slot.offset_yd, los_yd, attack_dir, ball_x_yd))
	return positions


## The same formation flipped to the other side of the field.
func mirrored() -> Formation:
	var copy: Formation = duplicate()
	var flipped_slots: Array[FormationSlot] = []
	for slot: FormationSlot in slots:
		if slot != null:
			flipped_slots.append(slot.mirrored())
	copy.slots = flipped_slots
	return copy


## Problems with this formation, one line each. Empty means valid.
## expected_slots > 0 also checks the slot count against the game format
## (TeamConfig.players_on_field).
func validate(expected_slots: int = 0) -> PackedStringArray:
	var errors := PackedStringArray()
	if slots.is_empty():
		errors.append("formation '%s' has no slots" % display_name)
	if expected_slots > 0 and slots.size() != expected_slots:
		errors.append("formation '%s' has %d slots, the format needs %d" % [display_name, slots.size(), expected_slots])
	var roles: Dictionary[StringName, bool] = {}
	var spots: Dictionary[Vector2, StringName] = {}
	var buttons: Dictionary[int, StringName] = {}
	for slot: FormationSlot in slots:
		if slot == null:
			errors.append("formation '%s' has an empty slot" % display_name)
			continue
		if slot.role == &"":
			errors.append("formation '%s' has a slot with no role" % display_name)
		elif roles.has(slot.role):
			errors.append("formation '%s' repeats role %s" % [display_name, slot.role])
		roles[slot.role] = true
		if spots.has(slot.offset_yd):
			errors.append("roles %s and %s line up on the same spot" % [spots[slot.offset_yd], slot.role])
		spots[slot.offset_yd] = slot.role
		if side == Formation.Side.OFFENSE and slot.offset_yd.y < 0.0:
			errors.append("offensive role %s lines up past the line of scrimmage" % slot.role)
		if side == Formation.Side.DEFENSE and slot.eligible_receiver:
			errors.append("defensive role %s is marked as an eligible receiver" % slot.role)
		if slot.receiver_button < 0:
			errors.append("role %s has a negative receiver button" % slot.role)
		elif slot.receiver_button > 0:
			if not slot.eligible_receiver:
				errors.append("role %s has a receiver button but is not an eligible receiver" % slot.role)
			if buttons.has(slot.receiver_button):
				errors.append("roles %s and %s share receiver button %d" % [buttons[slot.receiver_button], slot.role, slot.receiver_button])
			buttons[slot.receiver_button] = slot.role
	return errors
