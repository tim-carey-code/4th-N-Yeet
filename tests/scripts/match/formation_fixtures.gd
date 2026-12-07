# Formations and plays built in code for the match tests. Not a test suite.
# The real playbook lives in data/plays/ and data/formations/ (issue #23).
class_name FormationFixtures
extends RefCounted


static func slot(role: StringName, x: float, y: float, button: int = 0) -> FormationSlot:
	var s := FormationSlot.new()
	s.role = role
	s.offset_yd = Vector2(x, y)
	s.eligible_receiver = button > 0
	s.receiver_button = button
	return s


static func formation(name: String, side: Formation.Side, slot_list: Array[FormationSlot]) -> Formation:
	var f := Formation.new()
	f.display_name = name
	f.side = side
	f.slots = slot_list
	return f


## A 7-player shotgun spread like GDD 06's Gun Spread.
static func gun_spread_7() -> Formation:
	return formation("Test Gun Spread", Formation.Side.OFFENSE, [
		slot(&"C", 0, 0),
		slot(&"G", 1.5, 0),
		slot(&"QB", 0, 5),
		slot(&"HB", 1.5, 5, 1),
		slot(&"WR1", -15, 0, 2),
		slot(&"SL", -8, 1, 3),
		slot(&"WR2", 15, 0, 4),
	])


## An 11-player formation, to prove nothing assumes 7.
static func pro_set_11() -> Formation:
	return formation("Test Pro Set", Formation.Side.OFFENSE, [
		slot(&"C", 0, 0), slot(&"LG", -1.5, 0), slot(&"RG", 1.5, 0),
		slot(&"LT", -3, 0), slot(&"RT", 3, 0), slot(&"TE", 4.5, 0, 1),
		slot(&"QB", 0, 1), slot(&"FB", 0, 4), slot(&"HB", 0, 7, 2),
		slot(&"WR1", -18, 0, 3), slot(&"WR2", 18, 1, 4),
	])


static func cover_7() -> Formation:
	return formation("Test Nickel", Formation.Side.DEFENSE, [
		slot(&"DL1", -1, 1), slot(&"DL2", 1, 1),
		slot(&"LB1", -4, 5), slot(&"LB2", 4, 5),
		slot(&"CB1", -15, 6), slot(&"CB2", 15, 6),
		slot(&"S", 0, 12),
	])


static func assignment(role: StringName, kind: PlayAssignment.Kind, points: PackedVector2Array = PackedVector2Array()) -> PlayAssignment:
	var a := PlayAssignment.new()
	a.role = role
	a.kind = kind
	a.waypoints_yd = points
	return a


## A valid quick pass for gun_spread_7: slants plus a flat. Waypoints use the
## GDD 06 convention: relative to the player's start, x toward the middle, y downfield.
static func slant_flat() -> Play:
	var p := Play.new()
	p.display_name = "Test Slant Flat"
	p.category = Play.Category.SHORT
	p.formation = gun_spread_7()
	var list: Array[PlayAssignment] = [
		assignment(&"C", PlayAssignment.Kind.BLOCK),
		assignment(&"G", PlayAssignment.Kind.BLOCK),
		assignment(&"QB", PlayAssignment.Kind.QB_DROP, PackedVector2Array([Vector2(0, -3)])),
		assignment(&"HB", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(-6, 2)])),
		assignment(&"WR1", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(0, 3), Vector2(4, 8)])),
		assignment(&"SL", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(-2, 2), Vector2(-8, 3)])),
		assignment(&"WR2", PlayAssignment.Kind.ROUTE, PackedVector2Array([Vector2(0, 3), Vector2(4, 8)])),
	]
	p.assignments = list
	var reads: Array[StringName] = [&"WR1", &"SL", &"WR2", &"HB"]
	p.read_order = reads
	return p
