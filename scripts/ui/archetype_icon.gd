# A compact icon for a player archetype (issue #380), drawn in code so the stat
# table needs no art files: lightning for Speedster, hands for Possession, a fist
# for Bruiser, a crosshair for Field General, a zigzag for Scrambler, wings for
# Ballhawk, a burst for Enforcer, a shield for Anchor and a split diamond for
# Hybrid. Shapes are in a 0 to 1 square and scale to the control's size.
class_name ArchetypeIcon
extends Control

## A PlayerData.Archetype value.
@export var archetype: int = PlayerData.Archetype.SPEEDSTER:
	set(value):
		archetype = value
		queue_redraw()
@export var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()


## The shapes of an archetype: an Array of {"fill": bool, "points": PackedVector2Array}
## in the 0 to 1 square. Empty for an unknown archetype. Public so tests can check
## every archetype has a drawing inside the square.
static func shapes_for(id: int) -> Array[Dictionary]:
	match id:
		PlayerData.Archetype.SPEEDSTER:
			return [_fill([0.58, 0.0, 0.18, 0.56, 0.46, 0.56, 0.36, 1.0, 0.84, 0.38, 0.54, 0.38])]
		PlayerData.Archetype.POSSESSION:
			# Two open hands cupped toward each other.
			return [
				_fill([0.0, 0.2, 0.34, 0.2, 0.34, 0.8, 0.16, 0.8, 0.0, 0.6]),
				_fill([1.0, 0.2, 0.66, 0.2, 0.66, 0.8, 0.84, 0.8, 1.0, 0.6]),
			]
		PlayerData.Archetype.BRUISER:
			# A fist: a block with a row of knuckles on top.
			return [
				_fill([0.12, 0.38, 0.88, 0.38, 0.88, 0.92, 0.12, 0.92]),
				_fill([0.12, 0.38, 0.12, 0.1, 0.34, 0.1, 0.34, 0.38]),
				_fill([0.38, 0.38, 0.38, 0.04, 0.62, 0.04, 0.62, 0.38]),
				_fill([0.66, 0.38, 0.66, 0.1, 0.88, 0.1, 0.88, 0.38]),
			]
		PlayerData.Archetype.FIELD_GENERAL:
			return [
				_line(_circle(Vector2(0.5, 0.5), 0.34, 16)),
				_line([0.5, 0.0, 0.5, 1.0]),
				_line([0.0, 0.5, 1.0, 0.5]),
			]
		PlayerData.Archetype.SCRAMBLER:
			return [_line([0.04, 0.9, 0.34, 0.1, 0.5, 0.9, 0.66, 0.1, 0.96, 0.9])]
		PlayerData.Archetype.BALLHAWK:
			# Wings: two swept-back chevrons.
			return [
				_fill([0.5, 0.2, 0.0, 0.0, 0.18, 0.62, 0.5, 0.5]),
				_fill([0.5, 0.2, 1.0, 0.0, 0.82, 0.62, 0.5, 0.5]),
				_fill([0.42, 0.52, 0.58, 0.52, 0.5, 1.0]),
			]
		PlayerData.Archetype.ENFORCER:
			# An eight-point burst.
			var burst: Array[float] = []
			for i in 16:
				var radius := 0.5 if i % 2 == 0 else 0.24
				var a := TAU * float(i) / 16.0
				burst.append_array([0.5 + cos(a) * radius, 0.5 + sin(a) * radius])
			return [_fill(burst)]
		PlayerData.Archetype.ANCHOR:
			return [_fill([0.1, 0.0, 0.9, 0.0, 0.9, 0.5, 0.5, 1.0, 0.1, 0.5])]
		PlayerData.Archetype.HYBRID:
			return [
				_fill([0.5, 0.0, 1.0, 0.5, 0.5, 0.5]),
				_fill([0.5, 0.5, 0.0, 0.5, 0.5, 1.0]),
				_line([0.5, 0.0, 1.0, 0.5, 0.5, 1.0, 0.0, 0.5, 0.5, 0.0]),
			]
	return []


func _draw() -> void:
	var side := minf(size.x, size.y)
	if side <= 0.0:
		return
	var origin := (size - Vector2(side, side)) / 2.0
	for shape in shapes_for(archetype):
		var points := PackedVector2Array()
		for p: Vector2 in shape["points"]:
			points.append(origin + p * side)
		if shape["fill"]:
			draw_colored_polygon(points, color)
		else:
			draw_polyline(points, color, maxf(1.0, side * 0.12))


static func _fill(coords: Array) -> Dictionary:
	return {"fill": true, "points": _points(coords)}


static func _line(coords: Variant) -> Dictionary:
	return {"fill": false, "points": coords if coords is PackedVector2Array else _points(coords)}


static func _points(coords: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, coords.size() - 1, 2):
		out.append(Vector2(coords[i], coords[i + 1]))
	return out


static func _circle(centre: Vector2, radius: float, segments: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in segments + 1:
		var a := TAU * float(i) / float(segments)
		out.append(centre + Vector2(cos(a), sin(a)) * radius)
	return out
