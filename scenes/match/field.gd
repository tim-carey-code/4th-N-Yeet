# Blockout field built entirely from an ArenaData resource
# (docs/gdd/04-field-walls-and-physics.md). Swap the arena and call build() to
# resize everything; nothing here assumes 7v7.
#
# Axes: origin at the center of the field, +Z runs downfield from the home goal
# line to the away goal line, X runs across, y = 0 is the turf. 1 unit = 1 meter.
# Godot is right-handed, so facing downfield (+Z) the home team's left sideline
# is at +X and its right sideline at -X.
#
# Walls are split into a middle segment and a corner segment at each end. Corner
# segments are corner_no_wall_moves_m long (measured from the inside corner),
# carry the metadata "wall_moves_allowed" = false and are in the group
# "no_wall_moves". Wall surface type is read from the physics layer; use
# surface_of() and allows_wall_moves() rather than checking layers by hand.
class_name Field
extends Node3D

## Physics layer numbers, mirroring [layer_names] in project.godot.
const LAYER_GROUND := 1
const LAYER_WALL_CONCRETE := 2
const LAYER_WALL_PADDED := 3
const LAYER_WALL_CHAINLINK := 4
const LAYER_PLAYER := 5
const LAYER_BALL := 6

## Layer for each ArenaData.WallSurface, in enum order.
const SURFACE_LAYERS: Array[int] = [LAYER_WALL_CONCRETE, LAYER_WALL_PADDED, LAYER_WALL_CHAINLINK]
## Collision mask with every wall layer, for wall raycasts and shape queries.
const WALL_COLLISION_MASK := (1 << (LAYER_WALL_CONCRETE - 1)) | (1 << (LAYER_WALL_PADDED - 1)) | (1 << (LAYER_WALL_CHAINLINK - 1))
## surface_of() result for anything that isn't a wall.
const NOT_A_WALL := -1
const NO_WALL_MOVES_GROUP := &"no_wall_moves"
const WALL_MOVES_META := &"wall_moves_allowed"
## Every hotspot panel joins this group, so tests and tools can find them.
const WALL_HOTSPOT_GROUP := &"wall_hotspot_panels"

# Blockout look only, not gameplay tuning.
const WALL_THICKNESS_M := 0.3
const GROUND_DEPTH_M := 1.0
const LINE_WIDTH_M := 0.3
const LINE_LIFT_M := 0.01
const TURF_COLOR := Color(0.18, 0.42, 0.2)
const END_ZONE_COLOR := Color(0.12, 0.3, 0.5)
const APRON_COLOR := Color(0.3, 0.3, 0.3)
const CHALK_COLOR := Color(0.95, 0.95, 0.95)
const FIRST_DOWN_COLOR := Color(1.0, 0.85, 0.1)
## The line of scrimmage (#538): blue, so it never reads as the yellow line to gain.
const SCRIMMAGE_COLOR := Color(0.2, 0.45, 1.0)
## The hotspot panels (issue #516): an amber glow band on the wall, no text.
const HOTSPOT_COLOR := Color(1.0, 0.55, 0.1)
const HOTSPOT_EMISSION_ENERGY := 1.6
const HOTSPOT_BAND_HEIGHT_M := 1.5
## Bottom of the band above the turf.
const HOTSPOT_BAND_LIFT_M := 0.5
## The panel sits this far off the wall face, so it never z-fights with it.
const HOTSPOT_FACE_OFFSET_M := 0.03

const DEFAULT_ARENA := preload("res://data/arenas/capsule_7v7.tres")
const DEFAULT_LOOK := preload("res://data/arenas/arena_look.tres")

@export var arena: ArenaData = DEFAULT_ARENA
## Wall materials and floodlight look (issue #799). Visual only: wall size,
## height, collision and layers always come from `arena`.
@export var look: ArenaLook = DEFAULT_LOOK
## Adds the visual arena dressing (stands, crowd, panels, towers, jumbotrons) from
## scenes/match/arena_dressing.gd. It never has collision. Turn off for physics
## tests or tools that only want the blockout.
@export var dressing_enabled: bool = true
## Builds the arena's knockable street props (issue #557). They have physics but
## never block a player or the ball. Turn off for tests that want a bare field.
@export var props_enabled: bool = true

var _built: Node3D
## One wall material per surface type, shared by every segment; reset on build().
var _wall_materials: Dictionary = {}
## The one yellow first-down line; see set_active_first_down_yd().
var first_down_marker: MeshInstance3D
## The one blue line of scrimmage; see set_line_of_scrimmage_yd() (#538).
var scrimmage_marker: MeshInstance3D


func _ready() -> void:
	build()


## (Re)builds the field from `arena`. Returns false and builds nothing if the
## arena data is missing or invalid.
func build() -> bool:
	if _built != null:
		# Detach now so the old walls stop colliding; free at the end of the frame
		# in case a collision from this frame still points at them.
		remove_child(_built)
		_built.queue_free()
		_built = null
	if arena == null:
		push_error("Field: no arena data")
		return false
	var errors := arena.validate()
	if not errors.is_empty():
		for e in errors:
			push_error("Field: invalid arena: %s" % e)
		return false
	_wall_materials.clear()
	_built = Node3D.new()
	_built.name = "Built"
	add_child(_built)
	_build_ground()
	_build_lines()
	_build_walls()
	_build_hotspots()
	if props_enabled:
		_build_props()
	if dressing_enabled:
		_built.add_child(ArenaDressing.create(arena, look))
		_built.add_child(ArenaSkyline.create(arena))
	return true


## Z of a point `yards` downfield from the home goal line.
func z_for_yards(yards: float) -> float:
	return -arena.field_length_m() / 2.0 + ArenaData.yd_to_m(yards)


## Every place a first-down line can sit on a fixed-line arena, in yards from the home goal line:
## each fixed line in the arena data plus its mirror, since each team attacks the
## other way. Sorted, no duplicates. Empty for arenas without fixed lines, whose
## line to gain moves with the line of scrimmage (docs/decisions/0011).
func painted_first_down_yards() -> PackedFloat32Array:
	var out: Array[float] = []
	for yards: float in arena.first_down_lines_yd:
		for y: float in [yards, arena.field_length_yd - yards]:
			if not out.any(func(v: float) -> bool: return absf(v - y) < 0.001):
				out.append(y)
	out.sort()
	return PackedFloat32Array(out)


## White yard lines, in yards from the home goal line: every multiple of the
## arena's spacing strictly between the goal lines. The yellow first-down marker
## is drawn over a white line, never instead of one.
func yard_marker_yards() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var spacing := arena.yard_marker_spacing_yd
	var yards := spacing
	while yards < arena.field_length_yd - 0.001:
		out.append(yards)
		yards += spacing
	return out


## The wall surface (an ArenaData.WallSurface) of a collider, read from its
## physics layer, or NOT_A_WALL.
static func surface_of(collider: Variant) -> int:
	# Variant, not Object: a freed collider (say, from a collision reported this
	# frame on a field that was just rebuilt) must not error at the call.
	if typeof(collider) != TYPE_OBJECT or not is_instance_valid(collider):
		return NOT_A_WALL
	var body := collider as CollisionObject3D
	if body == null:
		return NOT_A_WALL
	for surface in SURFACE_LAYERS.size():
		if body.get_collision_layer_value(SURFACE_LAYERS[surface]):
			return surface
	return NOT_A_WALL


## True if this wall surface type (ArenaData.WallSurface) allows wall moves.
static func surface_allows_wall_moves(surface: int) -> bool:
	return surface != NOT_A_WALL and surface != ArenaData.WallSurface.CHAINLINK


## True if wall run / jump / catch / throw are allowed on this collider: a wall
## that isn't chain-link and isn't inside a corner zone.
static func allows_wall_moves(collider: Variant) -> bool:
	var surface := surface_of(collider)
	if not surface_allows_wall_moves(surface):
		return false
	return bool((collider as Node).get_meta(WALL_MOVES_META, true))


func _build_props() -> void:
	var holder := Node3D.new()
	holder.name = "Props"
	_built.add_child(holder)
	for data: PropData in arena.props:
		var prop := StreetProp.create(data)
		if prop != null:
			holder.add_child(prop)


func _build_ground() -> void:
	var w := arena.total_width_m()
	var l := arena.total_length_m()
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(LAYER_GROUND, true)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, GROUND_DEPTH_M, l)
	shape.shape = box
	shape.position.y = -GROUND_DEPTH_M / 2.0
	body.add_child(shape)
	_built.add_child(body)
	# Paint: apron under everything, turf between the sidelines, end zones on top.
	var field_w := arena.field_width_m()
	var ez := ArenaData.yd_to_m(arena.end_zone_depth_yd)
	var half_field := arena.field_length_m() / 2.0
	_plane(body, "Apron", Vector2(w, l), Vector3.ZERO, APRON_COLOR)
	# Neon Raccoon look (#445): textured turf and end zones, then logo and graffiti decals.
	var turf := _plane(body, "Turf", Vector2(field_w, l), Vector3(0, 0.002, 0), TURF_COLOR)
	turf.material_override = FieldSurface.turf_material(Vector2(field_w, l))
	for ez_z: float in [-half_field - ez / 2.0, half_field + ez / 2.0]:
		var zone := _plane(body, "HomeEndZone" if ez_z < 0.0 else "AwayEndZone",
			Vector2(field_w, ez), Vector3(0, 0.004, ez_z), END_ZONE_COLOR)
		zone.material_override = FieldSurface.end_zone_material(Vector2(field_w, ez))
	body.add_child(FieldSurface.build_decals(arena))


func _build_lines() -> void:
	var lines := Node3D.new()
	lines.name = "Lines"
	_built.add_child(lines)
	var field_w := arena.field_width_m()
	var half_field := arena.field_length_m() / 2.0
	var l := arena.total_length_m()
	for z: float in [-half_field, half_field]:
		_plane(lines, "GoalLine_%+.1f" % z, Vector2(field_w, LINE_WIDTH_M), Vector3(0, LINE_LIFT_M, z), CHALK_COLOR)
	for x: float in [-field_w / 2.0, field_w / 2.0]:
		_plane(lines, "Sideline_%+.1f" % x, Vector2(LINE_WIDTH_M, l), Vector3(x, LINE_LIFT_M, 0), CHALK_COLOR)
	for yards: float in yard_marker_yards():
		var marker := _plane(lines, "YardLine_%dyd" % roundi(yards), Vector2(field_w, LINE_WIDTH_M / 2.0),
			Vector3(0, LINE_LIFT_M, z_for_yards(yards)), CHALK_COLOR)
		marker.add_to_group(&"yard_markers")
		marker.set_meta(&"yards_from_home_goal", yards)
	# One yellow marker, moved by set_active_first_down_yd(); hidden until then.
	first_down_marker = _plane(lines, "FirstDownMarker", Vector2(field_w, LINE_WIDTH_M * 2.0),
		Vector3(0, LINE_LIFT_M * 2.0, 0), FIRST_DOWN_COLOR)
	first_down_marker.add_to_group(&"first_down_lines")
	first_down_marker.visible = false
	# Under the yellow line (same height would z-fight) and over the yard chalk.
	scrimmage_marker = _plane(lines, "ScrimmageMarker", Vector2(field_w, LINE_WIDTH_M * 2.0),
		Vector3(0, LINE_LIFT_M * 1.5, 0), SCRIMMAGE_COLOR)
	scrimmage_marker.add_to_group(&"scrimmage_lines")
	scrimmage_marker.visible = false


## Shows the single yellow first-down marker at `yards` from the home goal line,
## or hides it when `yards` is outside the field (goal to go, tries).
func set_active_first_down_yd(yards: float) -> void:
	if first_down_marker == null:
		return
	var on_field := yards > 0.001 and yards < arena.field_length_yd - 0.001
	first_down_marker.visible = on_field
	if on_field:
		first_down_marker.position.z = z_for_yards(yards)
		first_down_marker.set_meta(&"yards_from_home_goal", yards)


## Shows the single blue line of scrimmage at `yards` from the home goal line, or
## hides it when `yards` is outside the field (tries, before the first play).
func set_line_of_scrimmage_yd(yards: float) -> void:
	if scrimmage_marker == null:
		return
	var on_field := yards > 0.001 and yards < arena.field_length_yd - 0.001
	scrimmage_marker.visible = on_field
	if on_field:
		scrimmage_marker.position.z = z_for_yards(yards)
		scrimmage_marker.set_meta(&"yards_from_home_goal", yards)


func _build_walls() -> void:
	var walls := Node3D.new()
	walls.name = "Walls"
	_built.add_child(walls)
	var w := arena.total_width_m()
	var l := arena.total_length_m()
	var t := WALL_THICKNESS_M
	var h := arena.wall_height_m
	var c := arena.corner_no_wall_moves_m
	# End walls run along X and also cover the corners' thickness; sidelines run
	# along Z between them. Inner faces sit on the edge of the play area.
	_wall(walls, "HomeEnd", ArenaData.Wall.HOME_END, Vector3(0, h / 2.0, -l / 2.0 - t / 2.0), Vector3.RIGHT, w, t, c, h)
	_wall(walls, "AwayEnd", ArenaData.Wall.AWAY_END, Vector3(0, h / 2.0, l / 2.0 + t / 2.0), Vector3.RIGHT, w, t, c, h)
	_wall(walls, "LeftSide", ArenaData.Wall.LEFT_SIDE, Vector3(w / 2.0 + t / 2.0, h / 2.0, 0), Vector3.BACK, l, 0.0, c, h)
	_wall(walls, "RightSide", ArenaData.Wall.RIGHT_SIDE, Vector3(-w / 2.0 - t / 2.0, h / 2.0, 0), Vector3.BACK, l, 0.0, c, h)


## Which Vector3 component runs along a wall's inside face: end walls run along
## X, sidelines along Z. The value WallHotspot.contact_at() indexes with.
func _wall_hotspot_axis(wall: int) -> int:
	return 2 if wall == ArenaData.Wall.LEFT_SIDE or wall == ArenaData.Wall.RIGHT_SIDE else 0


## A point `from_start_m` meters along a wall from its home-end corner (side
## walls) or left-sideline corner (end walls), as a world coordinate on the
## wall's axis.
func _wall_axis_coord(wall: int, from_start_m: float) -> float:
	if wall == ArenaData.Wall.LEFT_SIDE or wall == ArenaData.Wall.RIGHT_SIDE:
		return -arena.total_length_m() / 2.0 + from_start_m
	return -arena.total_width_m() / 2.0 + from_start_m


## This wall's hotspot spans as world-coordinate (start, end) pairs along its
## axis, for WallHotspot.contact_at(). Empty when the wall has no hotspots.
func _wall_hotspot_spans(wall: int) -> PackedFloat32Array:
	var spans := PackedFloat32Array()
	for spot: WallHotspot in arena.hotspots:
		if spot == null or spot.side != wall:
			continue
		var span := arena.hotspot_span_m(spot)
		spans.append(_wall_axis_coord(wall, span.x))
		spans.append(_wall_axis_coord(wall, span.y))
	return spans


## One emissive panel per hotspot, on the wall's inside face (issue #516).
## Blockout look only: a glow band, no text or art. Under _built, so an arena
## rebuild takes the panels down with the walls.
func _build_hotspots() -> void:
	if arena.hotspots.is_empty():
		return
	var holder := Node3D.new()
	holder.name = "Hotspots"
	_built.add_child(holder)
	var l := arena.total_length_m()
	var w := arena.total_width_m()
	var mid_y := HOTSPOT_BAND_LIFT_M + HOTSPOT_BAND_HEIGHT_M / 2.0
	for i in arena.hotspots.size():
		var spot := arena.hotspots[i]
		if spot == null:
			continue
		var span := arena.hotspot_span_m(spot)
		var start := _wall_axis_coord(spot.side, span.x)
		var end := _wall_axis_coord(spot.side, span.y)
		var center := (start + end) / 2.0
		var panel := MeshInstance3D.new()
		panel.name = "Hotspot%d" % i
		var quad := QuadMesh.new()
		quad.size = Vector2(absf(end - start), HOTSPOT_BAND_HEIGHT_M)
		panel.mesh = quad
		panel.material_override = _hotspot_material()
		panel.add_to_group(WALL_HOTSPOT_GROUP)
		panel.set_meta(&"hotspot_index", i)
		match spot.side:
			ArenaData.Wall.HOME_END:
				panel.position = Vector3(center, mid_y, -l / 2.0 + HOTSPOT_FACE_OFFSET_M)
			ArenaData.Wall.AWAY_END:
				panel.position = Vector3(center, mid_y, l / 2.0 - HOTSPOT_FACE_OFFSET_M)
				panel.rotation.y = PI
			ArenaData.Wall.LEFT_SIDE:
				panel.position = Vector3(w / 2.0 - HOTSPOT_FACE_OFFSET_M, mid_y, center)
				panel.rotation.y = -PI / 2.0
			ArenaData.Wall.RIGHT_SIDE:
				panel.position = Vector3(-w / 2.0 + HOTSPOT_FACE_OFFSET_M, mid_y, center)
				panel.rotation.y = PI / 2.0
		holder.add_child(panel)


func _hotspot_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = HOTSPOT_COLOR
	m.emission_enabled = true
	m.emission = HOTSPOT_COLOR
	m.emission_energy_multiplier = HOTSPOT_EMISSION_ENERGY
	return m


## One wall as three segments along `along` (a unit X or Z axis): corner, middle,
## corner. `inner_len` is the inside length; `overlap` extends the corner
## segments outward to close the corners. The wall's hotspot spans are stamped
## onto every segment, so a contact point on any of them can be tested.
func _wall(parent: Node3D, wall_name: String, wall: int, center: Vector3, along: Vector3,
		inner_len: float, overlap: float, corner: float, height: float) -> void:
	var surface := arena.wall_surfaces[wall]
	var group := Node3D.new()
	group.name = wall_name
	group.set_meta(&"surface", surface)
	parent.add_child(group)
	var mid_len := inner_len - 2.0 * corner
	var corner_len := corner + overlap
	var corner_offset := inner_len / 2.0 - corner + corner_len / 2.0
	var spans := _wall_hotspot_spans(wall)
	var axis := _wall_hotspot_axis(wall)
	_segment(group, "Middle", surface, center, along, mid_len, height, true, spans, axis)
	_segment(group, "CornerA", surface, center - along * corner_offset, along, corner_len, height, false, spans, axis)
	_segment(group, "CornerB", surface, center + along * corner_offset, along, corner_len, height, false, spans, axis)


func _segment(parent: Node3D, seg_name: String, surface: int, center: Vector3, along: Vector3,
		length: float, height: float, moves_allowed: bool, hotspot_spans: PackedFloat32Array = PackedFloat32Array(),
		hotspot_axis: int = -1) -> void:
	var body := StaticBody3D.new()
	body.name = seg_name
	body.position = center
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(SURFACE_LAYERS[surface], true)
	body.set_meta(WALL_MOVES_META, moves_allowed)
	if not moves_allowed:
		body.add_to_group(NO_WALL_MOVES_GROUP)
	if not hotspot_spans.is_empty():
		body.set_meta(WallHotspot.SPANS_META, hotspot_spans)
		body.set_meta(WallHotspot.AXIS_META, hotspot_axis)
	var size := Vector3(WALL_THICKNESS_M, height, WALL_THICKNESS_M) + along.abs() * (length - WALL_THICKNESS_M)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	# The look (#799) never changes the collision box above.
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	var bm := BoxMesh.new()
	bm.size = WallLook.visual_size(surface, size, along, _look())
	mesh.mesh = bm
	mesh.material_override = _wall_material(surface)
	body.add_child(mesh)
	parent.add_child(body)


func _look() -> ArenaLook:
	return look if look != null else DEFAULT_LOOK


func _wall_material(surface: int) -> ShaderMaterial:
	if not _wall_materials.has(surface):
		_wall_materials[surface] = WallLook.material_for(surface, _look(), arena.wall_height_m)
	return _wall_materials[surface]


func _plane(parent: Node3D, plane_name: String, size: Vector2, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = plane_name
	var pm := PlaneMesh.new()
	pm.size = size
	mesh.mesh = pm
	mesh.position = pos
	mesh.material_override = _material(color, true)
	parent.add_child(mesh)
	return mesh


func _material(color: Color, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
