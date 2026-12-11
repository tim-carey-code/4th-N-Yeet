# Distant dusk city backdrop (issue #455): a ring of far skyline buildings with
# lit windows, a neon ferris wheel and a lit pier on one side, and a dark ground
# disc out to the horizon so the stands never sit in a void. The sky itself is
# the Environment's sky shader (assets/arenas/dusk_sky.gdshader, match.tscn).
#
# Visual only: no collision, bodies or lights, nothing inside the stands, and
# every distance derives from ArenaData so 7v7 and 11v11 both work. Look target:
# art/concept/Neon Raccoon Boardwalk Arena.png.
#
# Draw-call budget (Compatibility renderer, Steam Deck): one MultiMesh for all
# buildings (about 100 boxes, 12 tris each), one for the wheel spokes, one for
# the pier bulbs, plus 2 tori and the ground disc. About 6 draw calls.
#
# Every number marked GUESS is a tuning value for the Art Director to adjust.
class_name ArenaSkyline
extends Node3D

const SKYLINE_SHADER_PATH := "res://assets/arenas/skyline.gdshader"

## How far the near building ring starts beyond the arena's outer edge, in
## meters. Must clear the stands, containers and boardwalk props. GUESS.
const RING_GAP_M := 180.0
## Second, taller ring behind the first, in meters. GUESS.
const RING_DEPTH_M := 90.0
## Building footprint width and height ranges, in meters. GUESS.
const WIDTH_RANGE := Vector2(22.0, 46.0)
const HEIGHT_RANGE := Vector2(40.0, 150.0)
## Direction of the sea side (a compass angle on the XZ plane, degrees from +X)
## and half the width of the gap left in the skyline for the pier. GUESS.
const SEA_ANGLE_DEG := 20.0
const SEA_HALF_WIDTH_DEG := 32.0
const SEED := 455

## Ferris wheel: rim radius, how far past the building ring it stands and how
## fast it turns (radians per second). GUESS.
const WHEEL_RADIUS_M := 42.0
const WHEEL_SPOKES := 12
const WHEEL_SPIN_RAD_PER_SEC := 0.06
const WHEEL_ANGLE_OFFSET_DEG := -20.0
## Pier: bulbs along a straight line out to sea, from the ring toward the horizon.
const PIER_BULB_COUNT := 36
const PIER_LENGTH_M := 240.0
const PIER_BULB_SPACING_ROW_M := 6.0

const GROUND_COLOR := Color(0.07, 0.04, 0.12)
const GROUND_Y := -0.25
const GROUND_RADIUS_M := 900.0

## Where each building went (read by tests: a headless MultiMesh keeps no
## instance transforms). Transform scale is the building size, origin its centre.
var building_transforms: Array[Transform3D] = []
var ring_inner_radius_m := 0.0

var _arena: ArenaData
var _wheel: Node3D


## Builds the backdrop for `arena`. Returns an empty node for invalid data.
static func create(arena: ArenaData) -> ArenaSkyline:
	var s := ArenaSkyline.new()
	s.name = "Skyline"
	s._arena = arena
	if arena != null:
		s._build()
	return s


func _process(delta: float) -> void:
	if _wheel != null:
		_wheel.rotate_object_local(Vector3.FORWARD, WHEEL_SPIN_RAD_PER_SEC * delta)


func _build() -> void:
	var half := Vector2(_arena.total_width_m(), _arena.total_length_m()) / 2.0
	ring_inner_radius_m = maxf(half.x, half.y) + RING_GAP_M
	_build_ground()
	_build_buildings()
	_build_wheel()
	_build_pier()


func _sea_dir() -> Vector3:
	var a := deg_to_rad(SEA_ANGLE_DEG)
	return Vector3(cos(a), 0.0, sin(a))


func _build_ground() -> void:
	var m := MeshInstance3D.new()
	m.name = "Ground"
	var disc := CylinderMesh.new()
	disc.top_radius = GROUND_RADIUS_M
	disc.bottom_radius = GROUND_RADIUS_M
	disc.height = 0.1
	disc.radial_segments = 32
	disc.rings = 1
	disc.cap_bottom = false
	m.mesh = disc
	m.material_override = _unshaded(GROUND_COLOR)
	m.position = Vector3(0, GROUND_Y - 0.05, 0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func _build_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var sea := deg_to_rad(SEA_ANGLE_DEG)
	var gap := deg_to_rad(SEA_HALF_WIDTH_DEG)
	for ring in 2:
		var radius := ring_inner_radius_m + ring * RING_DEPTH_M
		var angle := rng.randf() * 0.1
		while angle < TAU:
			var w := rng.randf_range(WIDTH_RANGE.x, WIDTH_RANGE.y)
			var depth := rng.randf_range(WIDTH_RANGE.x, WIDTH_RANGE.y)
			# Angle this building covers on the ring, plus a small random gap.
			var span := w / radius
			var mid := angle + span / 2.0
			angle += span + rng.randf_range(0.0, 0.5 * span)
			if absf(angle_difference(mid, sea)) < gap:
				continue
			# The back ring is taller so both layers show over each other.
			var h := rng.randf_range(HEIGHT_RANGE.x, HEIGHT_RANGE.y) * (1.0 + 0.25 * ring)
			var pos := Vector3(cos(mid) * radius, h / 2.0, sin(mid) * radius)
			var basis := Basis(Vector3.UP, -mid + PI / 2.0).scaled(Vector3(w, h, depth))
			building_transforms.append(Transform3D(basis, pos))
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = building_transforms.size()
	for i in building_transforms.size():
		mm.set_instance_transform(i, building_transforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Buildings"
	mi.multimesh = mm
	var shader := load(SKYLINE_SHADER_PATH) as Shader
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mi.material_override = mat
	else:
		push_warning("ArenaSkyline: missing %s" % SKYLINE_SHADER_PATH)
		mi.material_override = _unshaded(Color(0.05, 0.03, 0.09))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	add_child(mi)


## The neon ferris wheel from the concept art, standing on the sea side's edge,
## its rim facing the arena.
func _build_wheel() -> void:
	var a := deg_to_rad(SEA_ANGLE_DEG + SEA_HALF_WIDTH_DEG + WHEEL_ANGLE_OFFSET_DEG)
	var r := ring_inner_radius_m + 60.0
	_wheel = Node3D.new()
	_wheel.name = "FerrisWheel"
	var pos := Vector3(cos(a) * r, WHEEL_RADIUS_M + 4.0, sin(a) * r)
	# Local -Z faces the arena centre, so the wheel's plane is the XY plane.
	_wheel.transform = Transform3D(Basis.looking_at(Vector3(-pos.x, 0.0, -pos.z).normalized(), Vector3.UP), pos)
	add_child(_wheel)
	var rim := TorusMesh.new()
	rim.inner_radius = WHEEL_RADIUS_M - 0.7
	rim.outer_radius = WHEEL_RADIUS_M + 0.7
	rim.rings = 40
	rim.ring_segments = 6
	var rim_mi := MeshInstance3D.new()
	rim_mi.name = "Rim"
	rim_mi.mesh = rim
	rim_mi.material_override = _unshaded(Color(1.0, 0.3, 0.75))
	rim_mi.rotation_degrees = Vector3(90, 0, 0)
	_wheel.add_child(rim_mi)
	var hub := TorusMesh.new()
	hub.inner_radius = WHEEL_RADIUS_M * 0.55
	hub.outer_radius = WHEEL_RADIUS_M * 0.55 + 0.6
	hub.rings = 32
	hub.ring_segments = 6
	var hub_mi := MeshInstance3D.new()
	hub_mi.name = "InnerRing"
	hub_mi.mesh = hub
	hub_mi.material_override = _unshaded(Color(0.25, 0.95, 0.9))
	hub_mi.rotation_degrees = Vector3(90, 0, 0)
	_wheel.add_child(hub_mi)
	var spoke := BoxMesh.new()
	spoke.size = Vector3(0.5, WHEEL_RADIUS_M * 2.0, 0.5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = spoke
	mm.instance_count = WHEEL_SPOKES / 2
	for i in WHEEL_SPOKES / 2:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, PI * i / (WHEEL_SPOKES / 2.0)), Vector3.ZERO))
	var spokes := MultiMeshInstance3D.new()
	spokes.name = "Spokes"
	spokes.multimesh = mm
	spokes.material_override = _unshaded(Color(0.95, 0.5, 0.85))
	_wheel.add_child(spokes)
	# A support leg pair so it stands on the ground.
	var leg := BoxMesh.new()
	leg.size = Vector3(0.9, WHEEL_RADIUS_M + 4.0, 0.9)
	for sx: float in [-1.0, 1.0]:
		var l := MeshInstance3D.new()
		l.name = "Leg%+d" % int(sx)
		l.mesh = leg
		l.material_override = _unshaded(Color(0.2, 0.1, 0.25))
		l.position = Vector3(sx * 7.0, -(WHEEL_RADIUS_M + 4.0) / 2.0, 0)
		l.rotation = Vector3(0, 0, -sx * 0.22)
		_wheel.add_child(l)


## Warm bulbs in two rows along a pier running out to sea, and a few lamp posts.
func _build_pier() -> void:
	var dir := _sea_dir()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var bulb := SphereMesh.new()
	bulb.radius = 1.1
	bulb.height = 2.2
	bulb.radial_segments = 6
	bulb.rings = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bulb
	mm.instance_count = PIER_BULB_COUNT * 2
	var start := ring_inner_radius_m * 0.75
	for i in PIER_BULB_COUNT:
		var along := start + PIER_LENGTH_M * float(i) / PIER_BULB_COUNT
		for j in 2:
			var s := -1.0 if j == 0 else 1.0
			var p := dir * along + side * s * PIER_BULB_SPACING_ROW_M + Vector3(0, 4.5, 0)
			mm.set_instance_transform(i * 2 + j, Transform3D(Basis.IDENTITY, p))
	var mi := MultiMeshInstance3D.new()
	mi.name = "PierLights"
	mi.multimesh = mm
	mi.material_override = _unshaded(Color(1.0, 0.75, 0.4))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	add_child(mi)


func _unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
