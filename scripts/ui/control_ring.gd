# A flat ring on the turf under the player the human controls (issue #209).
# Only a mesh: no collision, physics or area nodes. It follows its body's x/z
# but stays flat on the turf (top level), and shows only while the body's
# human_controlled is true. It polls the flag every frame, so whoever flips it
# (HumanControl in a match, the tutorial, a demo) needs no extra wiring.
class_name ControlRing
extends MeshInstance3D

const DEFAULT_TUNING := preload("res://data/ui/control_ring_tuning.tres")

var tuning: ControlRingTuning = DEFAULT_TUNING
var slot := 0
var body: PlayerController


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
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tuning.color_for_slot(slot)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = material
	if body == null:
		body = get_parent() as PlayerController
	refresh()


func _process(_delta: float) -> void:
	refresh()


## Shows or hides the ring and puts it on the turf under the body.
func refresh() -> void:
	if body == null or not is_instance_valid(body):
		visible = false
		return
	visible = body.human_controlled
	var p := body.global_position
	global_transform = Transform3D(Basis.IDENTITY, Vector3(p.x, tuning.height_m, p.z))


func _build_mesh() -> ArrayMesh:
	var inner := tuning.inner_radius_m
	var outer := inner + tuning.thickness_m
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in tuning.segments:
		var a := TAU * i / tuning.segments
		var dir := Vector3(cos(a), 0.0, sin(a))
		verts.append(dir * inner)
		verts.append(dir * outer)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
	var n := tuning.segments
	for i in n:
		var a0 := i * 2
		var b0 := ((i + 1) % n) * 2
		indices.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
