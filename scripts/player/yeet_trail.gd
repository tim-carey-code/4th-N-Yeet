# Shadow / afterimage trail behind a running user-controlled player (and the
# ball carrier, #789) while Yeet Mode is active (issue #450, #505), and the rim
# glow over every player of a team in Yeet mode (#789, yeet_glow.gdshader as a
# material_overlay on the body's meshes). Bakes the player's posed character meshes
# into lightweight unshaded translucent silhouettes placed in world space
# (top_level = true) so they linger behind the runner and fade out linearly over
# yeet_trail_lifetime_s. Falls back to a capsule mesh for bare controllers.
class_name YeetTrail
extends Node3D

const EventsBus := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

const GHOST_RADIUS_M := 0.28
const GHOST_HEIGHT_M := 1.75
const GHOST_CENTER_Y_M := 0.9
const GHOST_TINT := Color(0.08, 0.06, 0.14, 1.0)
const GLOW_SHADER := preload("res://assets/characters/yeet_glow.gdshader")

var _shared_mesh: CapsuleMesh = null
var _ghosts: Array[Dictionary] = []
var _spawn_timer := 0.0
var _connected_bus: EventsBus = null
var _glow_material: ShaderMaterial = null
## Meshes wearing the glow overlay right now.
var _glowing: Array[MeshInstance3D] = []


func _ready() -> void:
	_shared_mesh = _create_mesh()


func _exit_tree() -> void:
	clear()
	_set_glow(null, null, false)
	_disconnect_bus()


## Binds to the match phase bus so ghosts clear on WHISTLE and PRE_SNAP.
func bind_events(bus: EventsBus) -> void:
	var target: EventsBus = bus if bus != null else Events
	if target == _connected_bus:
		return
	_disconnect_bus()
	_connected_bus = target
	if _connected_bus != null:
		_connected_bus.match_phase_changed.connect(_on_match_phase_changed)


## Advances fade timers and spawns new afterimage ghosts when eligible.
func step(delta: float, controller: PlayerController, tuning: PlayerVisualTuning) -> void:
	if delta <= 0.0 or tuning == null:
		return
	if controller == null or not controller.yeet_active:
		clear()
		_set_glow(controller, tuning, false)
		return
	_set_glow(controller, tuning, tuning.yeet_glow_strength > 0.0)

	var i := 0
	while i < _ghosts.size():
		var entry: Dictionary = _ghosts[i]
		var age: float = float(entry["age"]) + delta
		entry["age"] = age
		var meshes: Array = entry["meshes"]
		var mat := entry["material"] as StandardMaterial3D
		if age >= tuning.yeet_trail_lifetime_s or not _has_valid_mesh(meshes):
			_free_ghost(meshes)
			_ghosts.remove_at(i)
		else:
			var remaining := clampf(1.0 - age / tuning.yeet_trail_lifetime_s, 0.0, 1.0)
			var color := mat.albedo_color
			color.a = tuning.yeet_trail_alpha * remaining
			mat.albedo_color = color
			i += 1

	var trails := controller.human_controlled or (tuning.yeet_trail_carrier and controller.is_carrier())
	if trails and controller.get_speed() >= tuning.yeet_trail_min_speed_mps:
		_spawn_timer += delta
		if tuning.yeet_trail_interval_s > 0.0 and _spawn_timer >= tuning.yeet_trail_interval_s:
			_spawn_timer = fmod(_spawn_timer, tuning.yeet_trail_interval_s)
			_spawn_ghost(controller, tuning)
	else:
		_spawn_timer = 0.0


## True while the Yeet glow is on this body's meshes (tests).
func is_glowing() -> bool:
	return not _glowing.is_empty()


## Puts the glow overlay on the body's meshes, or takes it off. Only touches an
## overlay it set itself, so other overlays stay.
func _set_glow(controller: PlayerController, tuning: PlayerVisualTuning, on: bool) -> void:
	if not on:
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
	for mi in _collect_source_meshes(controller):
		if mi.material_overlay == null:
			mi.material_overlay = _glow_material
			_glowing.append(mi)


## Active ghost count (for deterministic unit tests).
func ghost_count() -> int:
	return _ghosts.size()


## Immediately removes and frees all active afterimage ghosts.
func clear() -> void:
	_spawn_timer = 0.0
	for entry in _ghosts:
		_free_ghost(entry["meshes"] as Array)
	_ghosts.clear()


func _spawn_ghost(controller: PlayerController, tuning: PlayerVisualTuning) -> void:
	if tuning.yeet_trail_max_ghosts <= 0:
		return
	while _ghosts.size() >= tuning.yeet_trail_max_ghosts:
		var oldest: Dictionary = _ghosts.pop_front()
		_free_ghost(oldest["meshes"] as Array)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	var tint := tuning.yeet_trail_color
	mat.albedo_color = Color(tint.r, tint.g, tint.b, tuning.yeet_trail_alpha)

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

	_ghosts.append({
		"meshes": ghost_meshes,
		"material": mat,
		"age": 0.0,
	})


func _create_ghost_instance(mesh: Mesh, mat: StandardMaterial3D, world_xform: Transform3D) -> MeshInstance3D:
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
