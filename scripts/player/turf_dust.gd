# Shows the particle bursts of animation events at a runner's feet (issue #550). One
# small CPUParticles3D per particle id, made the first time it is asked for and kept in
# world space so the dust stays where the foot was. Looks only.
class_name TurfDust
extends Node3D

var _emitters: Dictionary = {}


## Bursts `def` at a world position.
func burst(def: AnimParticle, world_pos: Vector3) -> void:
	if def == null:
		return
	var emitter := _emitter_for(def)
	emitter.global_position = world_pos
	emitter.restart()
	emitter.emitting = true


## How many particle ids have an emitter so far, for tests.
func emitter_count() -> int:
	return _emitters.size()


func emitter(particle_id: StringName) -> CPUParticles3D:
	return _emitters.get(particle_id) as CPUParticles3D


func _emitter_for(def: AnimParticle) -> CPUParticles3D:
	var existing := _emitters.get(def.id) as CPUParticles3D
	if existing != null and is_instance_valid(existing):
		return existing
	var p := CPUParticles3D.new()
	p.name = "Dust_%s" % def.id
	p.top_level = true
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 1.0
	p.amount = def.amount
	p.lifetime = def.lifetime_s
	p.direction = Vector3.UP
	p.spread = def.spread_deg
	p.initial_velocity_min = def.speed_mps * 0.5
	p.initial_velocity_max = def.speed_mps
	p.gravity = Vector3(0.0, def.gravity_mps2, 0.0)
	p.scale_amount_min = def.size_m
	p.scale_amount_max = def.size_m * 1.5
	var fade := Gradient.new()
	fade.set_color(0, def.color)
	fade.set_color(1, Color(def.color.r, def.color.g, def.color.b, 0.0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Round soft puffs instead of hard squares (#813).
	mat.albedo_texture = YeetGroundFx.soft_dot()
	quad.material = mat
	p.mesh = quad
	add_child(p)
	_emitters[def.id] = p
	return p
