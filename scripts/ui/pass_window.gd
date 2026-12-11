# What a receiver's pass window looks like to the QB (issue #479): is he wide
# open, in a wall-catch spot, double-covered or out of the QB's throw range.
# Node-free: positions in, flags out, so the HUD and the tests share it and no
# visuals live in gameplay scripts. Distances are flat (x and z), in meters.
class_name PassWindow
extends RefCounted

## Bit flags. OPEN and COVERED never come together; WALL and OUT_OF_RANGE can
## join either.
const OPEN := 1
const WALL := 2
const COVERED := 4
const OUT_OF_RANGE := 8


## The flags for one receiver. `defenders` are the other team's positions.
## `max_range_m` is the QB's effective throw range; `wall_range_m` how close a
## receiver must stand to a wall to wall-catch (WallMoveTuning.wall_catch_range_m).
static func evaluate(qb_pos: Vector3, receiver_pos: Vector3, defenders: Array, arena: ArenaData,
		max_range_m: float, wall_range_m: float, t: HudTuning) -> int:
	var flags := 0
	var nearest := INF
	var close := 0
	for d: Vector3 in defenders:
		var gap := _flat(d, receiver_pos)
		nearest = minf(nearest, gap)
		if gap <= t.double_cover_radius_m:
			close += 1
	if close >= 2:
		flags |= COVERED
	elif nearest >= t.open_separation_m:
		flags |= OPEN
	if _flat(qb_pos, receiver_pos) > max_range_m:
		flags |= OUT_OF_RANGE
	if in_wall_window(receiver_pos, arena, wall_range_m):
		flags |= WALL
	return flags


## True when a receiver stands within `range_m` of a wall a wall move works on:
## not a chain-link fence and not inside a corner's no-wall-moves zone.
static func in_wall_window(pos: Vector3, arena: ArenaData, range_m: float) -> bool:
	if arena == null or arena.wall_surfaces.size() != ArenaData.Wall.size():
		return false
	var half_w := arena.total_width_m() / 2.0
	var half_l := arena.total_length_m() / 2.0
	var corner := arena.corner_no_wall_moves_m
	# [wall, distance to it, position along it, half its length]
	var walls := [
		[ArenaData.Wall.LEFT_SIDE, half_w - pos.x, pos.z, half_l],
		[ArenaData.Wall.RIGHT_SIDE, half_w + pos.x, pos.z, half_l],
		[ArenaData.Wall.HOME_END, half_l + pos.z, pos.x, half_w],
		[ArenaData.Wall.AWAY_END, half_l - pos.z, pos.x, half_w],
	]
	for w: Array in walls:
		if w[1] < 0.0 or w[1] > range_m:
			continue
		if arena.wall_surfaces[w[0]] == ArenaData.WallSurface.CHAINLINK:
			continue
		if half_w <= 0.0 or absf(w[2]) > w[3] - corner:
			continue
		return true
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
