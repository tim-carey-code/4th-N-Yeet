# Small play diagram for the Play Picker (issue #114): the formation's players as
# dots and each assignment as a line, drawn from Play data in the team's own view
# (the line of scrimmage on top, downfield up, own goal at the bottom).
# Routes, carries, QB drops and blitzes are arrowed lines; zone drops are a ring.
# Molten Steel look (#796): chalk lines on a dark steel plate, players as rings,
# the ball carrier's path molten.
class_name PlayDiagram
extends Control

const BACKGROUND := Color(0.118, 0.129, 0.141, 1.0)
const BACKGROUND_TOP := Color(0.169, 0.184, 0.2, 1.0)
const LOS_COLOR := Color(0.655, 0.678, 0.698, 0.6)
const DOT_COLOR := Color(0.957, 0.965, 0.973, 1.0)
const RECEIVER_COLOR := Color(1.0, 0.604, 0.235, 1.0)
const ROUTE_COLOR := Color(0.957, 0.965, 0.973, 0.92)
const CARRY_COLOR := Color(1.0, 0.416, 0.075, 1.0)
const BLITZ_COLOR := Color(1.0, 0.4, 0.4, 1.0)
const ZONE_COLOR := Color(1.0, 1.0, 1.0, 0.55)
## The drawn area always covers at least this much (yards), so a short play is
## not blown up.
const MIN_EXTENT_YD := Vector2(24.0, 16.0)
const PADDING_PX := 8.0
const DOT_RADIUS_PX := 5.0
const LINE_WIDTH_PX := 3.0

var play: Play = null


## Shows this play (null clears the diagram).
func set_play(p_play: Play) -> void:
	play = p_play
	queue_redraw()


## One entry per assignment that draws as a line: {role, kind, points} with the
## points in formation space (starting at the player's slot), yards.
static func lines_for(p_play: Play) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p_play == null or p_play.formation == null:
		return out
	for assignment: PlayAssignment in p_play.assignments:
		if assignment == null or assignment.kind not in PlayAssignment.WAYPOINT_KINDS:
			continue
		var slot := p_play.formation.slot_for(assignment.role)
		if slot == null:
			continue
		var points := PackedVector2Array([slot.offset_yd])
		points.append_array(p_play.waypoints_in_formation_space(assignment.role))
		out.append({&"role": assignment.role, &"kind": assignment.kind, &"points": points})
	return out


## The zone drops: {role, point} with the landmark in formation space, yards.
static func zones_for(p_play: Play) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p_play == null:
		return out
	for assignment: PlayAssignment in p_play.assignments:
		if assignment != null and assignment.kind == PlayAssignment.Kind.ZONE:
			out.append({&"role": assignment.role, &"point": assignment.zone_landmark_yd})
	return out


## The yard rectangle the diagram covers: every slot, line and zone, the line of
## scrimmage and MIN_EXTENT_YD, centered.
static func bounds_for(p_play: Play) -> Rect2:
	var lo := Vector2(0.0, 0.0)
	var hi := Vector2(0.0, 0.0)
	if p_play != null and p_play.formation != null:
		for slot: FormationSlot in p_play.formation.slots:
			if slot != null:
				lo = lo.min(slot.offset_yd)
				hi = hi.max(slot.offset_yd)
	for line: Dictionary in lines_for(p_play):
		for point: Vector2 in line[&"points"]:
			lo = lo.min(point)
			hi = hi.max(point)
	for zone: Dictionary in zones_for(p_play):
		lo = lo.min(zone[&"point"])
		hi = hi.max(zone[&"point"])
	var size := (hi - lo).max(MIN_EXTENT_YD)
	var center := (lo + hi) / 2.0
	return Rect2(center - size / 2.0, size)


## Where a formation-space point lands inside a control of this size.
static func to_screen(point_yd: Vector2, bounds: Rect2, control_size: Vector2) -> Vector2:
	var inner := (control_size - Vector2.ONE * PADDING_PX * 2.0).max(Vector2.ONE)
	var scale := minf(inner.x / bounds.size.x, inner.y / bounds.size.y)
	var origin := control_size / 2.0 - (bounds.position + bounds.size / 2.0) * scale
	return origin + point_yd * scale


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, size.y * 0.45)), BACKGROUND_TOP.lerp(BACKGROUND, 0.4))
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 2.0)), Color(1, 1, 1, 0.12))
	if play == null or play.formation == null:
		return
	var bounds := bounds_for(play)
	var los_left := to_screen(Vector2(bounds.position.x, 0.0), bounds, size)
	var los_right := to_screen(Vector2(bounds.end.x, 0.0), bounds, size)
	draw_dashed_line(los_left, los_right, LOS_COLOR, LINE_WIDTH_PX * 0.6, 8.0)
	for zone: Dictionary in zones_for(play):
		draw_arc(to_screen(zone[&"point"], bounds, size), DOT_RADIUS_PX * 2.5, 0.0, TAU, 20, ZONE_COLOR, LINE_WIDTH_PX)
	for line: Dictionary in lines_for(play):
		var color := ROUTE_COLOR
		if line[&"kind"] == PlayAssignment.Kind.CARRY:
			color = CARRY_COLOR
		elif line[&"kind"] == PlayAssignment.Kind.BLITZ:
			color = BLITZ_COLOR
		var pts := PackedVector2Array()
		for point: Vector2 in line[&"points"]:
			pts.append(to_screen(point, bounds, size))
		draw_polyline(pts, color, LINE_WIDTH_PX, true)
		_draw_arrow_head(pts, color)
	for slot: FormationSlot in play.formation.slots:
		if slot == null:
			continue
		var c := RECEIVER_COLOR if slot.eligible_receiver else DOT_COLOR
		var at := to_screen(slot.offset_yd, bounds, size)
		draw_circle(at, DOT_RADIUS_PX, BACKGROUND)
		draw_arc(at, DOT_RADIUS_PX - 1.0, 0.0, TAU, 16, c, 2.0, true)


func _draw_arrow_head(pts: PackedVector2Array, color: Color) -> void:
	if pts.size() < 2:
		return
	var tip := pts[pts.size() - 1]
	var dir := (tip - pts[pts.size() - 2]).normalized()
	if dir == Vector2.ZERO:
		return
	var side := dir.orthogonal() * 5.0
	draw_colored_polygon(PackedVector2Array([tip + dir * 6.0, tip - dir * 3.0 + side, tip - dir * 3.0 - side]), color)
