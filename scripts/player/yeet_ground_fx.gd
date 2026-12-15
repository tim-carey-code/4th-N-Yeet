# Ground effects of a running Yeet mode player (issue #813): sparks and a dust puff
# when he cuts hard or stops, embers rising off his feet while he runs, and a glow
# pool on the turf under him. Particles are CPUParticles3D in world space with fixed
# amounts from YeetFxTuning (two spark and two dust pools so a quick second cut does
# not cut the first burst short). Looks only.
class_name YeetGroundFx
extends Node3D

const GROUND_GLOW_SHADER := preload("res://assets/characters/yeet_ground_glow.gdshader")
## Feet sit at the body's origin; bursts start a little above the turf.
const BURST_LIFT_M := 0.08
const GLOW_LIFT_M := 0.03

var _sparks: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _next_spark := 0
var _next_dust := 0
var _embers: CPUParticles3D = null
var _glow: MeshInstance3D = null
var _glow_material: ShaderMaterial = null
var _built_for: YeetFxTuning = null

var _prev_dir := Vector3.ZERO
var _prev_speed := 0.0
var _was_planting := false
var _cooldown := 0.0
var _ground_y := 0.0
var _has_ground := false
## Bursts fired so far (for tests).
var burst_count := 0


## Watches `controller` for cuts and stops while `active`, and keeps the embers and
## glow pool on him. Inactive turns the embers and pool off and forgets the heading.
func step(delta: float, controller: PlayerController, fx: YeetFxTuning, active: bool, glow_color: Color) -> void:
	if fx == null or controller == null or delta <= 0.0:
		return
	_build(fx)
	var pos := controller.global_position if controller.is_inside_tree() else controller.position
	if controller.is_on_floor() or not _has_ground:
		_ground_y = pos.y
		_has_ground = true
	if not active:
		stop()
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	var vel := controller.movement.velocity if controller.movement != null else Vector3.ZERO
	vel.y = 0.0
	var speed := vel.length()
	var dir := vel / speed if speed > 0.01 else Vector3.ZERO
	var planting := controller.movement != null and controller.movement.is_planting()

	var cut := false
	if _prev_dir != Vector3.ZERO and dir != Vector3.ZERO and _prev_speed >= fx.cut_min_speed_mps:
		var turn_rate := rad_to_deg(_prev_dir.angle_to(dir)) / delta
		cut = fx.cut_turn_deg_per_s > 0.0 and turn_rate >= fx.cut_turn_deg_per_s
	if planting and not _was_planting:
		cut = true
	var stopped := fx.stop_decel_mps2 > 0.0 and _prev_speed >= fx.stop_min_speed_mps \
			and (_prev_speed - speed) / delta >= fx.stop_decel_mps2
	if (cut or stopped) and _cooldown <= 0.0:
		# Sparks spray back the way he was going: off the planted foot.
		var away := -_prev_dir if _prev_dir != Vector3.ZERO else -dir
		burst(Vector3(pos.x, _ground_y + BURST_LIFT_M, pos.z), away)
		_cooldown = fx.burst_cooldown_s

	_prev_dir = dir if dir != Vector3.ZERO else _prev_dir
	_prev_speed = speed
	_was_planting = planting

	if _embers != null:
		_embers.global_position = Vector3(pos.x, _ground_y + BURST_LIFT_M, pos.z)
		_embers.emitting = speed >= fx.ribbon_min_speed_mps
	if _glow != null:
		var height := maxf(0.0, pos.y - _ground_y)
		_glow.visible = true
		_glow.global_position = Vector3(pos.x, _ground_y + GLOW_LIFT_M, pos.z)
		_glow_material.set_shader_parameter(&"fade", clampf(1.0 - height / fx.ground_glow_fade_height_m, 0.0, 1.0))
		_glow_material.set_shader_parameter(&"glow_color", glow_color if fx.ground_glow_color.a <= 0.0 else fx.ground_glow_color)


## Fires one spark and dust burst at `world_pos`, spraying along `away` (flat).
func burst(world_pos: Vector3, away: Vector3) -> void:
	burst_count += 1
	var dir := (away.normalized() + Vector3.UP * 0.9).normalized() if away != Vector3.ZERO else Vector3.UP
	if not _sparks.is_empty():
		var s := _sparks[_next_spark]
		_next_spark = (_next_spark + 1) % _sparks.size()
		s.global_position = world_pos
		s.direction = dir
		s.restart()
		s.emitting = true
	if not _dust.is_empty():
		var d := _dust[_next_dust]
		_next_dust = (_next_dust + 1) % _dust.size()
		d.global_position = world_pos
		d.direction = (away.normalized() * 0.6 + Vector3.UP).normalized() if away != Vector3.ZERO else Vector3.UP
		d.restart()
		d.emitting = true


## Embers off, glow pool hidden, heading forgotten. Bursts already in the air finish.
func stop() -> void:
	if _embers != null:
		_embers.emitting = false
	if _glow != null:
		_glow.visible = false
	_prev_dir = Vector3.ZERO
	_prev_speed = 0.0
	_was_planting = false


## True while the glow pool shows (for tests).
func is_glow_visible() -> bool:
	return _glow != null and _glow.visible


## Emitters and their amounts (for tests and the Deck budget).
func particle_capacity() -> int:
	var total := 0
	for p in _sparks + _dust:
		total += p.amount
	if _embers != null:
		total += _embers.amount
	return total


func _build(fx: YeetFxTuning) -> void:
	if _built_for == fx:
		return
	_built_for = fx
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_sparks.clear()
	_dust.clear()
	_embers = null
	_glow = null
	if fx.spark_count > 0:
		for i in 2:
			_sparks.append(_make_sparks(fx, i))
	if fx.dust_count > 0:
		for i in 2:
			_dust.append(_make_dust(fx, i))
	if fx.ember_count > 0:
		_embers = _make_embers(fx)
	if fx.ground_glow_radius_m > 0.0 and fx.ground_glow_strength > 0.0:
		_glow = _make_glow(fx)


func _make_sparks(fx: YeetFxTuning, i: int) -> CPUParticles3D:
	var p := _particles("Sparks%d" % i, fx.spark_count, fx.spark_lifetime_s)
	p.one_shot = true
	p.explosiveness = 0.95
	p.spread = fx.spark_spread_deg
	p.initial_velocity_min = fx.spark_speed_mps * 0.45
	p.initial_velocity_max = fx.spark_speed_mps
	p.gravity = Vector3(0.0, -fx.spark_gravity_mps2, 0.0)
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.color_ramp = _fade(fx.spark_hot_color, fx.spark_cold_color)
	p.mesh = _streak_mesh(fx.spark_size_m, _additive_material(false))
	return p


func _make_dust(fx: YeetFxTuning, i: int) -> CPUParticles3D:
	var p := _particles("Dust%d" % i, fx.dust_count, fx.dust_lifetime_s)
	p.one_shot = true
	p.explosiveness = 0.9
	p.spread = 70.0
	p.initial_velocity_min = fx.dust_speed_mps * 0.4
	p.initial_velocity_max = fx.dust_speed_mps
	p.gravity = Vector3(0.0, -1.5, 0.0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	p.scale_amount_min = fx.dust_size_m * 0.6
	p.scale_amount_max = fx.dust_size_m
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	p.color_ramp = _fade(fx.dust_color, Color(fx.dust_color, 0.0))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = soft_dot()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	p.mesh = quad
	return p


func _make_embers(fx: YeetFxTuning) -> CPUParticles3D:
	var p := _particles("Embers", fx.ember_count, fx.ember_lifetime_s)
	p.one_shot = false
	p.emitting = false
	p.explosiveness = 0.0
	p.randomness = 0.5
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = fx.ember_rise_mps * 0.5
	p.initial_velocity_max = fx.ember_rise_mps
	p.gravity = Vector3(0.0, 1.0, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	p.scale_amount_min = fx.ember_size_m * 0.5
	p.scale_amount_max = fx.ember_size_m
	p.color_ramp = _fade(fx.ember_color, Color(fx.ember_color.r, fx.ember_color.g * 0.3, 0.0, 0.0))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _additive_material(true)
	p.mesh = quad
	return p


func _make_glow(fx: YeetFxTuning) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * fx.ground_glow_radius_m * 2.0
	_glow_material = ShaderMaterial.new()
	_glow_material.shader = GROUND_GLOW_SHADER
	_glow_material.set_shader_parameter(&"strength", fx.ground_glow_strength)
	_glow_material.set_shader_parameter(&"glow_color", fx.ground_glow_color)
	var mi := MeshInstance3D.new()
	mi.name = "GroundGlow"
	mi.mesh = plane
	mi.material_override = _glow_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.visible = false
	add_child(mi)
	return mi


func _particles(node_name: String, amount: int, lifetime: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.top_level = true
	p.local_coords = false
	p.emitting = false
	p.amount = amount
	p.lifetime = lifetime
	p.direction = Vector3.UP
	add_child(p)
	return p


func _fade(from: Color, to: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	return g


## Unshaded additive material that takes the particle colour; billboard for round
## embers, none for streaks (they turn along their velocity instead).
func _additive_material(billboard: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = soft_dot()
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return mat


## A spark streak: two crossed quads, long along Y, so it reads from any side.
func _streak_mesh(size: Vector2, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := size.x * 0.5
	var hl := size.y * 0.5
	for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var a := axis * hw
		var corners: Array[Vector3] = [-a + Vector3.DOWN * hl, a + Vector3.DOWN * hl, a + Vector3.UP * hl, -a + Vector3.UP * hl]
		var uvs: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[k])
			st.add_vertex(corners[k])
	st.set_material(mat)
	return st.commit()


static var _dot_cache: GradientTexture2D = null


## Soft round dot texture made in code (no asset file); TurfDust uses it too.
static func soft_dot() -> GradientTexture2D:
	if _dot_cache != null:
		return _dot_cache
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	_dot_cache = tex
	return tex
