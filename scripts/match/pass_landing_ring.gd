class_name PassLandingRing
extends Node3D
## A ring on the turf where the pass in the air will come down (issue #198,
## docs/gdd/11). Shown only while the Ball is in flight (IN_FLIGHT or LATERAL: a throw, a wall throw, a throw away or a floated lateral), in the color of the
## team that threw, and hidden the moment it is caught, intercepted, incomplete
## or dead. It only reads the ball (position_in, flight_time_left) and never
## changes play, so it is safe to leave out of headless sims.

const TUNING_PATH := "res://data/match/landing_ring_tuning.tres"

var tuning: LandingRingTuning
## Ring color per team index (the uniform primary colors). A missing team uses
## the tuning's fallback color.
var team_colors: Array[Color] = []

var _ball: Ball = null
var _mesh: MeshInstance3D
var _fill: MeshInstance3D
var _fill_material: StandardMaterial3D
var _material: StandardMaterial3D
var _total_time := 0.0
var _was_flying := false


func _ready() -> void:
	if tuning == null:
		tuning = load(TUNING_PATH) as LandingRingTuning
	if tuning == null:
		tuning = LandingRingTuning.new()
	var torus := TorusMesh.new()
	torus.outer_radius = tuning.outer_radius_m
	torus.inner_radius = tuning.outer_radius_m - tuning.thickness_m
	_mesh = MeshInstance3D.new()
	_mesh.name = "Ring"
	_mesh.mesh = torus
	# Flatten the torus into a disc-like ring lying on the turf.
	_mesh.scale = Vector3(1.0, 0.02, 1.0)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.no_depth_test = false
	_mesh.material_override = _material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	# A soft disc inside the ring so the spot reads on a busy field.
	var disc := CylinderMesh.new()
	disc.top_radius = tuning.outer_radius_m
	disc.bottom_radius = tuning.outer_radius_m
	disc.height = 0.002
	_fill = MeshInstance3D.new()
	_fill.name = "Fill"
	_fill.mesh = disc
	_fill_material = StandardMaterial3D.new()
	_fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fill_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fill.material_override = _fill_material
	_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fill.visible = tuning.fill_alpha > 0.0
	add_child(_fill)
	visible = false


func bind_ball(ball: Ball) -> void:
	_ball = ball
	_was_flying = false
	visible = false


func _exit_tree() -> void:
	_ball = null


## Places or hides the ring from the ball's current state. Runs every frame;
## tests call it to step by hand.
func refresh() -> void:
	if _ball == null or not is_instance_valid(_ball) or not _ball.is_in_flight():
		visible = false
		_was_flying = false
		return
	if not _was_flying:
		_was_flying = true
		_total_time = maxf(_ball.flight_time_left(), 0.001)
		var c := _color_for(_ball.holding_team())
		_material.albedo_color = c
		_fill_material.albedo_color = Color(c.r, c.g, c.b, tuning.fill_alpha)
	var spot := _ball.position_in(_ball.flight_time_left())
	global_position = Vector3(spot.x, tuning.turf_y_m, spot.z)
	var left := clampf(_ball.flight_time_left() / _total_time, 0.0, 1.0)
	var s := lerpf(tuning.shrink_to, 1.0, left)
	_mesh.scale = Vector3(s, 0.02, s)
	_fill.scale = Vector3(s, 1.0, s)
	visible = true


func _process(_delta: float) -> void:
	refresh()


func _color_for(team: int) -> Color:
	var c := tuning.fallback_color
	if team >= 0 and team < team_colors.size():
		c = team_colors[team]
	c.a = tuning.alpha
	return c


## The kit color that stands out most on green turf: of the primary, secondary
## and trim colors, the brightest one (a charcoal primary would vanish).
static func ring_color(colors: UniformColors) -> Color:
	var best := colors.primary
	for c: Color in [colors.secondary, colors.trim]:
		if c.get_luminance() > best.get_luminance():
			best = c
	return best
