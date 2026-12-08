extends SceneTree
## Turn a Meshy figure into a tiny crowd prop with baked colours (issue #219).
##
## Run from the repo root, headless:
##   godot --headless --path . -s res://tools/godot/bake_crowd_prop.gd -- \
##       --input /abs/fan_low_poly.glb --color-from /abs/fan.glb \
##       --output /abs/crowd_spectator.glb [--max-tris 600] [--height 1.8]
##
## Meshy exports two files for one generation: a textured high-poly mesh and a
## "low poly" remesh with clean topology but no colour texture. The crowd is
## drawn hundreds of times from one MultiMesh, so this tool:
## 1. simplifies the low-poly mesh to at most --max-tris triangles (Godot's
##    built-in meshoptimizer);
## 2. gives every triangle one flat colour, sampled from the high-poly mesh's
##    albedo texture at the nearest high-poly vertices (median of 7 points), so
##    the prop needs no texture at all;
## 3. writes a tint mask in vertex alpha: 1 on light, unsaturated triangles above
##    --tint-min-y of the height (the grey hoodie), 0 elsewhere. The crowd
##    shader recolours masked triangles per instance;
## 4. stands the model on the origin, Y up, facing +Z, scaled to --height metres.
##
## Both inputs must come from the same Meshy generation (same frame). Raw
## downloads stay outside the repo; only the output goes in assets/.

var _args := {
	"input": "",
	"color-from": "",
	"output": "",
	"max-tris": "600",
	"height": "1.8",
	"tint-min-y": "0.4",
	"tint-min-lum": "0.45",
	"tint-max-sat": "0.18",
	"name": "CrowdSpectator",
}

const CELL := 0.02
const SAMPLES: Array[Vector3] = [
	Vector3(1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0),
	Vector3(0.6, 0.2, 0.2), Vector3(0.2, 0.6, 0.2), Vector3(0.2, 0.2, 0.6),
	Vector3(0.45, 0.45, 0.1), Vector3(0.1, 0.45, 0.45), Vector3(0.45, 0.1, 0.45),
]

var _grid := {}
var _src_verts: PackedVector3Array
var _src_uvs: PackedVector2Array
var _albedo: Image


func _init() -> void:
	var argv := OS.get_cmdline_user_args()
	var i := 0
	while i < argv.size():
		var key := argv[i].trim_prefix("--")
		if _args.has(key) and i + 1 < argv.size():
			_args[key] = argv[i + 1]
			i += 1
		i += 1
	if _args.input == "" or _args.output == "" or _args["color-from"] == "":
		push_error("bake_crowd_prop: --input, --color-from and --output are required")
		quit(2)
		return
	quit(_run())


func _load_mesh(path: String) -> ImporterMesh:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK or state.get_meshes().is_empty():
		push_error("bake_crowd_prop: cannot read a mesh from %s" % path)
		return null
	return state.get_meshes()[0].mesh


func _run() -> int:
	var low := _load_mesh(_args.input)
	var high := _load_mesh(_args["color-from"])
	if low == null or high == null:
		return 1
	if not _load_color_source(high):
		return 1

	var arrays: Array = low.get_surface_arrays(0)
	var src_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	print("before: %d tris, %d verts" % [(arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, src_verts.size()])

	# Simplify: the finest LOD that fits under the cap.
	var cap := int(_args["max-tris"])
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	low.generate_lods(25.0, 60.0, [])
	for lod in low.get_surface_lod_count(0):
		var lod_idx := low.get_surface_lod_indices(0, lod)
		print("  lod %d: %d tris" % [lod, lod_idx.size() / 3])
		var fits := lod_idx.size() / 3 <= cap
		if fits and (indices.size() / 3 > cap or lod_idx.size() > indices.size()):
			indices = lod_idx
	if indices.size() / 3 > cap:
		push_error("bake_crowd_prop: simplifier stopped at %d tris, above --max-tris %d" % [indices.size() / 3, cap])
		return 1

	# Stand on the origin, Y up, scaled to --height. Same transform for colour lookup frame.
	var aabb := AABB(src_verts[0], Vector3.ZERO)
	for v in src_verts:
		aabb = aabb.expand(v)
	var scale := float(_args.height) / aabb.size.y
	var offset := Vector3(-aabb.get_center().x, -aabb.position.y, -aabb.get_center().z)
	var src_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]

	# One flat colour per triangle: unshared vertices.
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_c := PackedColorArray()
	var out_i := PackedInt32Array()
	var tint_count := 0
	var tri_count := indices.size() / 3
	var min_y := float(_args["tint-min-y"])
	for t in tri_count:
		var a := src_verts[indices[t * 3]]
		var b := src_verts[indices[t * 3 + 1]]
		var c := src_verts[indices[t * 3 + 2]]
		var col := _face_color(a, b, c)
		var height_frac := ((a + b + c) / 3.0 - aabb.position).y / aabb.size.y
		var mask := 1.0 if height_frac >= min_y and _is_tintable(col) else 0.0
		tint_count += int(mask)
		var lin := col.srgb_to_linear()
		lin.a = mask
		for k in 3:
			var idx := indices[t * 3 + k]
			out_i.append(out_v.size())
			out_v.append((src_verts[idx] + offset) * scale)
			out_n.append(src_normals[idx])
			out_c.append(lin)

	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = out_v
	out[Mesh.ARRAY_NORMAL] = out_n
	out[Mesh.ARRAY_COLOR] = out_c
	out[Mesh.ARRAY_INDEX] = out_i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mesh.surface_set_material(0, mat)
	print("after: %d tris, %d verts, %d tint tris, size %s m" % [tri_count, out_v.size(), tint_count, mesh.get_aabb().size])

	var root := Node3D.new()
	root.name = _args.name
	var mi := MeshInstance3D.new()
	mi.name = _args.name
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	var out_doc := GLTFDocument.new()
	var out_state := GLTFState.new()
	if out_doc.append_from_scene(root, out_state) != OK:
		return 1
	var err := out_doc.write_to_filesystem(out_state, _args.output)
	root.free()
	print("wrote %s (%d)" % [_args.output, err])
	return 0 if err == OK else 1


func _load_color_source(high: ImporterMesh) -> bool:
	var mat := high.get_surface_material(0) as BaseMaterial3D
	if mat == null or mat.albedo_texture == null:
		push_error("bake_crowd_prop: --color-from has no albedo texture")
		return false
	_albedo = mat.albedo_texture.get_image()
	if _albedo.is_compressed():
		_albedo.decompress()
	var arrays: Array = high.get_surface_arrays(0)
	_src_verts = arrays[Mesh.ARRAY_VERTEX]
	_src_uvs = arrays[Mesh.ARRAY_TEX_UV]
	for k in _src_verts.size():
		var key := Vector3i((_src_verts[k] / CELL).floor())
		if _grid.has(key):
			(_grid[key] as PackedInt32Array).append(k)
		else:
			_grid[key] = PackedInt32Array([k])
	print("colour source: %d verts, %dx%d albedo" % [_src_verts.size(), _albedo.get_width(), _albedo.get_height()])
	return true


func _nearest(p: Vector3) -> int:
	var base := Vector3i((p / CELL).floor())
	var best := -1
	var best_d := INF
	for r in 4:
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				for z in range(-r, r + 1):
					if maxi(maxi(absi(x), absi(y)), absi(z)) != r:
						continue
					var cell = _grid.get(base + Vector3i(x, y, z))
					if cell == null:
						continue
					for k in cell:
						var d := p.distance_squared_to(_src_verts[k])
						if d < best_d:
							best_d = d
							best = k
		if best >= 0:
			return best
	return best


func _face_color(a: Vector3, b: Vector3, c: Vector3) -> Color:
	var rs: Array[float] = []
	var gs: Array[float] = []
	var bs: Array[float] = []
	for w in SAMPLES:
		var k := _nearest(a * w.x + b * w.y + c * w.z)
		if k < 0:
			continue
		var uv := _src_uvs[k]
		var px := clampi(int(fposmod(uv.x, 1.0) * _albedo.get_width()), 0, _albedo.get_width() - 1)
		var py := clampi(int(fposmod(uv.y, 1.0) * _albedo.get_height()), 0, _albedo.get_height() - 1)
		var s := _albedo.get_pixel(px, py)
		rs.append(s.r)
		gs.append(s.g)
		bs.append(s.b)
	if rs.is_empty():
		return Color(0.5, 0.5, 0.5)
	rs.sort()
	gs.sort()
	bs.sort()
	var m := rs.size() / 2
	return Color(rs[m], gs[m], bs[m])


func _is_tintable(col: Color) -> bool:
	var mx := maxf(col.r, maxf(col.g, col.b))
	var mn := minf(col.r, minf(col.g, col.b))
	var sat := (mx - mn) / mx if mx > 0.0001 else 0.0
	var lum := 0.299 * col.r + 0.587 * col.g + 0.114 * col.b
	return lum >= float(_args["tint-min-lum"]) and sat <= float(_args["tint-max-sat"])
