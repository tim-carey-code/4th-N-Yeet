# Shadow / afterimage trail behind a running user-controlled player (and the
# ball carrier, #789) while Yeet Mode is active (issue #450, #505), and the rim
# glow over every player of a team in Yeet mode (#789, yeet_glow.gdshader as a
# material_overlay on the body's meshes). Bakes the player's posed character meshes
# into lightweight unshaded translucent silhouettes placed in world space
# (top_level = true) so they linger behind the runner and fade out linearly over
# yeet_trail_lifetime_s. Falls back to a capsule mesh for bare controllers.
#
# #813 (Haymaker polish): the ghosts are additive hot copies that cool and swell as
# they fade (yeet_ghost.gdshader), the trailing player also drags glowing ribbons off
# his feet, hands and the ball (YeetRibbon), throws sparks and dust on cuts and stops
# with embers and a glow pool under him (YeetGroundFx), and the rim glow runs hotter.
# Looks come from YeetFxTuning (data/players/yeet_fx_tuning.tres).
class_name YeetTrail
extends Node3D

const EventsBus := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

const GHOST_RADIUS_M := 0.28
const GHOST_HEIGHT_M := 1.75
const GHOST_CENTER_Y_M := 0.9
const GHOST_TINT := Color(0.08, 0.06, 0.14, 1.0)
const GLOW_SHADER := preload("res://assets/characters/yeet_glow.gdshader")
const GHOST_SHADER := preload("res://assets/characters/yeet_ghost.gdshader")
const DEFAULT_FX: YeetFxTuning = preload("res://data/players/yeet_fx_tuning.tres")

var _shared_mesh: CapsuleMesh = null
var _ghosts: Array[Dictionary] = []
var _spawn_timer := 0.0
var _connected_bus: EventsBus = null
var _glow_material: ShaderMaterial = null
## Meshes wearing the glow overlay right now.
var _glowing: Array[MeshInstance3D] = []
## Ribbons off the feet, hands and ball (#813).
var ribbon: YeetRibbon = null
## Sparks, dust, embers and glow pool (#813).
var ground_fx: YeetGroundFx = null
var _skeleton: Skeleton3D = null
## True when the ghosts come from a style flare, so they fade out when it ends
## instead of being cleared at once (decision 0022).
var _flare_fading := false
var _spent := false


func _ready() -> void:
	_shared_mesh = _create_mesh()
	ribbon = YeetRibbon.new()
	ribbon.name = "Ribbon"
	add_child(ribbon)
	ground_fx = YeetGroundFx.new()
	ground_fx.name = "GroundFx"
	add_child(ground_fx)


func _exit_tree() -> void:
	clear()
	_set_glow(null, null, false)
	_disconnect_bus()


## Binds to the match phase bus so ghosts clear on WHISTLE and PRE_SNAP.
func bind_events(bus: EventsBus) -> void:
	var target: EventsBus = bus if is_instance_valid(bus) else Events
	if is_instance_valid(_connected_bus) and target == _connected_bus:
		return
	_disconnect_bus()
	_connected_bus = target
	if is_instance_valid(_connected_bus):
		_connected_bus.match_phase_changed.connect(_on_match_phase_changed)


## Advances fade timers and spawns new afterimage ghosts when eligible.
func step(delta: float, controller: PlayerController, tuning: PlayerVisualTuning,
		fx: YeetFxTuning = null) -> void:
	if delta <= 0.0 or tuning == null:
		return
	if fx == null:
		fx = DEFAULT_FX
	var yeet := controller != null and controller.yeet_active
	var flare := controller != null and not yeet and fx.style_flare_interval_s > 0.0 \
			and controller.is_style_flaring()
	if controller == null or (not yeet and not flare):
		_set_glow(controller, tuning, false)
		if controller != null and _flare_fading and (not _ghosts.is_empty() or _ribbon_points() > 0):
			# A style flare ended (decision 0022): its afterimages fade out on their own.
			_age_ghosts(delta, tuning, fx)
			_step_ribbon(delta, controller, fx, false)
			return
		clear()
		return
	_flare_fading = flare
	if yeet:
		_set_glow(controller, tuning, tuning.yeet_glow_strength > 0.0, fx)
		_dim_if_spent(controller, tuning, fx)
	else:
		_set_glow(controller, tuning, false)
	_age_ghosts(delta, tuning, fx)

	if flare:
		_step_ribbon(delta, controller, fx, fx.style_flare_ribbons)
		_spawn_timer += delta
		if _spawn_timer >= fx.style_flare_interval_s:
			_spawn_timer = fmod(_spawn_timer, fx.style_flare_interval_s)
			_spawn_ghost(controller, tuning, fx, fx.style_flare_color)
		return

	var trails := controller.human_controlled or (tuning.yeet_trail_carrier and controller.is_carrier())
	# The play's shrug is spent (decision 0023): the trail goes out with the glow,
	# so the carrier no longer looks fully lit.
	if _spent and fx.trail_off_when_spent:
		trails = false
	_step_ribbon(delta, controller, fx, trails)
	if ground_fx != null:
		ground_fx.step(delta, controller, fx, trails, tuning.yeet_glow_color)
	if trails and controller.get_speed() >= tuning.yeet_trail_min_speed_mps:
		_spawn_timer += delta
		if tuning.yeet_trail_interval_s > 0.0 and _spawn_timer >= tuning.yeet_trail_interval_s:
			_spawn_timer = fmod(_spawn_timer, tuning.yeet_trail_interval_s)
			_spawn_ghost(controller, tuning, fx)
	else:
		_spawn_timer = 0.0


## Ages every ghost by delta: it cools, swells and is freed at the end of its life.
func _age_ghosts(delta: float, tuning: PlayerVisualTuning, fx: YeetFxTuning) -> void:
	var i := 0
	while i < _ghosts.size():
		var entry: Dictionary = _ghosts[i]
		var age: float = float(entry["age"]) + delta
		entry["age"] = age
		var meshes: Array = entry["meshes"]
		var mat := entry["material"] as ShaderMaterial
		if age >= tuning.yeet_trail_lifetime_s or not _has_valid_mesh(meshes):
			_free_ghost(meshes)
			_ghosts.remove_at(i)
		else:
			var age_t := clampf(age / tuning.yeet_trail_lifetime_s, 0.0, 1.0)
			mat.set_shader_parameter(&"age", age_t)
			_swell_ghost(entry, 1.0 + fx.ghost_swell * age_t)
			i += 1


func _ribbon_points() -> int:
	return ribbon.point_count() if ribbon != null and is_instance_valid(ribbon) else 0


## True while a style flare (not Yeet mode) is what draws the ghosts (tests).
func is_flaring() -> bool:
	return _flare_fading


## True while the Yeet glow is on this body's meshes (tests).
func is_glowing() -> bool:
	return not _glowing.is_empty()


## Puts the glow overlay on the body's meshes, or takes it off. Only touches an
## overlay it set itself, so other overlays stay.
func _set_glow(controller: PlayerController, tuning: PlayerVisualTuning, on: bool,
		fx: YeetFxTuning = null) -> void:
	if not on:
		_spent = false
		for mi in _glowing:
			if is_instance_valid(mi) and mi.material_overlay == _glow_material:
				mi.material_overlay = null
		_glowing.clear()
		return
	if not _glowing.is_empty():
		return
	if _glow_material == null:
		_glow_material = ShaderMaterial.new()
		_glow_material.shader = GLOW_SHADER
	_glow_material.set_shader_parameter(&"glow_color", tuning.yeet_glow_color)
	_glow_material.set_shader_parameter(&"strength", tuning.yeet_glow_strength)
	if fx != null:
		_glow_material.set_shader_parameter(&"hot_color", fx.glow_hot_color)
		_glow_material.set_shader_parameter(&"rim_power", fx.glow_rim_power)
		_glow_material.set_shader_parameter(&"fill", fx.glow_fill)
		_glow_material.set_shader_parameter(&"pulse_hz", fx.glow_pulse_hz)
		_glow_material.set_shader_parameter(&"pulse_share", fx.glow_pulse_share)
		_glow_material.set_shader_parameter(&"band_share", fx.glow_band_share)
		_glow_material.set_shader_parameter(&"band_spacing_m", fx.glow_band_spacing_m)
		_glow_material.set_shader_parameter(&"band_speed_mps", fx.glow_band_speed_mps)
	for mi in _collect_source_meshes(controller):
		if mi.material_overlay == null:
			mi.material_overlay = _glow_material
			_glowing.append(mi)


## The play's Yeet shrug is spent (decision 0023): dim the glow and stop its pulse.
func _dim_if_spent(controller: PlayerController, tuning: PlayerVisualTuning, fx: YeetFxTuning) -> void:
	if _glow_material == null or _glowing.is_empty():
		return
	var spent := controller.tackle != null and is_instance_valid(controller.tackle) \
			and controller.tackle.yeet_shrug_spent()
	var share := fx.glow_spent_share if spent else 1.0
	_glow_material.set_shader_parameter(&"strength", tuning.yeet_glow_strength * share)
	_glow_material.set_shader_parameter(&"pulse_share", fx.glow_pulse_share * (share if spent else 1.0))
	_spent = spent


## True while the glow is dimmed because the play's Yeet shrug is spent (tests).
func is_spent() -> bool:
	return _spent


## Active ghost count (for deterministic unit tests).
func ghost_count() -> int:
	return _ghosts.size()


## Ghost mesh nodes still in the tree (the ribbon and ground effects not counted).
func ghost_node_count() -> int:
	var total := 0
	for child in get_children():
		if child != ribbon and child != ground_fx:
			total += 1
	return total


## Immediately removes and frees all active afterimage ghosts, ribbons and ground
## effects (bursts already in the air finish on their own).
func clear() -> void:
	_spawn_timer = 0.0
	_flare_fading = false
	if ribbon != null and is_instance_valid(ribbon):
		ribbon.clear()
	if ground_fx != null and is_instance_valid(ground_fx):
		ground_fx.stop()
	for entry in _ghosts:
		_free_ghost(entry["meshes"] as Array)
	_ghosts.clear()


func _spawn_ghost(controller: PlayerController, tuning: PlayerVisualTuning, fx: YeetFxTuning,
		cool_override: Variant = null) -> void:
	if tuning.yeet_trail_max_ghosts <= 0:
		return
	while _ghosts.size() >= tuning.yeet_trail_max_ghosts:
		var oldest: Dictionary = _ghosts.pop_front()
		_free_ghost(oldest["meshes"] as Array)

	var mat := ShaderMaterial.new()
	mat.shader = GHOST_SHADER
	var cool: Color = cool_override if cool_override is Color else tuning.yeet_trail_color
	mat.set_shader_parameter(&"cool_color", Color(cool.r, cool.g, cool.b))
	mat.set_shader_parameter(&"hot_color", fx.ghost_hot_color)
	mat.set_shader_parameter(&"alpha", tuning.yeet_trail_alpha)
	mat.set_shader_parameter(&"age", 0.0)
	mat.set_shader_parameter(&"intensity", fx.ghost_intensity)
	mat.set_shader_parameter(&"rim_power", fx.ghost_rim_power)
	mat.set_shader_parameter(&"fill", fx.ghost_fill)

	var ghost_meshes: Array[MeshInstance3D] = []
	var source_meshes := _collect_source_meshes(controller)
	if not source_meshes.is_empty():
		for source_mesh in source_meshes:
			var baked := _bake_source_mesh(source_mesh)
			if baked == null:
				continue
			var world_xform := source_mesh.global_transform if source_mesh.is_inside_tree() else source_mesh.transform
			ghost_meshes.append(_create_ghost_instance(baked, mat, world_xform))
	else:
		if _shared_mesh == null:
			_shared_mesh = _create_mesh()
		var base_xform := controller.global_transform if controller.is_inside_tree() else controller.transform
		var fallback_xform := base_xform * Transform3D(Basis.IDENTITY, Vector3(0.0, GHOST_CENTER_Y_M, 0.0))
		ghost_meshes.append(_create_ghost_instance(_shared_mesh, mat, fallback_xform))

	if ghost_meshes.is_empty():
		return

	var bases: Array[Transform3D] = []
	for g in ghost_meshes:
		bases.append(g.global_transform if g.is_inside_tree() else g.transform)
	_ghosts.append({
		"meshes": ghost_meshes,
		"bases": bases,
		"material": mat,
		"age": 0.0,
	})


## Grows a ghost about where it was spawned, so it puffs out as it fades (#813).
func _swell_ghost(entry: Dictionary, scale: float) -> void:
	var meshes: Array = entry["meshes"]
	var bases: Array = entry.get("bases", [])
	for k in mini(meshes.size(), bases.size()):
		var ghost := meshes[k] as MeshInstance3D
		if ghost == null or not is_instance_valid(ghost):
			continue
		var base: Transform3D = bases[k]
		var swollen := Transform3D(base.basis.scaled_local(Vector3.ONE * scale), base.origin)
		if ghost.is_inside_tree():
			ghost.global_transform = swollen
		else:
			ghost.transform = swollen


## Lays ribbon points at the feet, hands and ball of a trailing player; the ribbons
## of a player who stops trailing just fade out.
func _step_ribbon(delta: float, controller: PlayerController, fx: YeetFxTuning, trails: bool) -> void:
	if ribbon == null or not is_instance_valid(ribbon):
		return
	var anchors: Array = []
	var widths := PackedFloat32Array()
	var drawing := trails and controller.get_speed() >= fx.ribbon_min_speed_mps
	var skeleton := _find_skeleton()
	for bone_name in fx.ribbon_bones:
		var point: Variant = null
		if drawing and skeleton != null:
			var bone := skeleton.find_bone(bone_name)
			if bone >= 0:
				point = skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		anchors.append(point)
		widths.append(1.0)
	if fx.ribbon_ball:
		var point: Variant = null
		var visual := get_parent() as PlayerVisual
		var ball := visual.held_ball() if visual != null else null
		if drawing and ball != null and ball.is_inside_tree():
			point = ball.global_position
		anchors.append(point)
		widths.append(fx.ribbon_ball_width_scale)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	ribbon.step(delta, anchors, widths, fx, cam.global_position if cam != null else null)


func _find_skeleton() -> Skeleton3D:
	if _skeleton != null and is_instance_valid(_skeleton) and _skeleton.is_inside_tree():
		return _skeleton
	_skeleton = null
	var parent := get_parent()
	if parent != null:
		_skeleton = parent.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton != null and not _skeleton.is_inside_tree():
		_skeleton = null
	return _skeleton


func _create_ghost_instance(mesh: Mesh, mat: Material, world_xform: Transform3D) -> MeshInstance3D:
	var ghost := MeshInstance3D.new()
	ghost.mesh = mesh
	ghost.material_override = mat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.top_level = true
	add_child(ghost)
	if ghost.is_inside_tree():
		ghost.global_transform = world_xform
	else:
		ghost.transform = world_xform
	return ghost


func _collect_source_meshes(controller: PlayerController) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	var parent := get_parent()
	if parent is PlayerVisual:
		_collect_meshes_recursive(parent, result)
	if controller != null:
		_collect_meshes_recursive(controller, result)
	return result


func _collect_meshes_recursive(node: Node, result: Array[MeshInstance3D]) -> void:
	if node == self:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.visible and (not mi.is_inside_tree() or mi.is_visible_in_tree()):
			if not result.has(mi):
				result.append(mi)
	for child in node.get_children():
		_collect_meshes_recursive(child, result)


func _bake_source_mesh(source_mesh: MeshInstance3D) -> Mesh:
	if source_mesh.skin != null and not source_mesh.skeleton.is_empty():
		var skin_ref := source_mesh.get_skin_reference()
		if skin_ref != null and skin_ref.get_skeleton().is_valid():
			var baked := source_mesh.bake_mesh_from_current_skeleton_pose()
			if baked != null:
				return baked
	return source_mesh.mesh


func _has_valid_mesh(meshes: Array) -> bool:
	for item in meshes:
		var mesh := item as MeshInstance3D
		if mesh != null and is_instance_valid(mesh):
			return true
	return false


func _create_mesh() -> CapsuleMesh:
	var capsule := CapsuleMesh.new()
	capsule.radius = GHOST_RADIUS_M
	capsule.height = GHOST_HEIGHT_M
	capsule.radial_segments = 10
	capsule.rings = 4
	return capsule


func _free_ghost(meshes: Array) -> void:
	for item in meshes:
		var mesh := item as MeshInstance3D
		if mesh != null and is_instance_valid(mesh):
			if mesh.get_parent() != null:
				mesh.get_parent().remove_child(mesh)
			mesh.free()


func _disconnect_bus() -> void:
	if _connected_bus != null and is_instance_valid(_connected_bus):
		if _connected_bus.match_phase_changed.is_connected(_on_match_phase_changed):
			_connected_bus.match_phase_changed.disconnect(_on_match_phase_changed)
	_connected_bus = null


func _on_match_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	if phase == Phase.WHISTLE or phase == Phase.PRE_SNAP:
		clear()
