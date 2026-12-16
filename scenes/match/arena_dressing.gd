# Vertical Slice arena art pass (issue #166): stands, crowd, wall panels, floodlight
# towers, end-zone and midfield paint, a jumbotron at each end and shipping
# containers stacked behind the side stands (issue #220), all built
# procedurally from an ArenaData resource around the blockout field
# (docs/gdd/04-field-walls-and-physics.md, art/bible.md).
#
# Visual only. Nothing here has a collision shape, a body or a physics layer, and
# nothing is placed inside the walls' inner faces except flat paint quads that sit
# 2 cm off the wall face. Every size derives from ArenaData and the wall height,
# so 7v7 and 11v11 both dress correctly; no yardage is assumed.
#
# Draw-call budget (Compatibility renderer, Steam Deck): one MeshInstance per
# stand tier (shared materials), one MultiMesh for the whole crowd (358-tri fan,
# #219: about 470k tris for 1,304 fans in 7v7, no shadows), a few mural quads
# and one neon trim per brick wall (#799), 4 floodlight tower meshes (one draw
# each, 4,950 triangles, #217) with a flare card each (#799), 2 jumbotrons of 2 meshes (#218), one MultiMesh for every container (#220), and the boardwalk buildings and props
# (#448, ArenaBoardwalk: 10 models, 4 decks and one MultiMesh of string-light bulbs,
# about 44k triangles, no lights). About 90 draw calls and 4 lights.
#
# Every number marked GUESS is a tuning value the GDD does not give, for the game
# designer and Art Director to adjust by eye.
class_name ArenaDressing
extends Node3D

## Gap between the outside of a wall and the first stand tier, in meters. GUESS.
const STAND_GAP_M := 1.0
## Stand tiers, each one deeper and higher than the last. GUESS.
const TIER_COUNT := 5
const TIER_DEPTH_M := 1.4
const TIER_RISE_M := 0.9
## Crowd figure spacing along a tier, in meters. GUESS.
const CROWD_SPACING_M := 1.1
## Cheering fan prop (issue #219): 1.8 m tall with arms up, feet on its origin,
## facing +Z, one flat colour per triangle and a hoodie tint mask in vertex alpha.
const CROWD_MESH_PATH := "res://assets/arenas/crowd_spectator.glb"
const CROWD_SHADER_PATH := "res://assets/arenas/crowd_spectator.gdshader"
## Per-fan random size, yaw (degrees off facing the field) and brightness. GUESS.
const CROWD_SCALE_RANGE := Vector2(0.88, 1.05)
const CROWD_YAW_JITTER_DEG := 20.0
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

## Floodlight towers, one per corner. GUESS.
## The tower model (issue #217): base at its origin, lamps facing -Z, already
## TOWER_HEIGHT_M tall (tools/art/rebake_prop.py + tools/godot/clean_prop.gd).
const TOWER_SCENE: PackedScene = preload("res://assets/arenas/floodlight_tower.glb")
const TOWER_HEIGHT_M := 20.0
## Centre of the model's six-lamp bank, measured from the mesh, and how far in
## front of the tower's centre line the spotlight sits.
const LAMP_BANK_Y_M := 18.4
const LAMP_FRONT_M := 2.2
const TOWER_OUT_M := 3.0
const LIGHT_ANGLE_DEG := 55.0

## Jumbotron model (issue #218): Meshy scoreboard, decimated and re-baked by
## tools/art/bake_prop.py to BOARD_MODEL_WIDTH_M wide, base on Y = 0, front on +Z.
const BOARD_SCENE: PackedScene = preload("res://assets/arenas/jumbotron.glb")
const BOARD_MODEL_WIDTH_M := 14.0
## Widest the board may be, and its share of the arena width. GUESS.
const BOARD_MAX_WIDTH_M := 14.0
const BOARD_WIDTH_FRACTION := 0.6
## The model's blank screen face, measured on the baked model (meters, model
## space). The lit screen quad sits 2 cm in front of it.
const BOARD_SCREEN_CENTER := Vector3(0.02, 8.79, 1.40)
const BOARD_SCREEN_SIZE := Vector2(8.7, 5.1)

# Palette: desaturated environment so team colors pop (art bible section 2).
const STAND_COLOR := Color(0.22, 0.23, 0.26)
const STAND_EDGE_COLOR := Color(0.16, 0.17, 0.19)
const TRIM_COLOR := Color(0.9, 0.62, 0.1)
const CROWD_COLORS: Array[Color] = [
	Color(0.55, 0.3, 0.2), Color(0.25, 0.4, 0.5), Color(0.6, 0.55, 0.45), Color(0.35, 0.35, 0.4),
	Color(0.5, 0.2, 0.25), Color(0.3, 0.45, 0.3), Color(0.7, 0.65, 0.55),
]
const END_ZONE_BORDER_COLOR := Color(0.85, 0.85, 0.85)
const POLE_COLOR := Color(0.3, 0.32, 0.35)

## Shipping containers behind the side stands (issue #220). The mesh is 6 m long
## on X, 2.6 m high, 2.4 m deep, origin at the bottom centre. GUESS values.
const CONTAINER_MESH_PATH := "res://assets/arenas/shipping_container.glb"
const CONTAINER_SIZE := Vector3(6.0, 2.6, 2.4)
## Gap between the back of the stands and the container row, in meters.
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
## Where each crowd fan stands, as built. Kept for tests: a headless MultiMesh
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
	_build_stands()
	_build_crowd()
	_build_wall_panels()
	_build_paint()
	_build_towers()
	_build_jumbotrons()
	_build_containers()
	_build_boardwalk()


## Half the playing area (wall to wall) in X and Z.
func _half() -> Vector2:
	return Vector2(_arena.total_width_m(), _arena.total_length_m()) / 2.0


## Distance from the wall's outer face to the inside of tier `k`.
func _tier_inset(k: int) -> float:
	return STAND_GAP_M + k * TIER_DEPTH_M


## Distance from the play area edge to the very back of the stands.
func stands_extent_m() -> float:
	return _wall_t + _tier_inset(TIER_COUNT)


func stands_height_m() -> float:
	return TIER_COUNT * TIER_RISE_M


# ---- stands ------------------------------------------------------------------

func _build_stands() -> void:
	var stands := Node3D.new()
	stands.name = "Stands"
	add_child(stands)
	var half := _half()
	var mat := _lit(STAND_COLOR)
	for k in TIER_COUNT:
		var inner := _wall_t + _tier_inset(k)
		var top := (k + 1) * TIER_RISE_M
		# Sides run the full length, the ends fill between them, so tops never overlap.
		var side_len := 2.0 * (half.y + inner + TIER_DEPTH_M)
		var end_len := 2.0 * (half.x + inner)
		for sign_x: float in [-1.0, 1.0]:
			_box(stands, "Tier%d_Side%+d" % [k, int(sign_x)], Vector3(TIER_DEPTH_M, top, side_len),
				Vector3(sign_x * (half.x + inner + TIER_DEPTH_M / 2.0), top / 2.0, 0), mat)
		for sign_z: float in [-1.0, 1.0]:
			_box(stands, "Tier%d_End%+d" % [k, int(sign_z)], Vector3(end_len, top, TIER_DEPTH_M),
				Vector3(0, top / 2.0, sign_z * (half.y + inner + TIER_DEPTH_M / 2.0)), mat)


func _build_crowd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = CROWD_SEED
	var half := _half()
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for k in TIER_COUNT:
		var inner := _wall_t + _tier_inset(k)
		var top := (k + 1) * TIER_RISE_M
		var mid := inner + TIER_DEPTH_M / 2.0
		var y := top
		var z_len := 2.0 * (half.y + mid)
		var x_len := 2.0 * (half.x + inner)
		for sign_x: float in [-1.0, 1.0]:
			_crowd_row(rng, transforms, colors, true, sign_x * (half.x + mid), z_len, y)
		for sign_z: float in [-1.0, 1.0]:
			_crowd_row(rng, transforms, colors, false, sign_z * (half.y + mid), x_len - 2.0 * TIER_DEPTH_M, y)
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


## The spectator mesh from the prop .glb (one surface, no textures).
static func crowd_mesh() -> Mesh:
	var scene := (load(CROWD_MESH_PATH) as PackedScene).instantiate()
	var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mesh := mi.mesh
	scene.free()
	return mesh


## One row of crowd along a line. `along_z` rows run along Z at x = `fixed`;
## otherwise they run along X at z = `fixed`.
func _crowd_row(rng: RandomNumberGenerator, transforms: Array[Transform3D], colors: Array[Color],
		along_z: bool, fixed: float, length: float, y: float) -> void:
	var count := int(length / CROWD_SPACING_M)
	for i in count:
		var along := -length / 2.0 + (i + 0.5) * CROWD_SPACING_M + rng.randf_range(-0.15, 0.15)
		var size := rng.randf_range(CROWD_SCALE_RANGE.x, CROWD_SCALE_RANGE.y)
		var pos := Vector3(fixed, y, along) if along_z else Vector3(along, y, fixed)
		# Face the field: the mesh looks down +Z, so point +Z back toward the middle.
		var facing := Vector3(-signf(fixed), 0, 0) if along_z else Vector3(0, 0, -signf(fixed))
		var yaw := deg_to_rad(rng.randf_range(-CROWD_YAW_JITTER_DEG, CROWD_YAW_JITTER_DEG))
		var basis := Basis.looking_at(facing, Vector3.UP, true).rotated(Vector3.UP, yaw).scaled(Vector3.ONE * size)
		transforms.append(Transform3D(basis, pos))
		colors.append(CROWD_COLORS[rng.randi() % CROWD_COLORS.size()])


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


# ---- floodlight towers -------------------------------------------------------

func _build_towers() -> void:
	var half := _half()
	var out := stands_extent_m() + TOWER_OUT_M
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var tower := Node3D.new()
			tower.name = "Tower_%+d%+d" % [int(sx), int(sz)]
			tower.position = Vector3(sx * (half.x + out), 0, sz * (half.y + out))
			add_child(tower)
			var model := TOWER_SCENE.instantiate() as Node3D
			model.name = "Model"
			tower.add_child(model)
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



func _flare_material() -> ShaderMaterial:
	if _flare_mat == null:
		_flare_mat = WallLook.flare_material(_look)
	return _flare_mat


# ---- jumbotrons --------------------------------------------------------------

func _build_jumbotrons() -> void:
	var half := _half()
	var width := minf(BOARD_MAX_WIDTH_M, half.x * 2.0 * BOARD_WIDTH_FRACTION)
	var s := width / BOARD_MODEL_WIDTH_M
	# The board's girders stand on the top (back) stand tier, centred on it.
	var back := half.y + stands_extent_m() - TIER_DEPTH_M / 2.0
	var screen_tex := _board_texture()
	for sign_z: float in [-1.0, 1.0]:
		var board := Node3D.new()
		board.name = "Jumbotron_%s" % ("Home" if sign_z < 0.0 else "Away")
		board.position = Vector3(0, stands_height_m(), sign_z * back)
		board.scale = Vector3.ONE * s
		# The model's front faces +Z; turn the far-end board around so it faces the field.
		if sign_z > 0.0:
			board.rotation.y = PI
		add_child(board)
		var model: Node3D = BOARD_SCENE.instantiate()
		model.name = "Model"
		board.add_child(model)
		var quad := QuadMesh.new()
		quad.size = BOARD_SCREEN_SIZE
		var screen := MeshInstance3D.new()
		screen.name = "Screen"
		screen.mesh = quad
		screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = screen_tex
		screen.material_override = m
		screen.position = BOARD_SCREEN_CENTER
		board.add_child(screen)


## Placeholder screen art: horizontal color bars from a gradient, so the board
## reads as a lit screen without any text. Live score or replays are future work.
func _board_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.05, 0.1, 0.25), Color(0.1, 0.45, 0.6), Color(0.9, 0.5, 0.1), Color(0.05, 0.1, 0.25)])
	g.offsets = PackedFloat32Array([0.0, 0.4, 0.75, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(1, 1)
	t.width = 64
	t.height = 32
	return t


# ---- boardwalk buildings and props -----------------------------------------

## The warehouse, arcade, hot dog stand, ticket booth and cabinet behind the end
## stands (issue #448), built by ArenaBoardwalk.
func _build_boardwalk() -> void:
	var width := minf(BOARD_MAX_WIDTH_M, _half().x * 2.0 * BOARD_WIDTH_FRACTION)
	add_child(ArenaBoardwalk.create(_half(), stands_extent_m(), width, stands_height_m()))


# ---- shipping containers ----------------------------------------------------

## Rows of containers behind both side stands, some stacked two high. One
## MultiMesh, so the whole set is a single draw call. Visual only.
func _build_containers() -> void:
	var mesh := _container_mesh()
	if mesh == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = CONTAINER_SEED
	var half := _half()
	# Long axis runs along Z (parallel to the side walls), so the 2.4 m depth faces out.
	var x := half.x + stands_extent_m() + CONTAINER_GAP_M + CONTAINER_SIZE.z / 2.0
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
