# Shadow / afterimage trail behind a running user-controlled player while Yeet
# Mode is active (issue #450). Lightweight unshaded translucent silhouettes
# placed in world space (top_level = true) so they linger behind the runner and
# fade out linearly over yeet_trail_lifetime_s.
class_name YeetTrail
extends Node3D

const EventsBus := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

const GHOST_RADIUS_M := 0.28
const GHOST_HEIGHT_M := 1.75
const GHOST_CENTER_Y_M := 0.9
const GHOST_TINT := Color(0.08, 0.06, 0.14, 1.0)

var _shared_mesh: CapsuleMesh = null
var _ghosts: Array[Dictionary] = []
var _spawn_timer := 0.0
var _connected_bus: EventsBus = null


func _ready() -> void:
	_shared_mesh = _create_mesh()


func _exit_tree() -> void:
	clear()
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
		return

	var i := 0
	while i < _ghosts.size():
		var entry: Dictionary = _ghosts[i]
		var age: float = float(entry["age"]) + delta
		entry["age"] = age
		var mesh := entry["mesh"] as MeshInstance3D
		var mat := entry["material"] as StandardMaterial3D
		if age >= tuning.yeet_trail_lifetime_s or not is_instance_valid(mesh):
			_free_ghost(mesh)
			_ghosts.remove_at(i)
		else:
			var remaining := clampf(1.0 - age / tuning.yeet_trail_lifetime_s, 0.0, 1.0)
			var color := mat.albedo_color
			color.a = tuning.yeet_trail_alpha * remaining
			mat.albedo_color = color
			i += 1

	if controller.human_controlled and controller.get_speed() >= tuning.yeet_trail_min_speed_mps:
		_spawn_timer += delta
		if tuning.yeet_trail_interval_s > 0.0 and _spawn_timer >= tuning.yeet_trail_interval_s:
			_spawn_timer = fmod(_spawn_timer, tuning.yeet_trail_interval_s)
			_spawn_ghost(controller, tuning)
	else:
		_spawn_timer = 0.0


## Active ghost count (for deterministic unit tests).
func ghost_count() -> int:
	return _ghosts.size()


## Immediately removes and frees all active afterimage ghosts.
func clear() -> void:
	_spawn_timer = 0.0
	for entry in _ghosts:
		_free_ghost(entry["mesh"] as MeshInstance3D)
	_ghosts.clear()


func _spawn_ghost(controller: PlayerController, tuning: PlayerVisualTuning) -> void:
	if tuning.yeet_trail_max_ghosts <= 0:
		return
	while _ghosts.size() >= tuning.yeet_trail_max_ghosts:
		var oldest: Dictionary = _ghosts.pop_front()
		_free_ghost(oldest["mesh"] as MeshInstance3D)

	if _shared_mesh == null:
		_shared_mesh = _create_mesh()

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.albedo_color = Color(GHOST_TINT.r, GHOST_TINT.g, GHOST_TINT.b, tuning.yeet_trail_alpha)

	var ghost := MeshInstance3D.new()
	ghost.mesh = _shared_mesh
	ghost.material_override = mat
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.top_level = true
	add_child(ghost)
	ghost.global_transform = controller.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, GHOST_CENTER_Y_M, 0.0))

	_ghosts.append({
		"mesh": ghost,
		"material": mat,
		"age": 0.0,
	})


func _create_mesh() -> CapsuleMesh:
	var capsule := CapsuleMesh.new()
	capsule.radius = GHOST_RADIUS_M
	capsule.height = GHOST_HEIGHT_M
	capsule.radial_segments = 10
	capsule.rings = 4
	return capsule


func _free_ghost(mesh: MeshInstance3D) -> void:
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
