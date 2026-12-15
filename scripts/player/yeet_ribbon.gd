# Glowing ribbon trails behind a Yeet mode player's feet, hands and the ball (issue
# #813). Each anchor keeps a short list of world points; every frame the ribbons are
# rebuilt as camera-facing triangle strips in one ImmediateMesh, fat and white-hot at
# the head and tapering to a red nothing at the tail. World space (top_level), so the
# trail stays where the body was. Looks only.
class_name YeetRibbon
extends MeshInstance3D

const RIBBON_SHADER := preload("res://assets/characters/yeet_ribbon.gdshader")

var _imesh := ImmediateMesh.new()
var _material := ShaderMaterial.new()
## One entry per anchor: {"points": PackedVector3Array, "ages": PackedFloat32Array}.
var _trails: Array[Dictionary] = []


func _init() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _imesh
	_material.shader = RIBBON_SHADER
	# The strips are rebuilt in world space every frame; never cull them by a stale box.
	extra_cull_margin = 16.0


func _ready() -> void:
	global_transform = Transform3D.IDENTITY


## Ages the ribbons by `delta`, lays new points at `anchors` (world positions, one per
## ribbon; a null entry lets that ribbon only fade) and rebuilds the mesh facing
## `camera_pos` (null: faces straight up). `width_scales` scales each ribbon's width.
func step(delta: float, anchors: Array, width_scales: PackedFloat32Array, fx: YeetFxTuning,
		camera_pos: Variant) -> void:
	if fx == null:
		return
	while _trails.size() < anchors.size():
		_trails.append({"points": PackedVector3Array(), "ages": PackedFloat32Array()})
	for i in _trails.size():
		var trail: Dictionary = _trails[i]
		var points: PackedVector3Array = trail["points"]
		var ages: PackedFloat32Array = trail["ages"]
		for j in ages.size():
			ages[j] += delta
		var drop := 0
		while drop < ages.size() and ages[drop] >= fx.ribbon_lifetime_s:
			drop += 1
		if drop > 0:
			points = points.slice(drop)
			ages = ages.slice(drop)
		var anchor: Variant = anchors[i] if i < anchors.size() else null
		if anchor is Vector3:
			var pos: Vector3 = anchor
			var n := points.size()
			if n < 2 or points[n - 1].distance_to(points[n - 2]) >= fx.ribbon_segment_m:
				points.append(pos)
				ages.append(0.0)
			else:
				points[n - 1] = pos
				ages[n - 1] = 0.0
		while points.size() > fx.ribbon_max_points:
			points.remove_at(0)
			ages.remove_at(0)
		trail["points"] = points
		trail["ages"] = ages
	_rebuild(width_scales, fx, camera_pos)


## Drops every point (whistle, pre-snap, Yeet mode over).
func clear() -> void:
	_trails.clear()
	_imesh.clear_surfaces()


## Points held across all ribbons (for tests and the Deck budget).
func point_count() -> int:
	var total := 0
	for trail in _trails:
		total += (trail["points"] as PackedVector3Array).size()
	return total


## Ribbons drawn on the last rebuild (for tests).
func surface_count() -> int:
	return _imesh.get_surface_count()


func _rebuild(width_scales: PackedFloat32Array, fx: YeetFxTuning, camera_pos: Variant) -> void:
	_imesh.clear_surfaces()
	_material.set_shader_parameter(&"intensity", fx.ribbon_intensity)
	_material.set_shader_parameter(&"core_white", fx.ribbon_core_white)
	for i in _trails.size():
		var points: PackedVector3Array = _trails[i]["points"]
		var ages: PackedFloat32Array = _trails[i]["ages"]
		var n := points.size()
		if n < 2:
			continue
		var half_width := fx.ribbon_width_m * (width_scales[i] if i < width_scales.size() else 1.0)
		_imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _material)
		for j in n:
			var t := float(j) / float(n - 1)  # 0 tail .. 1 head
			var life := clampf(1.0 - ages[j] / fx.ribbon_lifetime_s, 0.0, 1.0)
			var p := points[j]
			var along := points[mini(j + 1, n - 1)] - points[maxi(j - 1, 0)]
			var facing := (camera_pos as Vector3) - p if camera_pos is Vector3 else Vector3.UP
			var side := along.cross(facing)
			if side.length_squared() < 0.000001:
				side = along.cross(Vector3.UP)
			if side.length_squared() < 0.000001:
				side = Vector3.RIGHT
			side = side.normalized() * half_width * t * (0.35 + 0.65 * life)
			var color := _ramp(fx, t)
			color.a *= t * life
			_imesh.surface_set_color(color)
			_imesh.surface_set_uv(Vector2(t, 0.0))
			_imesh.surface_add_vertex(p + side)
			_imesh.surface_set_color(color)
			_imesh.surface_set_uv(Vector2(t, 1.0))
			_imesh.surface_add_vertex(p - side)
		_imesh.surface_end()


## Tail -> middle -> head colour at t (0 tail, 1 head).
static func _ramp(fx: YeetFxTuning, t: float) -> Color:
	if t < 0.5:
		return fx.ribbon_tail_color.lerp(fx.ribbon_mid_color, t * 2.0)
	return fx.ribbon_mid_color.lerp(fx.ribbon_head_color, (t - 0.5) * 2.0)
