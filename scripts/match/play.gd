# A called play: a formation plus every player's assignment
# (docs/gdd/06-play-calling-audibles-and-playbooks.md). The plays themselves are
# data in data/plays/; this class only checks, converts and flips them.
class_name Play
extends Resource

enum Category { RUN, SHORT, DEEP, TRICK, MAN, ZONE, BLITZ, SPECIAL }

const OFFENSE_CATEGORIES: Array[Play.Category] = [Play.Category.RUN, Play.Category.SHORT, Play.Category.DEEP, Play.Category.TRICK]
const DEFENSE_CATEGORIES: Array[Play.Category] = [Play.Category.MAN, Play.Category.ZONE, Play.Category.BLITZ, Play.Category.SPECIAL]
## Pass plays the QB must have someone to read on.
const PASS_CATEGORIES: Array[Play.Category] = [Play.Category.SHORT, Play.Category.DEEP]

@export var display_name: String = ""
@export var category: Play.Category = Play.Category.RUN
@export var formation: Formation
@export var assignments: Array[PlayAssignment] = []
## Order the QB reads receivers in (offense only). Each role must be an eligible
## receiver running a route, listed once.
## Wall play: built around the field walls (wall run, wall catch). Feeds the Play
## Picker's Wall tab (issue #299).
@export var wall_play: bool = false
## Designed toss/pitch run play (#384): the carrier swings wide immediately on
## snap and the QB pitches a high-accuracy toss lateral instead of a close handoff.
@export var is_toss_play: bool = false
## Option run (#477): the QB attacks the edge with the CARRY role trailing as the
## pitch back. A CPU QB reads the edge defender live and pitches or keeps; a human
## QB pitches with the lateral button. The QB's QB_DROP waypoints are his path.
@export var is_option_play: bool = false
## Deep-coverage defense (e.g. Cover 2 Sink, Prevent) for deep-pass / late-lead situations (#463).
@export var is_deep_coverage: bool = false
## Spy / contain defense (e.g. QB Spy) for QB scramble / pass spam (#463).
@export var is_spy_contain: bool = false
## Heavy box / goal-line look (e.g. Goal Line) for run-spam countering (#463).
@export var is_box_look: bool = false
## Designed QB run / scramble offense play (e.g. QB Draw) for spy tendency tracking (#463).
@export var is_qb_run: bool = false
@export var read_order: Array[StringName] = []
## The QB's dropback (issue #439): 3 (quick), 5 (short/medium) or 7 (deep) steps, whose
## depth and cadence come from QBDropTuning. 0 keeps the QB's authored waypoints.
@export var drop_steps: int = 0
## Overrides how deep that drop goes, yards behind the QB's spot; 0 uses the depth
## QBDropTuning gives the step count (a goal-line play keeps a short drop).
@export var drop_depth_yd: float = 0.0


func is_offense() -> bool:
	return formation != null and formation.side == Formation.Side.OFFENSE


## The assignment for this role, or null. Skips empty entries.
func assignment_for(role: StringName) -> PlayAssignment:
	for assignment: PlayAssignment in assignments:
		if assignment != null and assignment.role == role:
			return assignment
	return null


## A role's waypoints converted to formation space (see formation_slot.gd), ready
## for Formation.to_field(). Empty if the role or its assignment is missing.
func waypoints_in_formation_space(role: StringName) -> PackedVector2Array:
	var points := PackedVector2Array()
	var slot := formation.slot_for(role) if formation != null else null
	var assignment := assignment_for(role)
	if slot == null or assignment == null:
		return points
	# Toward the middle is the opposite of the side the player lines up on.
	var inward := 1.0 if slot.offset_yd.x == 0.0 else -signf(slot.offset_yd.x)
	for p: Vector2 in assignment.waypoints_yd:
		points.append(slot.offset_yd + Vector2(p.x * inward, -p.y))
	return points


## The QB's drop in formation space (issue #439): one waypoint `depth_yd` behind his
## spot, keeping the lateral offset of his authored path. Empty if he has no slot.
func drop_waypoints_in_formation_space(role: StringName, depth_yd: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var slot := formation.slot_for(role) if formation != null else null
	var assignment := assignment_for(role)
	if slot == null or assignment == null:
		return points
	var inward := 1.0 if slot.offset_yd.x == 0.0 else -signf(slot.offset_yd.x)
	var lateral := 0.0
	if not assignment.waypoints_yd.is_empty():
		lateral = assignment.waypoints_yd[assignment.waypoints_yd.size() - 1].x
	points.append(slot.offset_yd + Vector2(lateral * inward, depth_yd))
	return points


## Problems with this play, one line each. Empty means valid.
## expected_slots > 0 also checks the formation against the game format.
func validate(expected_slots: int = 0) -> PackedStringArray:
	var errors := PackedStringArray()
	if formation == null:
		errors.append("play '%s' has no formation" % display_name)
		return errors
	errors.append_array(formation.validate(expected_slots))

	var offense := is_offense()
	if category < 0 or category >= Play.Category.size():
		errors.append("play '%s' has an unknown category %d" % [display_name, category])
	elif category not in (OFFENSE_CATEGORIES if offense else DEFENSE_CATEGORIES):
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
		if assignment.kind < 0 or assignment.kind >= PlayAssignment.Kind.size():
			errors.append("play '%s': role %s has an unknown assignment kind %d" % [display_name, assignment.role, assignment.kind])
			continue
		if assignment.kind not in allowed_kinds:
			errors.append("play '%s': role %s has a %s assignment on the wrong side" % [
				display_name, assignment.role, PlayAssignment.Kind.keys()[assignment.kind]])
		if assignment.kind == PlayAssignment.Kind.MAN and assignment.target_role == &"":
			errors.append("play '%s': role %s is in man coverage with no target" % [display_name, assignment.role])
		if assignment.kind in PlayAssignment.WAYPOINT_KINDS and assignment.waypoints_yd.is_empty():
			errors.append("play '%s': role %s has no waypoints" % [display_name, assignment.role])

	for slot: FormationSlot in formation.slots:
		if slot != null and not assigned.has(slot.role):
			errors.append("play '%s': role %s has no assignment" % [display_name, slot.role])

	if not offense and not read_order.is_empty():
		errors.append("play '%s': a defensive play has a read order" % display_name)
	if offense and category in PASS_CATEGORIES and read_order.is_empty():
		errors.append("play '%s': a pass play needs a read order" % display_name)
	if drop_steps not in [0, 3, 5, 7]:
		errors.append("play '%s': drop_steps must be 0, 3, 5 or 7" % display_name)
	elif drop_depth_yd < 0.0 or (drop_depth_yd > 0.0 and drop_steps == 0):
		errors.append("play '%s': drop_depth_yd needs drop_steps and cannot be negative" % display_name)
	elif drop_steps != 0 and not offense:
		errors.append("play '%s': a defensive play has no dropback" % display_name)
	if is_option_play:
		errors.append_array(_option_errors())
	var read: Dictionary[StringName, bool] = {}
	for role: StringName in read_order:
		if read.has(role):
			errors.append("play '%s': read order lists %s twice" % [display_name, role])
		read[role] = true
		var slot := formation.slot_for(role)
		var assignment := assignment_for(role)
		if slot == null:
			errors.append("play '%s': read order role %s is not in the formation" % [display_name, role])
		elif not slot.eligible_receiver:
			errors.append("play '%s': read order role %s is not an eligible receiver" % [display_name, role])
		elif assignment == null or assignment.kind != PlayAssignment.Kind.ROUTE:
			errors.append("play '%s': read order role %s is not running a route" % [display_name, role])
	return errors


## Problems with this play as an option run (#477), one line each.
func _option_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_offense() or category != Play.Category.RUN:
		errors.append("play '%s': an option play must be an offense RUN play" % display_name)
	if is_toss_play:
		errors.append("play '%s': a play is an option or a toss play, not both" % display_name)
	var carriers := 0
	var qb_path := false
	for assignment: PlayAssignment in assignments:
		if assignment == null:
			continue
		if assignment.kind == PlayAssignment.Kind.CARRY:
			carriers += 1
		elif assignment.kind == PlayAssignment.Kind.QB_DROP and not assignment.waypoints_yd.is_empty():
			qb_path = true
	if carriers != 1:
		errors.append("play '%s': an option play needs exactly one CARRY (the pitch back)" % display_name)
	if not qb_path:
		errors.append("play '%s': an option play needs a QB_DROP path to the edge" % display_name)
	return errors


## The same play run to the other side of the field (GDD 06, "flip").
## Empty entries are dropped; validate() reports them on the original.
func flipped() -> Play:
	var copy: Play = duplicate()
	copy.formation = formation.mirrored() if formation != null else null
	var flipped_assignments: Array[PlayAssignment] = []
	for assignment: PlayAssignment in assignments:
		if assignment == null:
			continue
		var slot := formation.slot_for(assignment.role) if formation != null else null
		var on_ball := slot != null and slot.offset_yd.x == 0.0
		flipped_assignments.append(assignment.mirrored(on_ball))
	copy.assignments = flipped_assignments
	copy.read_order = read_order.duplicate()
	return copy
