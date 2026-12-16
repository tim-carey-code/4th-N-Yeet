# CPU decisions for Crush the Carrier. Pure static functions on flat (x, z)
# positions, so tests can check them without bodies. The scene turns the answers
# into move_command, turbo_command, tackle lunges and carrier moves.
# - Hunters run at where the carrier will be (lead), or at a loose ball.
# - The carrier runs away from every hunter, closer ones counting more, and
#   bends back toward the middle near a wall so he is not pinned.
# - Near a hunter the carrier picks a move: hurdle a diver, stiff arm or spin a
#   hunter coming head on, juke one coming from the side.
class_name CrushCarrierBrain
extends RefCounted

enum Move { NONE, JUKE_LEFT, JUKE_RIGHT, SPIN, STIFF_ARM, HURDLE }


## Where a hunter should run: the carrier's spot lead_sec ahead.
static func chase_point(carrier_pos: Vector3, carrier_vel: Vector3, lead_sec: float) -> Vector3:
	return Vector3(carrier_pos.x + carrier_vel.x * lead_sec, 0.0, carrier_pos.z + carrier_vel.z * lead_sec)


## A hunter's own spot beside the carrier's path, so the pack fans out and
## boxes him in instead of all trailing on one line. slot runs -1..1 across the
## hunters; the offset is to the right of his run (or of the hunter's line to
## him when he stands still), and shrinks to nothing as the hunter closes in.
static func flank_point(point: Vector3, carrier_vel: Vector3, hunter_pos: Vector3, slot: float,
		width_m: float, distance_m: float, close_m: float) -> Vector3:
	var run := Vector3(carrier_vel.x, 0.0, carrier_vel.z)
	if run.length() < 0.5:
		run = Vector3(point.x - hunter_pos.x, 0.0, point.z - hunter_pos.z)
	if run.length() < 0.001:
		return point
	var right := run.normalized().cross(Vector3.UP)
	var k := clampf((distance_m - close_m) / maxf(close_m, 0.001), 0.0, 1.0)
	return point + right * slot * width_m * k


## How far ahead to lead a carrier: more the farther away he is, so hunters
## cut him off instead of trailing in a line behind him.
static func lead_for(distance_m: float, lead_per_m: float, max_lead_sec: float) -> float:
	return clampf(distance_m * lead_per_m, 0.0, max_lead_sec)


## How far away a tackle lunge can still reach a carrier: the lunge's own
## reach plus what it gains on him while it flies (lunge speed minus his speed
## away from the hunter, over the windup and the active time). A carrier
## running straight away is only caught from close; one running at the
## hunter is caught from far.
static func lunge_reach(hunter_pos: Vector3, carrier_pos: Vector3, carrier_vel: Vector3,
		lunge_speed_mps: float, lunge_sec: float, reach_m: float) -> float:
	var dir := direction_to(hunter_pos, carrier_pos)
	var away := Vector3(carrier_vel.x, 0.0, carrier_vel.z).dot(dir)
	return reach_m + maxf(lunge_speed_mps - away, 0.0) * lunge_sec


## Unit flat direction from a body to a point, or zero when already there.
static func direction_to(from: Vector3, to: Vector3) -> Vector3:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	return d.normalized() if d.length() > 0.05 else Vector3.ZERO


## The carrier's run direction: away from every hunter (weighted 1 / distance
## squared) plus a push off any wall closer than wall_margin_m. half_size is the
## playing area's half width (x) and half length (y), centered on the origin.
static func flee_direction(carrier_pos: Vector3, hunters: Array[Vector3], half_size: Vector2,
		wall_margin_m: float) -> Vector3:
	var away := Vector3.ZERO
	for h in hunters:
		var d := Vector3(carrier_pos.x - h.x, 0.0, carrier_pos.z - h.z)
		var dist := maxf(d.length(), 0.5)
		away += d.normalized() / (dist * dist) if d.length() > 0.001 else Vector3.ZERO
	var wall := Vector3.ZERO
	if wall_margin_m > 0.0:
		var push_x := _wall_push(carrier_pos.x, half_size.x, wall_margin_m)
		var push_z := _wall_push(carrier_pos.z, half_size.y, wall_margin_m)
		wall = Vector3(push_x, 0.0, push_z)
	if away.length() > 0.0001:
		away = away.normalized()
	var out := away + wall * 1.5
	if out.length() < 0.0001:
		return Vector3.ZERO
	return out.normalized()


## 0 away from the walls, growing to 1 at a wall, pointing back inside.
static func _wall_push(coord: float, half: float, margin: float) -> float:
	var to_wall := half - absf(coord)
	if to_wall >= margin:
		return 0.0
	var k := 1.0 - clampf(to_wall / margin, 0.0, 1.0)
	return -signf(coord) * k


## The nearest hunter spot to a point, and its distance. Returns {"index": -1}
## when there are none.
static func nearest(point: Vector3, others: Array[Vector3]) -> Dictionary:
	var best := -1
	var best_d := INF
	for i in others.size():
		var d := Vector2(others[i].x - point.x, others[i].z - point.z).length()
		if d < best_d:
			best = i
			best_d = d
	return {"index": best, "distance": best_d}


## The move a carrier should try against one hunter. carrier_vel is his run;
## hunter_pos is the hunter; hunter_diving is true when that hunter is in a
## dive or lunge. roll is 0..1 (the caller's random number) and picks between
## equally good moves.
static func pick_move(carrier_pos: Vector3, carrier_vel: Vector3, hunter_pos: Vector3,
		hunter_diving: bool, roll: float) -> Move:
	if hunter_diving:
		return Move.HURDLE
	var run := Vector3(carrier_vel.x, 0.0, carrier_vel.z)
	var to_hunter := Vector3(hunter_pos.x - carrier_pos.x, 0.0, hunter_pos.z - carrier_pos.z)
	if run.length() < 0.5 or to_hunter.length() < 0.001:
		return Move.SPIN
	var fwd := run.normalized()
	var side := fwd.cross(Vector3.UP)  # right of the run
	var ahead := fwd.dot(to_hunter.normalized())
	if ahead > 0.6:
		return Move.STIFF_ARM if roll < 0.5 else Move.SPIN
	# A hunter from the side: juke away from him.
	return Move.JUKE_LEFT if side.dot(to_hunter) > 0.0 else Move.JUKE_RIGHT
