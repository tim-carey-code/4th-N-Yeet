# Street arena dressing (issues #166, #841): a small crowd of onlookers, wall
# panels, light masts, end-zone and midfield paint, shipping containers and
# boardwalk props, plus the street itself (ArenaStreet: asphalt and curb, cage
# fence, alley facades, hoops and playground), all built procedurally from an
# ArenaData resource around the blockout field (docs/gdd/04-field-walls-and-physics.md,
# art/bible.md). The old stadium stands, jumbotrons and 1,300-fan crowd are gone.
#
# Visual only. Nothing here has a collision shape, a body or a physics layer, and
# nothing is placed inside the walls' inner faces except flat paint quads that sit
# 2 cm off the wall face. Every size derives from ArenaData and the wall height,
# so 7v7 and 11v11 both dress correctly; no yardage is assumed.
#
# Draw-call budget (Compatibility renderer, Steam Deck): one MultiMesh for the
# onlookers (358-tri fan, #219, dozens of them, no shadows), one MultiMesh per
# wall for panels, a few mural quads and one neon trim per brick wall (#799),
# 4 light mast meshes with a flare card each (#799), one MultiMesh for every container (#220),
# the street (ArenaStreet, about 22 draws) and the boardwalk buildings and props
# (#448, ArenaBoardwalk). About 90 draw calls and 4 lights.
#
# Every number marked GUESS is a tuning value the GDD does not give, for the game
# designer and Art Director to adjust by eye.
class_name ArenaDressing
extends Node3D

## Depth of the street apron: from the outside of a wall to the back of the cage
## fence and lot, in meters. The containers and boardwalk sit behind it. GUESS.
const APRON_DEPTH_M := 7.0
## Height of the loading docks the boardwalk props stand on, in meters. GUESS.
const DECK_HEIGHT_M := 1.2
## Width of the gap left at the middle of each end for the hoop and the props
## that flank it, in meters. GUESS.
const GATE_WIDTH_M := 10.0
## Street onlookers (issue #841): a handful, in clusters along the sidelines and
## behind the end lines. Fan prop (issue #219): 1.8 m tall with arms up, feet on
## its origin, facing +Z, one flat colour per triangle and a hoodie tint mask in
## vertex alpha.
const CROWD_MESH_PATH := "res://assets/arenas/crowd_spectator.glb"
const CROWD_SHADER_PATH := "res://assets/arenas/crowd_spectator.gdshader"
## Meters of sideline per cluster of onlookers, and fans per cluster. GUESS.
const CLUSTER_PITCH_M := 16.0
const CLUSTER_SIZE := Vector2i(3, 5)
## How far a cluster stands from the wall, in meters (just inside the cage fence).
const CLUSTER_OFFSET_M := 1.8
## Per-fan random size, yaw (degrees off facing the field) and brightness. GUESS.
const CROWD_SCALE_RANGE := Vector2(0.9, 1.05)
const CROWD_YAW_JITTER_DEG := 25.0
const CROWD_SHADE_RANGE := Vector2(0.8, 1.0)
## Fixed seed so the crowd looks the same every run.
const CROWD_SEED := 166

## How far the paint sits off the wall face so it never z-fights. Purely visual.
const PAINT_OFFSET_M := 0.02
## The neon strip along the top of each solid wall's inside face (#799): thin,
## HDR-bright so the match glow blooms it, and it marks the wall line from any
## camera. GUESS.
const TRIM_HEIGHT_M := 0.1
const TRIM_ENERGY := 2.2

## Light masts, one per corner. GUESS.
## The light mast (issue #841) is built here from a pole and a lamp bank: base at
## its origin, lamps facing -Z, TOWER_HEIGHT_M tall.
const TOWER_HEIGHT_M := 20.0
## Centre of the model's six-lamp bank, measured from the mesh, and how far in
## front of the tower's centre line the spotlight sits.
const LAMP_BANK_Y_M := 18.4
const LAMP_FRONT_M := 2.2
const TOWER_OUT_M := 3.0
const LIGHT_ANGLE_DEG := 55.0

# Palette: desaturated environment so team colors pop (art bible section 2).
const STAND_EDGE_COLOR := Color(0.16, 0.17, 0.19)
const TRIM_COLOR := Color(0.9, 0.62, 0.1)
const CROWD_COLORS: Array[Color] = [
	Color(0.55, 0.3, 0.2), Color(0.25, 0.4, 0.5), Color(0.6, 0.55, 0.45), Color(0.35, 0.35, 0.4),
	Color(0.5, 0.2, 0.25), Color(0.3, 0.45, 0.3), Color(0.7, 0.65, 0.55),
]
const END_ZONE_BORDER_COLOR := Color(0.85, 0.85, 0.85)
const POLE_COLOR := Color(0.3, 0.32, 0.35)

## Shipping containers behind the street apron on both sides (issue #220). The mesh is 6 m long
## on X, 2.6 m high, 2.4 m deep, origin at the bottom centre. GUESS values.
const CONTAINER_MESH_PATH := "res://assets/arenas/shipping_container.glb"
const CONTAINER_SIZE := Vector3(6.0, 2.6, 2.4)
## Gap between the back of the apron and the container row, in meters.
const CONTAINER_GAP_M := 1.5
## Room each slot along a side takes, in meters (container length plus a gap).
const CONTAINER_PITCH_M := 7.5
## Hard cap so long arenas stay inside the triangle budget (about 2.8k tris each).
const CONTAINER_MAX := 20
## Chance a slot is empty, a single container, or a stack of two.
const CONTAINER_EMPTY_CHANCE := 0.35
const CONTAINER_STACK_CHANCE := 0.3
## Small random turn so the rows do not look machine-placed, in degrees.
const CONTAINER_YAW_JITTER_DEG := 4.0
const CONTAINER_SEED := 220
## Dull paint tints multiplied over the texture; desaturated so team colors pop.
const CONTAINER_TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(1.0, 0.72, 0.62), Color(0.78, 0.9, 1.0), Color(0.9, 0.95, 0.82),
]

## Paint heights, between the end zone (0.004) and the white lines (0.01).
const PAINT_Y := 0.006

## Where each shipping container went (read by tests: a headless MultiMesh does
## not keep its instance transforms).
var container_transforms: Array[Transform3D] = []

var _arena: ArenaData
## Walls and lighting look (#799); see ArenaLook.
var _look: ArenaLook
var _mural_materials: Dictionary = {}
var _flare_mat: ShaderMaterial
var _wall_t: float = Field.WALL_THICKNESS_M
## Where each onlooker stands, as built. Kept for tests: a headless MultiMesh
## does not hand its transforms back.
var crowd_transforms: Array[Transform3D] = []


## Builds the dressing for `arena`. Returns an empty node for invalid data so the
## field still builds.
static func create(arena: ArenaData, look: ArenaLook = null) -> ArenaDressing:
	var d := ArenaDressing.new()
	d.name = "Dressing"
	d._arena = arena
	d._look = look if look != null else ArenaLook.default_look()
	d._build()
	return d


func _build() -> void:
	_build_street()
	_build_crowd()
	_build_wall_panels()
	_build_paint()
	_build_towers()
	_build_containers()
	_build_boardwalk()


## Half the playing area (wall to wall) in X and Z.
func _half() -> Vector2:
	return Vector2(_arena.total_width_m(), _arena.total_length_m()) / 2.0


## Distance from the play area edge to the back of the street apron.
func apron_extent_m() -> float:
	return _wall_t + APRON_DEPTH_M


## Height of the loading docks the boardwalk props stand on.
func deck_height_m() -> float:
	return DECK_HEIGHT_M


# ---- street -----------------------------------------------------------------

func _build_street() -> void:
	add_child(ArenaStreet.create(_half(), _wall_t, apron_extent_m(), GATE_WIDTH_M))


# ---- onlookers --------------------------------------------------------------

## A handful of street onlookers in clusters along the sidelines and behind the
## end lines. One MultiMesh, one draw call, deterministic.
func _build_crowd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = CROWD_SEED
	var half := _half()
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var edge := _wall_t + CLUSTER_OFFSET_M
	for sign_x: float in [-1.0, 1.0]:
		var count := maxi(1, int(2.0 * half.y / CLUSTER_PITCH_M))
		for i in count:
			var along := -half.y + (i + 0.5) * 2.0 * half.y / count
			_cluster(rng, transforms, colors, Vector3(sign_x * (half.x + edge), 0, along), Vector3(-sign_x, 0, 0))
	for sign_z: float in [-1.0, 1.0]:
		# Ends: two clusters, one either side of the hoop gate.
		for sign_g: float in [-1.0, 1.0]:
			var x := sign_g * (GATE_WIDTH_M / 2.0 + 3.0)
			_cluster(rng, transforms, colors, Vector3(x, 0, sign_z * (half.y + edge)), Vector3(0, 0, -sign_z))
	# One MultiMesh, one draw call. Instance color is an overall shade (the
	# renderer multiplies it into the baked vertex colours); custom data is the
	# hoodie colour the shader puts on the masked triangles.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = crowd_mesh()
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		var shade := rng.randf_range(CROWD_SHADE_RANGE.x, CROWD_SHADE_RANGE.y)
		mm.set_instance_color(i, Color(shade, shade, shade))
		mm.set_instance_custom_data(i, colors[i])
	crowd_transforms = transforms
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "Crowd"
	crowd.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load(CROWD_SHADER_PATH)
	crowd.material_override = m
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crowd)


## A loose bunch of onlookers around `center`, all facing `facing`.
func _cluster(rng: RandomNumberGenerator, transforms: Array[Transform3D], colors: Array[Color],
		center: Vector3, facing: Vector3) -> void:
	var n := rng.randi_range(CLUSTER_SIZE.x, CLUSTER_SIZE.y)
	for i in n:
		var size := rng.randf_range(CROWD_SCALE_RANGE.x, CROWD_SCALE_RANGE.y)
		var pos := center + Vector3(rng.randf_range(-1.6, 1.6), 0, rng.randf_range(-1.6, 1.6))
		# Keep fans in the strip between the wall and the cage fence.
		var yaw := deg_to_rad(rng.randf_range(-CROWD_YAW_JITTER_DEG, CROWD_YAW_JITTER_DEG))
		var basis := Basis.looking_at(facing, Vector3.UP, true).rotated(Vector3.UP, yaw).scaled(Vector3.ONE * size)
		transforms.append(Transform3D(basis, pos))
		colors.append(CROWD_COLORS[rng.randi() % CROWD_COLORS.size()])


## The spectator mesh from the prop .glb (one surface, no textures).
static func crowd_mesh() -> Mesh:
	var scene := (load(CROWD_MESH_PATH) as PackedScene).instantiate()
	var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := mi.mesh
	scene.free()
	return mesh


# ---- wall panels -------------------------------------------------------------

func _build_wall_panels() -> void:
	var root := Node3D.new()
	root.name = "WallPanels"
	add_child(root)
	var half := _half()
	var h := _arena.wall_height_m
	# Each entry: wall, center of the inner face, direction along the wall, direction the face looks.
	var specs: Array[Dictionary] = [
		{"wall": ArenaData.Wall.HOME_END, "origin": Vector3(0, 0, -half.y), "along": Vector3.RIGHT, "out": Vector3.BACK, "len": half.x * 2.0},
		{"wall": ArenaData.Wall.AWAY_END, "origin": Vector3(0, 0, half.y), "along": Vector3.RIGHT, "out": Vector3.FORWARD, "len": half.x * 2.0},
		{"wall": ArenaData.Wall.LEFT_SIDE, "origin": Vector3(half.x, 0, 0), "along": Vector3.BACK, "out": Vector3.LEFT, "len": half.y * 2.0},
		{"wall": ArenaData.Wall.RIGHT_SIDE, "origin": Vector3(-half.x, 0, 0), "along": Vector3.BACK, "out": Vector3.RIGHT, "len": half.y * 2.0},
	]
	for spec in specs:
		var surface := _arena.wall_surfaces[spec["wall"]]
		# Chain-link stays see-through and rattly, so it gets no paint or trim.
		if surface == ArenaData.WallSurface.CHAINLINK:
			continue
		if surface == ArenaData.WallSurface.CONCRETE:
			_mural_strip(root, spec, h)
		_trim_strip(root, spec, h)


## Graffiti murals along a brick (concrete) wall's inside face (#799). Padded
## and chain-link walls draw their own detail in the wall shader. One mesh per
## mural, sharing one material per texture; deterministic per wall.
func _mural_strip(parent: Node3D, spec: Dictionary, h: float) -> void:
	var holder := Node3D.new()
	holder.name = "Panels_%d" % spec["wall"]
	parent.add_child(holder)
	var length: float = spec["len"]
	var usable := length - 2.0 * _look.mural_corner_gap_m
	var pitch := maxf(_look.mural_pitch_m, 0.5)
	var count := maxi(1, int(usable / pitch)) if usable > 0.0 else 0
	var out: Vector3 = spec["out"]
	var along: Vector3 = spec["along"]
	var basis := Basis(Vector3.UP.cross(out), Vector3.UP, out)
	var mural_h := h * _look.mural_height_share
	var textures := WallLook.MURAL_TEXTURES
	var start := -(count - 1) * pitch / 2.0
	for i in count:
		var tex: Texture2D = textures[(int(spec["wall"]) * 3 + i) % textures.size()]
		var aspect := float(tex.get_width()) / maxf(float(tex.get_height()), 1.0)
		var w := minf(mural_h * aspect, pitch * 0.9)
		var quad := QuadMesh.new()
		quad.size = Vector2(w, w / aspect)
		var mural := MeshInstance3D.new()
		mural.name = "Mural_%d" % i
		mural.mesh = quad
		mural.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mural.material_override = _mural_material(tex)
		var pos: Vector3 = spec["origin"] + along * (start + i * pitch) + out * PAINT_OFFSET_M
		# Bottom of the art a little above the turf, under the trim.
		pos.y = minf(0.35 + quad.size.y / 2.0, h - TRIM_HEIGHT_M - quad.size.y / 2.0)
		mural.transform = Transform3D(basis, pos)
		mural.add_to_group(&"wall_murals")
		holder.add_child(mural)



func _mural_material(tex: Texture2D) -> StandardMaterial3D:
	if not _mural_materials.has(tex):
		_mural_materials[tex] = WallLook.mural_material(tex)
	return _mural_materials[tex]


## A neon strip along the top of the wall's inside face so the wall line reads
## from any camera; HDR-bright so it blooms.
func _trim_strip(parent: Node3D, spec: Dictionary, h: float) -> void:
	var out: Vector3 = spec["out"]
	var quad := QuadMesh.new()
	quad.size = Vector2(spec["len"], TRIM_HEIGHT_M)
	var node := MeshInstance3D.new()
	node.name = "Trim_%d" % spec["wall"]
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var trim := _unshaded(TRIM_COLOR)
	trim.albedo_color = TRIM_COLOR * TRIM_ENERGY
	node.material_override = trim
	var pos: Vector3 = spec["origin"] + out * PAINT_OFFSET_M * 1.5
	pos.y = h - TRIM_HEIGHT_M
	node.transform = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), pos)
	parent.add_child(node)


# ---- paint -------------------------------------------------------------------

func _build_paint() -> void:
	var paint := Node3D.new()
	paint.name = "Paint"
	add_child(paint)
	var field_w := _arena.field_width_m()
	var ez := ArenaData.yd_to_m(_arena.end_zone_depth_yd)
	var half_field := _arena.field_length_m() / 2.0
	# End-zone and midfield paint now come from the field's own textures and
	# decals (FieldSurface, #445); only the white back border is drawn here.
	for sign_z: float in [-1.0, 1.0]:
		var z0 := sign_z * (half_field + ez / 2.0)
		var tag := "Home" if sign_z < 0.0 else "Away"
		var border := Field.LINE_WIDTH_M * 1.5
		var inset := border * 2.0
		_plane(paint, "%sEndZoneBack" % tag, Vector2(field_w - 2.0 * inset, border), Vector3(0, PAINT_Y * 1.5, z0 + sign_z * (ez / 2.0 - inset)), END_ZONE_BORDER_COLOR)
	# Dark strip along the foot of each wall, on the apron, to frame the field.
	var half := _half()
	var strip := 0.5
	for sign_x: float in [-1.0, 1.0]:
		_plane(paint, "ApronStrip_X%+d" % int(sign_x), Vector2(strip, half.y * 2.0), Vector3(sign_x * (half.x - strip / 2.0), PAINT_Y, 0), STAND_EDGE_COLOR)
	for sign_z: float in [-1.0, 1.0]:
		_plane(paint, "ApronStrip_Z%+d" % int(sign_z), Vector2(half.x * 2.0, strip), Vector3(0, PAINT_Y, sign_z * (half.y - strip / 2.0)), STAND_EDGE_COLOR)


# ---- light masts -------------------------------------------------------

func _build_towers() -> void:
	var half := _half()
	var out := apron_extent_m() + TOWER_OUT_M
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var tower := Node3D.new()
			tower.name = "Tower_%+d%+d" % [int(sx), int(sz)]
			tower.position = Vector3(sx * (half.x + out), 0, sz * (half.y + out))
			add_child(tower)
			tower.add_child(_light_mast())
			# Empty node at the lamp bank that aims the light; local -Z is the beam.
			var head := Node3D.new()
			head.name = "Head"
			head.position = Vector3(0, LAMP_BANK_Y_M, -LAMP_FRONT_M)
			tower.add_child(head)
			var light := SpotLight3D.new()
			light.name = "Light"
			light.light_energy = _look.floodlight_energy
			light.light_color = _look.floodlight_color
			light.spot_angle = LIGHT_ANGLE_DEG
			light.spot_range = Vector3(half.x + out, TOWER_HEIGHT_M, half.y + out).length() * 1.6
			light.shadow_enabled = false
			head.add_child(light)
			# A hot flare card on the lamp bank (#799) so the lights blow out.
			var flare := MeshInstance3D.new()
			flare.name = "Flare"
			var card := QuadMesh.new()
			card.size = _look.flare_size_m
			flare.mesh = card
			flare.material_override = _flare_material()
			flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			head.add_child(flare)
			# Aim the lamp bank (and its light, which shines along -Z) at midfield:
			# yaw the tower so local -Z points at the center, then tilt the light down.
			tower.rotation.y = atan2(tower.position.x, tower.position.z)
			var dist := Vector2(tower.position.x, tower.position.z).length()
			head.rotation.x = -atan2(head.position.y, dist - LAMP_FRONT_M)


## A tall steel mast with a lamp bank on an arm, facing -Z (issue #841).
func _light_mast() -> Node3D:
	var mast := Node3D.new()
	mast.name = "Model"
	var steel := _lit(POLE_COLOR)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.18
	pole.bottom_radius = 0.3
	pole.height = TOWER_HEIGHT_M
	pole.radial_segments = 8
	pole.rings = 1
	var pm := MeshInstance3D.new()
	pm.name = "Pole"
	pm.mesh = pole
	pm.position.y = TOWER_HEIGHT_M / 2.0
	pm.material_override = steel
	mast.add_child(pm)
	_box(mast, "Arm", Vector3(0.2, 0.2, LAMP_FRONT_M), Vector3(0, LAMP_BANK_Y_M, -LAMP_FRONT_M / 2.0), steel)
	_box(mast, "Housing", Vector3(2.4, 1.0, 0.5), Vector3(0, LAMP_BANK_Y_M, -LAMP_FRONT_M), steel)
	_plane_face(mast, "Lamps", Vector2(2.2, 0.8), Vector3(0, LAMP_BANK_Y_M, -LAMP_FRONT_M - 0.26))
	return mast

func _flare_material() -> ShaderMaterial:
	if _flare_mat == null:
		_flare_mat = WallLook.flare_material(_look)
	return _flare_mat


## Hot white lamp face on the front (-Z) of a housing.
func _plane_face(parent: Node3D, face_name: String, size: Vector2, pos: Vector3) -> void:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.name = face_name
	mi.mesh = q
	mi.position = pos
	# QuadMesh faces +Z; turn it to face -Z.
	mi.rotation.y = PI
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := _unshaded(Color(1.0, 0.95, 0.8))
	m.albedo_color = Color(1.0, 0.95, 0.8) * 2.5
	mi.material_override = m
	parent.add_child(mi)


# ---- boardwalk buildings and props -----------------------------------------

## The warehouse, arcade, hot dog stand, ticket booth and cabinet behind the end
## street apron (issue #448), built by ArenaBoardwalk.
func _build_boardwalk() -> void:
	add_child(ArenaBoardwalk.create(_half(), apron_extent_m(), GATE_WIDTH_M, deck_height_m()))


# ---- shipping containers ----------------------------------------------------

## Rows of containers behind both sidelines, some stacked two high. One
## MultiMesh, so the whole set is a single draw call. Visual only.
func _build_containers() -> void:
	var mesh := _container_mesh()
	if mesh == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = CONTAINER_SEED
	var half := _half()
	# Long axis runs along Z (parallel to the side walls), so the 2.4 m depth faces out.
	var x := half.x + apron_extent_m() + CONTAINER_GAP_M + CONTAINER_SIZE.z / 2.0
	var slots := maxi(1, int(2.0 * half.y / CONTAINER_PITCH_M))
	var start := -(slots - 1) * CONTAINER_PITCH_M / 2.0
	var transforms := container_transforms
	transforms.clear()
	var colors: Array[Color] = []
	for sign_x: float in [-1.0, 1.0]:
		for i in slots:
			var roll := rng.randf()
			var tint := CONTAINER_TINTS[rng.randi() % CONTAINER_TINTS.size()]
			var yaw := PI / 2.0 + deg_to_rad(rng.randf_range(-CONTAINER_YAW_JITTER_DEG, CONTAINER_YAW_JITTER_DEG))
			if roll < CONTAINER_EMPTY_CHANCE:
				continue
			var height := 2 if roll > 1.0 - CONTAINER_STACK_CHANCE else 1
			for level in height:
				if transforms.size() >= CONTAINER_MAX:
					break
				var pos := Vector3(sign_x * x, level * CONTAINER_SIZE.y, start + i * CONTAINER_PITCH_M)
				# The top box turns a little the other way, like a careless crane drop.
				var turn := yaw if level == 0 else yaw - deg_to_rad(rng.randf_range(1.0, CONTAINER_YAW_JITTER_DEG))
				transforms.append(Transform3D(Basis(Vector3.UP, turn), pos))
				colors.append(CONTAINER_TINTS[rng.randi() % CONTAINER_TINTS.size()] if level > 0 else tint)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.name = "Containers"
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Tint the model's own material per instance.
	var src := mesh.surface_get_material(0)
	if src is BaseMaterial3D:
		var m := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
		m.vertex_color_use_as_albedo = true
		node.material_override = m
	add_child(node)


## The container model's mesh, or null if the file is missing (the arena still builds).
func _container_mesh() -> Mesh:
	var scene := load(CONTAINER_MESH_PATH) as PackedScene
	if scene == null:
		push_warning("ArenaDressing: missing %s" % CONTAINER_MESH_PATH)
		return null
	var inst := scene.instantiate()
	var found := inst.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	inst.free()
	return mesh


# ---- helpers -----------------------------------------------------------------

func _box(parent: Node3D, box_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.name = box_name
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _plane(parent: Node3D, plane_name: String, size: Vector2, pos: Vector3, color: Color) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = size
	var mi := MeshInstance3D.new()
	mi.name = plane_name
	mi.mesh = pm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _unshaded(color)
	parent.add_child(mi)
	return mi


func _lit(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


func _unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
