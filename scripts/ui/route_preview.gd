# The called play's routes drawn as arrows on the turf before the snap (issue
# #276). Only meshes: no collision, area or physics nodes. Match shows it to the
# human's offense during PRE_SNAP and hides it on the snap; this node only draws
# what it is told with sync().
#
# The paths use the same conversion the offense AI and the play diagram use
# (Play.waypoints_in_formation_space, Formation.to_field, then the field to world
# mapping Match uses to line the players up), so arrows start where the players
# stand, and a flipped play (Play.flipped()) draws mirrored with no extra work.
class_name RoutePreview
extends Node3D

enum Rank { PRIMARY, SECONDARY, RUN }

## One arrow: a role's path in world meters, flat above the turf.
class RoutePath extends RefCounted:
	var role: StringName = &""
	var rank: Rank = Rank.SECONDARY
	var points := PackedVector3Array()

const DEFAULT_TUNING := preload("res://data/ui/route_preview_tuning.tres")
## The assignments that move along a path worth drawing. Blocks stay put.
const DRAWN_KINDS: Array[PlayAssignment.Kind] = [
	PlayAssignment.Kind.ROUTE, PlayAssignment.Kind.CARRY, PlayAssignment.Kind.QB_DROP]

@export var tuning: RoutePreviewTuning = DEFAULT_TUNING

## The paths drawn now, for tests.
var paths: Array[RoutePath] = []

var _mesh_instance: MeshInstance3D
var _built_play: Play = null
var _built_los_yd := 0.0
var _built_dir := 0
var _built_arena: ArenaData = null


func _ready() -> void:
	top_level = true
	for e in tuning.validate():
		push_error("RoutePreview: invalid tuning: %s" % e)
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "Arrows"
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_instance)
	visible = false


## Shows the play's arrows, or hides and clears them when `show` is false or
## there is no play. It rebuilds only when the play (the same object), the line
## of scrimmage, the attack direction or the arena changed.
func sync(play: Play, los_field_yd: float, attack_dir: int, arena: ArenaData, show: bool) -> void:
	if not show or play == null or arena == null or not play.is_offense():
		_clear()
		return
	if play != _built_play or not is_equal_approx(los_field_yd, _built_los_yd) \
			or attack_dir != _built_dir or arena != _built_arena:
		_built_play = play
		_built_los_yd = los_field_yd
		_built_dir = attack_dir
		_built_arena = arena
		paths = build_paths(play, los_field_yd, attack_dir, arena, tuning.height_m)
		_mesh_instance.mesh = _build_mesh(paths)
	visible = true


## True while arrows are drawn.
func is_showing() -> bool:
	return visible and not paths.is_empty()


## Number of vertices in the drawn mesh, for tests.
func vertex_count() -> int:
	var mesh := _mesh_instance.mesh as ArrayMesh if _mesh_instance != null else null
	if mesh == null:
		return 0
	var total := 0
	for surface in mesh.get_surface_count():
		total += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return total


## Every drawn assignment's path for an offensive play, in world meters at
## height_m. Paths start at the player's spot and run through each waypoint. The
## first read in read_order is PRIMARY, a carrier's path is RUN, the rest
## SECONDARY. Public and static so tests can check the geometry without a scene.
static func build_paths(play: Play, los_field_yd: float, attack_dir: int, arena: ArenaData,
		height_m: float = 0.06) -> Array[RoutePath]:
	var out: Array[RoutePath] = []
	if play == null or play.formation == null or arena == null:
		return out
	var first_read: StringName = play.read_order[0] if not play.read_order.is_empty() else &""
	for assignment: PlayAssignment in play.assignments:
		if assignment == null or assignment.kind not in DRAWN_KINDS:
			continue
		var slot := play.formation.slot_for(assignment.role)
		if slot == null:
			continue
		var spots := PackedVector2Array([slot.offset_yd])
		spots.append_array(play.waypoints_in_formation_space(assignment.role))
		if spots.size() < 2:
			continue
		var path := RoutePath.new()
		path.role = assignment.role
		if assignment.kind == PlayAssignment.Kind.CARRY:
			path.rank = Rank.RUN
		elif assignment.role == first_read:
			path.rank = Rank.PRIMARY
		for spot: Vector2 in spots:
			var world := LiveBallPort.yd_to_world(Formation.to_field(spot, los_field_yd, attack_dir, 0.0), arena)
			path.points.append(Vector3(world.x, height_m, world.z))
		out.append(path)
	return out


func _clear() -> void:
	visible = false
	paths = []
	_built_play = null
	_built_arena = null
	if _mesh_instance != null:
		_mesh_instance.mesh = null


## One surface per rank that has a path, each with its own flat colour. Lines are
## quads (GL lines are one pixel wide) and each path ends in an arrowhead.
func _build_mesh(drawn: Array[RoutePath]) -> ArrayMesh:
	var result := ArrayMesh.new()
	for rank: Rank in [Rank.PRIMARY, Rank.SECONDARY, Rank.RUN]:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		for path in drawn:
			if path.rank == rank:
				_add_path(path.points, verts, normals, indices)
		if verts.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = _color_for(rank)
		result.surface_set_material(result.get_surface_count() - 1, material)
	return result


func _color_for(rank: Rank) -> Color:
	match rank:
		Rank.PRIMARY: return tuning.primary_color
		Rank.RUN: return tuning.run_color
	return tuning.secondary_color


func _add_path(points: PackedVector3Array, verts: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array) -> void:
	var half := tuning.line_width_m / 2.0
	var last := points.size() - 2
	for i in points.size() - 1:
		var from := points[i]
		var to := points[i + 1]
		var along := to - from
		along.y = 0.0
		var length := along.length()
		if length < 0.001:
			continue
		var dir := along / length
		var side := Vector3(-dir.z, 0.0, dir.x) * half
		if i > 0:
			# Overlap the corner a little so a bend leaves no gap.
			from -= dir * half
		var line_end := to
		if i == last:
			# The arrowhead takes the end of the last line.
			line_end = to - dir * minf(tuning.arrow_length_m, length)
			_add_arrowhead(to, dir, verts, normals, indices)
		_add_quad(from - side, from + side, line_end + side, line_end - side, verts, normals, indices)


func _add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, verts: PackedVector3Array,
		normals: PackedVector3Array, indices: PackedInt32Array) -> void:
	var base := verts.size()
	verts.append_array([a, b, c, d])
	for i in 4:
		normals.append(Vector3.UP)
	indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


func _add_arrowhead(tip: Vector3, dir: Vector3, verts: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array) -> void:
	var back := tip - dir * tuning.arrow_length_m
	var side := Vector3(-dir.z, 0.0, dir.x) * (tuning.arrow_width_m / 2.0)
	var base := verts.size()
	verts.append_array([tip, back + side, back - side])
	for i in 3:
		normals.append(Vector3.UP)
	indices.append_array([base, base + 1, base + 2])
