# A flat ring on the turf under the player the human controls (issue #209).
# Only a mesh: no collision, physics or area nodes. It follows its body's x/z
# but stays flat on the turf (top level), and shows only while the body's
# human_controlled is true. It polls the flag every frame, so whoever flips it
# (HumanControl in a match, the tutorial, a demo) needs no extra wiring.
class_name ControlRing
extends MeshInstance3D

const DEFAULT_TUNING := preload("res://data/ui/control_ring_tuning.tres")
const RING_SHADER := preload("res://scripts/ui/control_ring.gdshader")

var tuning: ControlRingTuning = DEFAULT_TUNING
var slot := 0
var body: PlayerController
var _material: ShaderMaterial


## Puts a ring on `body` and returns it.
static func attach(target: PlayerController, ring_tuning: ControlRingTuning = null, input_slot := 0) -> ControlRing:
	var ring := ControlRing.new()
	ring.name = "ControlRing"
	ring.body = target
	ring.slot = input_slot
	if ring_tuning != null:
		ring.tuning = ring_tuning
	target.add_child(ring)
	return ring


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for e in tuning.validate():
		push_error("ControlRing: invalid tuning: %s" % e)
	mesh = _build_mesh()
	_material = ShaderMaterial.new()
	_material.shader = RING_SHADER
	_material.set_shader_parameter(&"slot_color", tuning.color_for_slot(slot))
	_material.set_shader_parameter(&"turbo_color", tuning.turbo_color)
	_material.set_shader_parameter(&"active_color", tuning.turbo_active_color)
	_material.set_shader_parameter(&"low_color", tuning.turbo_low_color)
	_material.set_shader_parameter(&"track_color", tuning.turbo_track_color)
	_material.set_shader_parameter(&"low_track_color", tuning.turbo_low_track_color)
	_material.set_shader_parameter(&"low_threshold", tuning.turbo_low_threshold)
	material_override = _material
	if body == null:
		body = get_parent() as PlayerController
	refresh()


func _process(_delta: float) -> void:
	refresh()


## Follows the human-controlled body on the turf and displays its live Turbo.
func refresh() -> void:
	visible = is_instance_valid(body) and body.human_controlled
	if not visible:
		return
	var p := body.global_position
	global_transform = Transform3D(Basis.IDENTITY, Vector3(p.x, tuning.height_m, p.z))
	_material.set_shader_parameter(&"turbo_fraction", clampf(body.get_turbo(), 0.0, 1.0))
	_material.set_shader_parameter(&"turbo_active", body.is_turbo_active())


func _build_mesh() -> ArrayMesh:
	var inner := tuning.inner_radius_m
	var outer := inner + tuning.thickness_m
	var turbo_inner := outer + tuning.turbo_gap_m
	var bands := [Vector2(inner, outer), Vector2(turbo_inner, turbo_inner + tuning.turbo_thickness_m)]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var n := tuning.segments
	for band in bands.size():
		var start := verts.size()
		for i in n + 1:
			var progress := float(i) / n
			var angle := TAU * progress - PI / 2.0
			var dir := Vector3(cos(angle), 0.0, sin(angle))
			verts.append(dir * bands[band].x)
			verts.append(dir * bands[band].y)
			normals.append(Vector3.UP)
			normals.append(Vector3.UP)
			uvs.append(Vector2(progress, band))
			uvs.append(Vector2(progress, band))
		for i in n:
			var a0 := start + i * 2
			var b0 := a0 + 2
			indices.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
