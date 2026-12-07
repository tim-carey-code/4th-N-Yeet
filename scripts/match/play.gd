# A called play: a formation plus every player's assignment
# (docs/gdd/06-play-calling-audibles-and-playbooks.md). The plays themselves are
# data in data/plays/; this class only checks and flips them.
class_name Play
extends Resource

enum Category { RUN, SHORT, DEEP, TRICK, MAN, ZONE, BLITZ, SPECIAL }

const OFFENSE_CATEGORIES: Array[Play.Category] = [Play.Category.RUN, Play.Category.SHORT, Play.Category.DEEP, Play.Category.TRICK]
const DEFENSE_CATEGORIES: Array[Play.Category] = [Play.Category.MAN, Play.Category.ZONE, Play.Category.BLITZ, Play.Category.SPECIAL]

@export var display_name: String = ""
@export var category: Play.Category = Play.Category.RUN
@export var formation: Formation
@export var assignments: Array[PlayAssignment] = []
## Order the QB reads receivers in (offense only). Roles must be eligible receivers.
@export var read_order: Array[StringName] = []


func is_offense() -> bool:
	return formation != null and formation.side == Formation.Side.OFFENSE


func assignment_for(role: StringName) -> PlayAssignment:
	for assignment: PlayAssignment in assignments:
		if assignment.role == role:
			return assignment
	return null


## Problems with this play, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if formation == null:
		errors.append("play '%s' has no formation" % display_name)
		return errors
	errors.append_array(formation.validate())

	var offense := is_offense()
	var allowed_categories := OFFENSE_CATEGORIES if offense else DEFENSE_CATEGORIES
	if category not in allowed_categories:
		errors.append("play '%s': category %s does not fit a %s formation" % [
			display_name, Play.Category.keys()[category], Formation.Side.keys()[formation.side]])

	var allowed_kinds := PlayAssignment.OFFENSE_KINDS if offense else PlayAssignment.DEFENSE_KINDS
	var assigned: Dictionary[StringName, bool] = {}
	for assignment: PlayAssignment in assignments:
		if assignment == null:
			errors.append("play '%s' has an empty assignment" % display_name)
			continue
		if not formation.has_role(assignment.role):
			errors.append("play '%s': role %s is not in formation '%s'" % [display_name, assignment.role, formation.display_name])
		if assigned.has(assignment.role):
			errors.append("play '%s': role %s has two assignments" % [display_name, assignment.role])
		assigned[assignment.role] = true
		if assignment.kind not in allowed_kinds:
			errors.append("play '%s': role %s has a %s assignment on the wrong side" % [
				display_name, assignment.role, PlayAssignment.Kind.keys()[assignment.kind]])
		if assignment.kind == PlayAssignment.Kind.MAN and assignment.target_role == &"":
			errors.append("play '%s': role %s is in man coverage with no target" % [display_name, assignment.role])
		if assignment.kind in [PlayAssignment.Kind.ROUTE, PlayAssignment.Kind.CARRY] and assignment.waypoints_yd.is_empty():
			errors.append("play '%s': role %s has no waypoints" % [display_name, assignment.role])

	for slot: FormationSlot in formation.slots:
		if slot != null and not assigned.has(slot.role):
			errors.append("play '%s': role %s has no assignment" % [display_name, slot.role])

	if not offense and not read_order.is_empty():
		errors.append("play '%s': a defensive play has a read order" % display_name)
	for role: StringName in read_order:
		var slot := formation.slot_for(role)
		if slot == null:
			errors.append("play '%s': read order role %s is not in the formation" % [display_name, role])
		elif not slot.eligible_receiver:
			errors.append("play '%s': read order role %s is not an eligible receiver" % [display_name, role])
	return errors


## The same play run to the other side of the field (GDD 06, "flip").
func flipped() -> Play:
	var copy := Play.new()
	copy.display_name = display_name
	copy.category = category
	copy.formation = formation.mirrored() if formation != null else null
	var flipped_assignments: Array[PlayAssignment] = []
	for assignment: PlayAssignment in assignments:
		flipped_assignments.append(assignment.mirrored())
	copy.assignments = flipped_assignments
	copy.read_order = read_order.duplicate()
	return copy
