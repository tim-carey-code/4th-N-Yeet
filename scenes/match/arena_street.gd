# Street dressing around the walls (issue #841): an asphalt apron with a curb,
# a chain-link cage fence, playground and court props, alley brick facades and
# a few lit window faces. It replaces the stadium stands and jumbotrons.
#
# Built by ArenaDressing._build(). Visual only: no collision shapes, no bodies,
# nothing inside the walls' inner faces. Every size derives from the arena half
# extents, so 7v7 and 11v11 both dress correctly.
#
# Cost: all props are merged into one mesh per material. About 20 draws, no lights
# (the four light masts are built by ArenaDressing so #799 can tune them).
#
# Every number marked GUESS is a tuning value for the Art Director to adjust by eye.
class_name ArenaStreet
extends Node3D

const FENCE_SHADER := preload("res://assets/arenas/street/chain_fence.gdshader")
const BRICK_SHADER := preload("res://assets/arenas/street/alley_brick.gdshader")

## Curb band hugging the walls, then the cage fence beyond it. Meters from the
## wall's outer face. GUESS.
const CURB_WIDTH_M := 1.2
const CURB_HEIGHT_M := 0.14
const FENCE_OFFSET_M := 4.2
const FENCE_HEIGHT_M := 5.5
const FENCE_POST_PITCH_M := 3.0
const POST_RADIUS_M := 0.07
## Alley facades stand this far behind the apron's outer edge. GUESS.
const FACADE_GAP_M := 6.0
const FACADE_HEIGHT_M := 13.0
const FACADE_THICKNESS_M := 1.0
## Basketball hoop dimensions (regulation rim height). GUESS for the rest.
const RIM_HEIGHT_M := 3.05
const POLE_COLOR := Color(0.28, 0.3, 0.33)
const ASPHALT_COLOR := Color(0.085, 0.088, 0.1)
const CURB_COLOR := Color(0.42, 0.41, 0.4)
const CURB_PAINT_COLOR := Color(0.85, 0.7, 0.12)
const PLAY_COLORS: Array[Color] = [Color(0.85, 0.2, 0.15), Color(0.15, 0.45, 0.85), Color(0.95, 0.75, 0.1)]
const RUBBER_COLOR := Color(0.07, 0.07, 0.08)
const FIRE_COLOR := Color(1.0, 0.45, 0.08)
const FIRE_ENERGY := 3.0

## Where the street props went, for tests: name -> world position.
var props: Dictionary = {}

var _half: Vector2
var _wall_t: float
var _apron: float
var _gate_w: float
var _mats: Dictionary = {}
## Material -> [[mesh, transform], ...] waiting to be merged by _flush().
var _bake: Dictionary = {}


## `half` is half the playing area (X, Z), `wall_t` the wall thickness, `apron_m`
## the distance from the play area's edge to the back of the apron, `gate_w` the
## width of the opening left in the middle of each end for the hoop.
static func create(half: Vector2, wall_t: float, apron_m: float, gate_w: float) -> ArenaStreet:
	var s := ArenaStreet.new()
	s.name = "Street"
	s._half = half
	s._wall_t = wall_t
	s._apron = apron_m
	s._gate_w = gate_w
	s._build()
	return s


func _build() -> void:
	_build_ground()
	_build_fence()
	_build_facades()
	_build_hoops()
	_build_corner_props()
	_build_side_props()
	_flush()


# ---- ground -----------------------------------------------------------------

func _build_ground() -> void:
	var root := _group("Ground")
	var reach := _apron + 40.0
	var plane := PlaneMesh.new()
	plane.size = Vector2((_half.x + reach) * 2.0, (_half.y + reach) * 2.0)
	var mi := MeshInstance3D.new()
	mi.name = "Asphalt"
	mi.mesh = plane
	mi.position.y = -0.03
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _mat(ASPHALT_COLOR, 0.95)
	root.add_child(mi)
	# Curb ring: four slabs around the walls, with a faded yellow edge.
	var w := _wall_t
	var c := CURB_WIDTH_M
	var ring_x := _half.x + w + c / 2.0
	var ring_z := _half.y + w + c / 2.0
	var len_z := (_half.y + w + c) * 2.0
	var len_x := (_half.x + w) * 2.0
	for sx: float in [-1.0, 1.0]:
		_box(root, "CurbSide%+d" % int(sx), Vector3(c, CURB_HEIGHT_M, len_z),
			Vector3(sx * ring_x, CURB_HEIGHT_M / 2.0, 0), _mat(CURB_COLOR, 0.9))
		_box(root, "CurbPaintSide%+d" % int(sx), Vector3(0.1, 0.01, len_z),
			Vector3(sx * (ring_x + c / 2.0 - 0.05), CURB_HEIGHT_M + 0.005, 0), _unshaded(CURB_PAINT_COLOR))
	for sz: float in [-1.0, 1.0]:
		_box(root, "CurbEnd%+d" % int(sz), Vector3(len_x, CURB_HEIGHT_M, c),
			Vector3(0, CURB_HEIGHT_M / 2.0, sz * ring_z), _mat(CURB_COLOR, 0.9))
		_box(root, "CurbPaintEnd%+d" % int(sz), Vector3(len_x, 0.01, 0.1),
			Vector3(0, CURB_HEIGHT_M + 0.005, sz * (ring_z + c / 2.0 - 0.05)), _unshaded(CURB_PAINT_COLOR))


# ---- cage fence -------------------------------------------------------------

func _build_fence() -> void:
	var root := _group("CageFence")
	var fx := _half.x + _wall_t + FENCE_OFFSET_M
	var fz := _half.y + _wall_t + FENCE_OFFSET_M
	var posts: Array[Transform3D] = []
	# Sides run the full length, the ends fill between them.
	for sx: float in [-1.0, 1.0]:
		_fence_span(root, "Side%+d" % int(sx), Vector3(sx * fx, 0, -fz), Vector3(sx * fx, 0, fz), Vector3(0, 0, 1), posts)
	for sz: float in [-1.0, 1.0]:
		_fence_span(root, "End%+d" % int(sz), Vector3(-fx, 0, sz * fz), Vector3(fx, 0, sz * fz), Vector3(1, 0, 0), posts)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var post := CylinderMesh.new()
	post.top_radius = POST_RADIUS_M
	post.bottom_radius = POST_RADIUS_M
	post.height = FENCE_HEIGHT_M
	post.radial_segments = 6
	post.rings = 1
	mm.mesh = post
	mm.instance_count = posts.size()
	for i in posts.size():
		mm.set_instance_transform(i, posts[i])
	var node := MultiMeshInstance3D.new()
	node.name = "Posts"
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = _mat(POLE_COLOR, 0.6)
	root.add_child(node)


func _fence_span(root: Node3D, span_name: String, from: Vector3, to: Vector3, along: Vector3,
		posts: Array[Transform3D]) -> void:
	var length := from.distance_to(to)
	var mid := (from + to) / 2.0
	# Lattice quad, plus a top rail.
	var quad := QuadMesh.new()
	quad.size = Vector2(length, FENCE_HEIGHT_M)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh_" + span_name
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = FENCE_SHADER
	m.set_shader_parameter("along", along)
	mi.material_override = m
	# QuadMesh faces +Z: turn it so its width follows `along`.
	var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP).normalized())
	mi.transform = Transform3D(basis, mid + Vector3(0, FENCE_HEIGHT_M / 2.0, 0))
	root.add_child(mi)
	var rail := Vector3(length, 0.1, 0.1) if absf(along.x) > 0.5 else Vector3(0.1, 0.1, length)
	_box(root, "Rail_" + span_name, rail, mid + Vector3(0, FENCE_HEIGHT_M, 0), _mat(POLE_COLOR, 0.6))
	var count := maxi(2, int(length / FENCE_POST_PITCH_M) + 1)
	for i in count:
		var t := float(i) / float(count - 1)
		posts.append(Transform3D(Basis.IDENTITY, from.lerp(to, t) + Vector3(0, FENCE_HEIGHT_M / 2.0, 0)))


# ---- alley facades ----------------------------------------------------------

func _build_facades() -> void:
	var root := _group("Facades")
	var off := _apron + FACADE_GAP_M + FACADE_THICKNESS_M / 2.0
	var len_z := (_half.y + _apron) * 2.0 + 2.0 * FACADE_GAP_M
	for sx: float in [-1.0, 1.0]:
		_box(root, "FacadeSide%+d" % int(sx), Vector3(FACADE_THICKNESS_M, FACADE_HEIGHT_M, len_z),
			Vector3(sx * (_half.x + off), FACADE_HEIGHT_M / 2.0, 0), _brick(Vector3(0, 0, 1)))
		props["FacadeSide%+d" % int(sx)] = Vector3(sx * (_half.x + off), 0, 0)


func _brick(along: Vector3) -> ShaderMaterial:
	var key := "brick%s" % along
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = BRICK_SHADER
		m.set_shader_parameter("along", along)
		_mats[key] = m
	return _mats[key]


# ---- court and playground props ---------------------------------------------

## A basketball hoop in the gate at the middle of each end, facing the field.
func _build_hoops() -> void:
	var root := _group("Hoops")
	for sz: float in [-1.0, 1.0]:
		var hoop := Node3D.new()
		hoop.name = "Hoop%+d" % int(sz)
		var z := sz * (_half.y + _wall_t + FENCE_OFFSET_M + 1.3)
		hoop.position = Vector3(0, 0, z)
		# Hoop local -Z faces the field: yaw so it points at the center.
		hoop.rotation.y = 0.0 if sz > 0.0 else PI
		root.add_child(hoop)
		_cyl(hoop, "Pole", 0.09, 0.09, 4.3, Vector3(0, 2.15, 0), _mat(POLE_COLOR, 0.6))
		_box(hoop, "Arm", Vector3(0.1, 0.1, 1.2), Vector3(0, 4.2, -0.6), _mat(POLE_COLOR, 0.6))
		_box(hoop, "Backboard", Vector3(1.8, 1.05, 0.06), Vector3(0, RIM_HEIGHT_M + 0.35, -1.18), _mat(Color(0.8, 0.82, 0.85), 0.4))
		_box(hoop, "BoardPaint", Vector3(0.6, 0.45, 0.07), Vector3(0, RIM_HEIGHT_M + 0.2, -1.18), _unshaded(PLAY_COLORS[0]))
		var rim := TorusMesh.new()
		rim.inner_radius = 0.22
		rim.outer_radius = 0.25
		rim.rings = 12
		rim.ring_segments = 6
		_bake_part(hoop, rim, Transform3D(Basis.IDENTITY, Vector3(0, RIM_HEIGHT_M, -1.42)), _unshaded(Color(1.0, 0.4, 0.1)))
		props[hoop.name] = hoop.position


## Swing sets and monkey bars in the four corners, inside the fence.
func _build_corner_props() -> void:
	var root := _group("Playground")
	var cx := _half.x + _wall_t + FENCE_OFFSET_M / 2.0 + 0.6
	var cz := _half.y + _wall_t + FENCE_OFFSET_M / 2.0 + 0.6
	var i := 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var holder := Node3D.new()
			holder.position = Vector3(sx * cx, 0, sz * cz)
			# Corners alternate: swings face the sideline, bars run along it.
			holder.rotation.y = 0.0 if (i % 2 == 0) else PI / 2.0
			if i % 2 == 0:
				holder.name = "Swings%d" % i
				_swings(holder)
			else:
				holder.name = "MonkeyBars%d" % i
				_monkey_bars(holder)
			root.add_child(holder)
			props[holder.name] = holder.position
			i += 1


func _swings(parent: Node3D) -> void:
	var mat := _mat(PLAY_COLORS[1], 0.6)
	for sx: float in [-1.4, 1.4]:
		for sz: float in [-0.7, 0.7]:
			_cyl(parent, "Leg", 0.05, 0.05, 2.6, Vector3(sx, 1.3, sz), mat, Vector3(0, 0, -signf(sx) * 0.12))
	_cyl(parent, "Beam", 0.05, 0.05, 3.2, Vector3(0, 2.55, 0), mat, Vector3(0, 0, PI / 2.0))
	for sx: float in [-0.6, 0.6]:
		_box(parent, "Seat", Vector3(0.4, 0.04, 0.18), Vector3(sx, 0.55, 0), _mat(RUBBER_COLOR, 0.9))
		for ch: float in [-0.18, 0.18]:
			_cyl(parent, "Chain", 0.008, 0.008, 2.0, Vector3(sx + ch, 1.55, 0), _mat(Color(0.5, 0.5, 0.52), 0.4))


func _monkey_bars(parent: Node3D) -> void:
	var mat := _mat(PLAY_COLORS[0], 0.6)
	for sx: float in [-1.6, 1.6]:
		for sz: float in [-0.5, 0.5]:
			_cyl(parent, "Leg", 0.05, 0.05, 2.2, Vector3(sx, 1.1, sz), mat)
	for k in 5:
		_cyl(parent, "Rung", 0.025, 0.025, 1.0, Vector3(-1.2 + k * 0.6, 2.2, 0), mat, Vector3(PI / 2.0, 0, 0))
	for sz: float in [-0.5, 0.5]:
		_cyl(parent, "Rail", 0.04, 0.04, 3.2, Vector3(0, 2.2, sz), mat, Vector3(0, 0, PI / 2.0))


## Tires, a bench, a dumpster and a burning barrel along the sidelines.
func _build_side_props() -> void:
	var root := _group("SideProps")
	var x := _half.x + _wall_t + CURB_WIDTH_M + 0.9
	var tire := TorusMesh.new()
	tire.inner_radius = 0.18
	tire.outer_radius = 0.45
	tire.rings = 12
	tire.ring_segments = 8
	var tire_mat := _mat(RUBBER_COLOR, 0.95)
	for sx: float in [-1.0, 1.0]:
		# Tire stack, bench and barrel on the home side; dumpster on the away side.
		var z0 := sx * _half.y * 0.45
		for k in 3:
			_bake_part(root, tire, Transform3D(Basis.IDENTITY, Vector3(sx * x, 0.18 + k * 0.36, z0)), tire_mat)
		props["Tires%+d" % int(sx)] = Vector3(sx * x, 0, z0)
		var bench := Node3D.new()
		bench.name = "Bench%+d" % int(sx)
		bench.position = Vector3(sx * x, 0, -z0)
		root.add_child(bench)
		_box(bench, "Seat", Vector3(0.45, 0.08, 1.8), Vector3(0, 0.45, 0), _mat(Color(0.36, 0.22, 0.12), 0.9))
		_box(bench, "Back", Vector3(0.08, 0.5, 1.8), Vector3(sx * 0.2, 0.75, 0), _mat(Color(0.36, 0.22, 0.12), 0.9))
		for lz: float in [-0.8, 0.8]:
			_box(bench, "Leg", Vector3(0.4, 0.45, 0.06), Vector3(0, 0.22, lz), _mat(POLE_COLOR, 0.6))
		props[bench.name] = bench.position
		var mid := Vector3(sx * (_half.x + _wall_t + FENCE_OFFSET_M + 1.6), 0, sx * _half.y * 0.15)
		if sx < 0.0:
			_box(root, "Dumpster", Vector3(1.6, 1.3, 2.6), mid + Vector3(0, 0.65, 0), _mat(Color(0.12, 0.3, 0.2), 0.8))
			props["Dumpster"] = mid
		else:
			_cyl(root, "FireBarrel", 0.3, 0.3, 0.9, mid + Vector3(0, 0.45, 0), _mat(Color(0.3, 0.14, 0.1), 0.8))
			var fire := _unshaded(FIRE_COLOR)
			fire.albedo_color = FIRE_COLOR * FIRE_ENERGY
			_cyl(root, "Fire", 0.26, 0.2, 0.2, mid + Vector3(0, 0.95, 0), fire)
			props["FireBarrel"] = mid


# ---- helpers ----------------------------------------------------------------

func _group(group_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	add_child(n)
	return n


## Adds a box under `parent`. Nothing is a node of its own: the geometry is baked
## into one mesh per material by _flush() to keep the draw-call count down.
func _box(parent: Node3D, box_name: String, size: Vector3, pos: Vector3, mat: Material,
		rot: Vector3 = Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_bake_part(parent, bm, Transform3D(Basis.from_euler(rot), pos), mat)


func _cyl(parent: Node3D, cyl_name: String, top: float, bottom: float, height: float, pos: Vector3,
		mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	_bake_part(parent, cm, Transform3D(Basis.from_euler(rot), pos), mat)


## Remembers `mesh` at `local` (relative to `parent`, which is at most one level
## below the Street) to be merged with every other part that shares `mat`.
func _bake_part(parent: Node3D, mesh: Mesh, local: Transform3D, mat: Material) -> void:
	var xf := parent.transform * local
	if not _bake.has(mat):
		_bake[mat] = []
	(_bake[mat] as Array).append([mesh, xf])


## Merges all baked parts into one MeshInstance3D per material.
func _flush() -> void:
	var root := _group("Props")
	var i := 0
	for mat: Material in _bake:
		var st := SurfaceTool.new()
		for part: Array in _bake[mat]:
			st.append_from(part[0], 0, part[1])
		var mi := MeshInstance3D.new()
		mi.name = "Merged%d" % i
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		i += 1
	_bake.clear()


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var key := "%s%s" % [color, roughness]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		_mats[key] = m
	return _mats[key]


func _unshaded(color: Color) -> StandardMaterial3D:
	var key := "u%s" % color
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m
	return _mats[key]
