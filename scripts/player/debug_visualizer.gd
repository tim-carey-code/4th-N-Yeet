# In-match debug overlay (issue #197): press F4 during a match to draw the real
# gameplay ranges over the players —
#   - the body capsule collider as a wireframe, read from the scene's shape the
#     same way PlayerController._read_body_size() does;
#   - each BallCatcher's catch radius (ball tuning catch_radius_m) as a ground
#     ring in the team color, plus a hand reach line up to hands_top_y(), so a
#     wall catch leap shows its bonus reach;
#   - the strip range (TackleTuning strip_range_yd, converted to meters the way
#     HumanTackle converts distances) around every defender while a carrier
#     holds the ball;
#   - the wall run and wall catch reach rings (WallMoveTuning wall_reach_m /
#     wall_catch_range_m, plus the capsule radius, the reach the wall rays are
#     cast at) around every body;
#   - every running block (issue #231, Blocking via the Tackle): a red line
#     from the blocker to the defender he holds, and a red ring of
#     BlockingTuning engaged_tackle_reach_m around the held defender (the only
#     reach he can still tackle in).
#
# Debug tool for playtesters: it only reads the live nodes and draws lines, so
# it never changes gameplay or physics. It is off until F4 (F3 went to the
# telemetry panel, #493); while off its mesh
# is freed and it does not process (zero overhead). It reads the raw key
# instead of an input action, so project.godot is untouched (the PhotoMode
# pattern, #184), and it keeps working while the tree is paused, so a frozen
# play (pause menu, photo mode) can be inspected.
#
# Every number it draws comes from the tuning the game itself uses — nothing
# is copied here — so the overlay stays true during balance playtests.
class_name DebugVisualizer
extends Node3D

## The debug key. A raw key, not an input action: a debug tool must not touch
## project.godot or any gameplay mapping. F3 moved to the telemetry panel
## (#493), so the world-space ranges live on F4.
const TOGGLE_KEY := KEY_F4
## Line segments per drawn circle. Presentation constant, not tuning.
const RING_SEGMENTS := 24
## How far down each cap's arc the small pole rings sit, as a share of the
## radius. Presentation constant, not tuning.
const CAP_RING_SHARE := 0.7
## Debug palette, deliberately not the teams' kit colors: the overlay must
## read the same over any uniform.
const COLOR_CAPSULE := Color(1.0, 1.0, 1.0, 0.85)
const COLOR_TEAM_0 := Color(0.2, 0.85, 1.0, 0.85)
const COLOR_TEAM_1 := Color(1.0, 0.55, 0.1, 0.85)
const COLOR_STRIP := Color(1.0, 0.9, 0.2, 0.85)
const COLOR_WALL_RUN := Color(0.25, 1.0, 0.45, 0.85)
const COLOR_WALL_CATCH := Color(0.8, 0.45, 1.0, 0.85)
const COLOR_BLOCK := Color(1.0, 0.15, 0.2, 0.95)

## The systems the ranges come from. Set with bind(); a null skips that part
## of the overlay until bound, so demos and tests can use it piecemeal.
var ball: Ball = null
var tackle: Tackle = null
## Each team's bodies, in formation slot order (Match.rosters).
var rosters: Array = []

var _enabled := false
var _mesh_instance: MeshInstance3D = null
var _mesh: ImmediateMesh = null
var _material: StandardMaterial3D = null
## What the last rebuild drew: counts per shape and the radii used, in meters.
## -1.0 means that shape drew with no radius (or was skipped). For tests and
## for playtesters sanity-checking the data values.
var _stats: Dictionary = {}


func _ready() -> void:
	# Keep working while the game is paused (photo mode freezes the tree): the
	# overlay only reads transforms, it never advances anything.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## Frees the drawn mesh and lets go of the bound systems, which may outlive
## this node.
func _exit_tree() -> void:
	_clear_overlay()
	ball = null
	tackle = null
	rosters = []


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo \
			and key.physical_keycode == TOGGLE_KEY:
		set_enabled(not _enabled)


func _process(_delta: float) -> void:
	rebuild()


## Turns the overlay on or off. On, it draws once and keeps redrawing every
## frame. Off, the mesh is freed and processing stops: zero overhead until F4
## again.
func set_enabled(p_enabled: bool) -> void:
	if _enabled == p_enabled:
		return
	_enabled = p_enabled
	if _enabled:
		set_process(true)
		rebuild()
	else:
		set_process(false)
		_clear_overlay()


func is_enabled() -> bool:
	return _enabled


## Rebuilds the whole overlay from the live nodes. Runs every frame while
## enabled; public so tests can redraw without waiting for an engine frame.
## All shapes are line segments, so they share one PRIMITIVE_LINES surface.
func rebuild() -> void:
	if not _enabled:
		return
	_ensure_overlay()
	_mesh.clear_surfaces()
	_stats = _empty_stats()
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_draw_rosters()
	_draw_strip_rings()
	_draw_blocks()
	_mesh.surface_end()
	if _mesh.get_surface_count() > 0:
		_mesh.surface_set_material(0, _material)


## What the last rebuild drew: counts per shape and the radii used, in meters.
func stats() -> Dictionary:
	return _stats


## The systems the ranges come from. May be called before or after add_child.
func bind(p_ball: Ball, p_tackle: Tackle, p_rosters: Array) -> void:
	ball = p_ball
	tackle = p_tackle
	rosters = p_rosters


func _empty_stats() -> Dictionary:
	return {
		"capsules": 0,
		"catch_discs": 0,
		"reach_lines": 0,
		"strip_rings": 0,
		"wall_rings": 0,
		"block_links": 0,
		"catch_radius_m": -1.0,
		"strip_radius_m": -1.0,
		"wall_run_radius_m": -1.0,
		"wall_catch_radius_m": -1.0,
	}


## The drawn mesh lives on one child, created once and kept while enabled.
func _ensure_overlay() -> void:
	if _mesh_instance != null and is_instance_valid(_mesh_instance):
		return
	_mesh = ImmediateMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "DebugLines"
	_mesh_instance.mesh = _mesh
	# Unshaded, vertex-colored, drawn through the world: the overlay must stay
	# readable over the models and the turf.
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.no_depth_test = true
	_material.render_priority = 10
	add_child(_mesh_instance)


## Frees the drawn mesh. Also the teardown behind set_enabled(false) and
## _exit_tree(): nothing is left in the scene, on the GPU, or in stats().
func _clear_overlay() -> void:
	if _mesh_instance != null and is_instance_valid(_mesh_instance):
		_mesh_instance.free()
	_mesh_instance = null
	_mesh = null
	_material = null
	_stats = {}


## The capsules, catch rings and wall rings, team by team.
func _draw_rosters() -> void:
	var team := 0
	for roster: Array in rosters:
		for body: PlayerController in roster:
			_draw_body(body, team)
		team += 1


## Every ring the overlay draws around one body, plus its capsule wireframe.
func _draw_body(body: PlayerController, team: int) -> void:
	if body == null or not is_instance_valid(body):
		return
	var team_color := COLOR_TEAM_0 if team == 0 else COLOR_TEAM_1
	var feet := body.global_position
	var body_radius := 0.0

	# The capsule hitbox, in the shape node's own transform.
	for child in body.get_children():
		var shape_node := child as CollisionShape3D
		if shape_node == null or not (shape_node.shape is CapsuleShape3D):
			continue
		var capsule := shape_node.shape as CapsuleShape3D
		body_radius = capsule.radius
		_draw_capsule(body.global_transform * shape_node.transform, capsule)
		_stats["capsules"] += 1
		break

	# The catch ring and the hand reach line, from the BallCatcher child.
	if ball != null and ball.tuning != null:
		var catcher := _catcher_of(body)
		if catcher != null:
			var radius := ball.tuning.catch_radius_m
			_circle(feet, radius, team_color)
			_stats["catch_discs"] += 1
			_stats["catch_radius_m"] = radius
			var top := catcher.hands_top_y()
			if top > feet.y:
				_line(feet, Vector3(feet.x, top, feet.z), team_color)
				_stats["reach_lines"] += 1

	# The wall run and wall catch rings, at the reach the rays are cast at.
	if body.wall_tuning != null and body_radius > 0.0:
		_circle(feet, body_radius + body.wall_tuning.wall_reach_m, COLOR_WALL_RUN)
		_circle(feet, body_radius + body.wall_tuning.wall_catch_range_m, COLOR_WALL_CATCH)
		_stats["wall_rings"] += 2
		_stats["wall_run_radius_m"] = body_radius + body.wall_tuning.wall_reach_m
		_stats["wall_catch_radius_m"] = body_radius + body.wall_tuning.wall_catch_range_m


## The capsule's equator rings, cap rings and side lines, in world space.
func _draw_capsule(axis: Transform3D, capsule: CapsuleShape3D) -> void:
	var half := capsule.height / 2.0
	var cylinder := half - capsule.radius
	var pole_y := cylinder + capsule.radius * CAP_RING_SHARE
	var pole_r := capsule.radius * CAP_RING_SHARE
	for y: float in [cylinder, -cylinder]:
		_circle(axis * Vector3(0.0, y, 0.0), capsule.radius, COLOR_CAPSULE)
	for y: float in [pole_y, -pole_y]:
		_circle(axis * Vector3(0.0, y, 0.0), pole_r, COLOR_CAPSULE)
	for i in RING_SEGMENTS:
		var angle := TAU * float(i) / float(RING_SEGMENTS)
		var offset := Vector3(cos(angle) * capsule.radius, 0.0, sin(angle) * capsule.radius)
		_line(axis * (offset + Vector3(0.0, -cylinder, 0.0)),
				axis * (offset + Vector3(0.0, cylinder, 0.0)), COLOR_CAPSULE)


## The strip range ring on every body of the team without the ball, while a
## carrier holds it. The strip checks a flat distance (HumanTackle.strip), so
## the ring sits on the turf at the carrier's foot height.
func _draw_strip_rings() -> void:
	if ball == null or tackle == null or tackle.tuning == null:
		return
	if ball.holder == null or not is_instance_valid(ball.holder):
		return
	var holder_catcher := _catcher_of(ball.holder)
	if holder_catcher == null:
		return
	var radius := ArenaData.yd_to_m(tackle.tuning.strip_range_yd)
	_stats["strip_radius_m"] = radius
	for roster: Array in rosters:
		for body: PlayerController in roster:
			if body == null or not is_instance_valid(body):
				continue
			var catcher := _catcher_of(body)
			if catcher != null and catcher.team != holder_catcher.team:
				_circle(body.global_position, radius, COLOR_STRIP)
				_stats["strip_rings"] += 1


## Running blocks (issue #231): blocker-to-defender line plus the held
## defender's tackle reach ring.
func _draw_blocks() -> void:
	if tackle == null or tackle.blocking == null or tackle.blocking.tuning == null:
		return
	var b := tackle.blocking
	var lift := Vector3.UP * 0.1
	for id: int in b.engagements:
		var e: Blocking.Engagement = b.engagements[id]
		if not is_instance_valid(e.blocker) or not is_instance_valid(e.defender):
			continue
		_line(e.blocker.global_position + lift, e.defender.global_position + lift, COLOR_BLOCK)
		_circle(e.defender.global_position, maxf(b.tuning.engaged_tackle_reach_m, 0.05), COLOR_BLOCK)
		_stats["block_links"] += 1


## The body's BallCatcher child, found by the same child scan
## MatchYeetMeter.team_of() uses; PlayerController keeps its own reference
## private.
func _catcher_of(body: Node3D) -> BallCatcher:
	for child in body.get_children():
		var catcher := child as BallCatcher
		if catcher != null:
			return catcher
	return null


## One horizontal circle (normal +Y) as line segments, at a world point.
## Inside the rebuild's open PRIMITIVE_LINES surface.
func _circle(center: Vector3, radius: float, color: Color) -> void:
	if radius <= 0.0 or _mesh == null:
		return
	for i in RING_SEGMENTS:
		var angle_0 := TAU * float(i) / float(RING_SEGMENTS)
		var angle_1 := TAU * float(i + 1) / float(RING_SEGMENTS)
		_vertex(center + Vector3(cos(angle_0) * radius, 0.0, sin(angle_0) * radius), color)
		_vertex(center + Vector3(cos(angle_1) * radius, 0.0, sin(angle_1) * radius), color)


## One straight line segment between two world points.
## Inside the rebuild's open PRIMITIVE_LINES surface.
func _line(from: Vector3, to: Vector3, color: Color) -> void:
	if _mesh == null:
		return
	_vertex(from, color)
	_vertex(to, color)


func _vertex(position: Vector3, color: Color) -> void:
	_mesh.surface_set_color(color)
	_mesh.surface_add_vertex(position)
