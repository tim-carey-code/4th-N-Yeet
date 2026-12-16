class_name BallFlightFx
extends Node3D
## A soft ground shadow under the airborne ball and a fading ribbon behind it
## (issue #289). Passes and laterals get both; a loose ball gets the shadow
## while it is off the turf. Visual only: plain meshes, no physics, and it only
## reads the Ball, so headless sims can leave it out.

const TUNING_PATH := "res://data/match/ball_flight_fx_tuning.tres"

var tuning: BallFlightFxTuning

var _ball: Ball = null
var _shadow: MeshInstance3D
var _shadow_material: StandardMaterial3D
var _trail: MeshInstance3D
var _trail_mesh := ImmediateMesh.new()
var _trail_material: StandardMaterial3D
var _core_material: StandardMaterial3D
## Trail samples: {pos: Vector3, age: float}, oldest first.
var _points: Array[Dictionary] = []


func _ready() -> void:
	# The shadow and trail are placed every rendered frame, not per tick (#548).
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if tuning == null:
		tuning = load(TUNING_PATH) as BallFlightFxTuning
	if tuning == null:
		tuning = BallFlightFxTuning.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.002
	_shadow = MeshInstance3D.new()
	_shadow.name = "Shadow"
	_shadow.mesh = disc
	_shadow_material = _unshaded_material(Color(0, 0, 0, 0.5))
	_shadow.material_override = _shadow_material
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	_shadow.visible = false
	add_child(_shadow)
	_trail = MeshInstance3D.new()
	_trail.name = "Trail"
	_trail.mesh = _trail_mesh
	_trail_material = _trail_layer_material()
	_core_material = _trail_layer_material()
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.top_level = true
	_trail.visible = false
	add_child(_trail)


func bind_ball(ball: Ball) -> void:
	_ball = ball
	_points.clear()
	if _shadow != null:
		_shadow.visible = false
		_trail.visible = false


func _exit_tree() -> void:
	_ball = null


func _process(delta: float) -> void:
	refresh(delta)


## Updates the shadow and trail from the ball. Runs every frame; tests step it.
func refresh(delta: float = 0.0) -> void:
	if _ball == null or not is_instance_valid(_ball) or _shadow == null:
		_hide()
		return
	# The ball is interpolated between physics ticks (#548), so its drawn spot is
	# not its tick position; follow the drawn one so the shadow does not lag.
	var pos := _ball.get_global_transform_interpolated().origin if _ball.is_inside_tree() \
			else _ball.global_position
	var flying := _ball.is_in_flight()
	var airborne := flying or (_ball.state == Ball.State.LOOSE
			and pos.y > tuning.loose_min_altitude_m)
	if airborne:
		var alt := maxf(pos.y, 0.0)
		var k := clampf(alt / tuning.max_altitude_m, 0.0, 1.0)
		var r := tuning.shadow_radius_m + alt * tuning.shadow_growth_per_m
		_shadow.global_position = Vector3(pos.x, tuning.shadow_y_m, pos.z)
		_shadow.scale = Vector3(r, 1.0, r)
		_shadow_material.albedo_color = Color(0, 0, 0, lerpf(tuning.shadow_alpha_low, tuning.shadow_alpha_high, k))
		_shadow.visible = true
	else:
		_shadow.visible = false
	if flying:
		_step_trail(pos, delta)
	else:
		_points.clear()
		_trail_mesh.clear_surfaces()
		_trail.visible = false


func _hide() -> void:
	_points.clear()
	if _shadow != null:
		_shadow.visible = false
		_trail_mesh.clear_surfaces()
		_trail.visible = false


func _step_trail(pos: Vector3, delta: float) -> void:
	for p in _points:
		p["age"] = float(p["age"]) + delta
	while not _points.is_empty() and (float(_points[0]["age"]) > tuning.trail_duration_s
			or _points.size() >= tuning.trail_max_points):
		_points.pop_front()
	var speed := 0.0
	if not _points.is_empty() and delta > 0.0:
		speed = pos.distance_to(_points[_points.size() - 1]["pos"]) / delta
	_points.append({"pos": pos, "age": 0.0, "speed": speed})
	_trail_mesh.clear_surfaces()
	if _points.size() < 2:
		_trail.visible = false
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam != null else pos + Vector3.UP * 10.0
	var tint := trail_tint()
	_trail_material.albedo_color = tint
	_core_material.albedo_color = tint.lerp(Color(1, 1, 1), 0.6)
	_strip(eye, tuning.trail_width_m, tuning.trail_alpha, _trail_material)
	_strip(eye, tuning.trail_width_m * tuning.trail_core_share, tuning.trail_core_alpha, _core_material)
	_trail.global_transform = Transform3D.IDENTITY
	_trail.visible = true


## The trail colour for what is flying now (Ball.flight_kind).
func trail_tint() -> Color:
	if _ball == null or not is_instance_valid(_ball):
		return tuning.trail_color
	match _ball.flight_kind:
		&"bullet":
			return tuning.trail_bullet_color
		&"lob", &"away":
			return tuning.trail_lob_color
		&"pitch":
			return tuning.trail_pitch_color
		&"tip":
			return tuning.trail_tip_color
	return tuning.trail_color


## One camera-facing ribbon through the points: full width and alpha at the
## ball, tapering and fading to nothing at the tail; thinner on a slow ball.
func _strip(eye: Vector3, width: float, alpha: float, material: Material) -> void:
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	for i in _points.size():
		var p: Vector3 = _points[i]["pos"]
		var life := 1.0 - clampf(float(_points[i]["age"]) / tuning.trail_duration_s, 0.0, 1.0)
		var speed_k := lerpf(tuning.trail_min_width_share, 1.0,
				clampf(float(_points[i].get("speed", 0.0)) / tuning.trail_full_speed_mps, 0.0, 1.0))
		var a: Vector3 = _points[maxi(i - 1, 0)]["pos"]
		var b: Vector3 = _points[mini(i + 1, _points.size() - 1)]["pos"]
		var side := (b - a).cross(eye - p).normalized() * width * 0.5 * life * speed_k
		var c := Color(1, 1, 1, alpha * life * life)
		_trail_mesh.surface_set_color(c)
		_trail_mesh.surface_add_vertex(p + side)
		_trail_mesh.surface_set_color(c)
		_trail_mesh.surface_add_vertex(p - side)
	_trail_mesh.surface_end()


func _trail_layer_material() -> StandardMaterial3D:
	var m := _unshaded_material(tuning.trail_color)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	if tuning.trail_additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


func trail_point_count() -> int:
	return _points.size()


static func _unshaded_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	return m
