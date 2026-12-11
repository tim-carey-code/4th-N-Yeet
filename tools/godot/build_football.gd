extends SceneTree
## Generates the pro pebbled-leather "4th & Yeet" game football (issue #410).
##
## Run headless from the repo root:
##   godot --headless --path . -s res://tools/godot/build_football.gd -- \
##       --shield /abs/shield.jpg --output /abs/assets/props/football.glb
##
## Builds a single MeshInstance3D ("Football") with two surfaces:
##   0: Prolate pebbled red-brown leather body with 4 recessed panel seams and
##      the 4th & Yeet shield crest stamped on both upper panels.
##   1: Raised 3D white spine lace + 8 arched cross-laces tucking into eyelets.
## Exact regulation bounds: 0.28 m along Z, ~0.172 m X/Y, centered at origin,
## ~6,500 triangles (well under ball_mesh_test.gd's 10,000-triangle budget).

const HALF_LEN := 0.14
const MAX_RADIUS := 0.086
const PROFILE_EXP := 0.78
const RINGS := 44
const SEGS := 64
const TEX_SIZE := 1024

var _args := {
	"shield": "res://art/prompts/props/fourth_and_yeet_shield.jpg",
	"output": "res://assets/props/football.glb",
	"tex-dir": "res://assets/props",
	"preview": "",
}


func _init() -> void:
	var argv := OS.get_cmdline_user_args()
	var i := 0
	while i < argv.size():
		var key := argv[i].trim_prefix("--")
		if _args.has(key) and i + 1 < argv.size():
			_args[key] = argv[i + 1]
			i += 1
		i += 1
	quit(_run())


func _run() -> int:
	print("build_football: generating 1024x1024 pebbled leather PBR textures...")
	var shield_img := _load_shield_with_alpha(_args.shield)
	var maps := _build_textures(shield_img)
	var albedo_img: Image = maps["albedo"]
	var normal_img: Image = maps["normal"]
	var orm_img: Image = maps["orm"]

	var tex_dir := ProjectSettings.globalize_path(_args["tex-dir"])
	albedo_img.save_png(tex_dir.path_join("football__albedo.png"))
	normal_img.save_png(tex_dir.path_join("football__normal.png"))
	orm_img.save_png(tex_dir.path_join("football__orm.png"))
	print("build_football: saved football__albedo/normal/orm.png")

	var leather_mat := StandardMaterial3D.new()
	leather_mat.albedo_color = Color.WHITE
	leather_mat.albedo_texture = ImageTexture.create_from_image(albedo_img)
	leather_mat.normal_enabled = true
	leather_mat.normal_texture = ImageTexture.create_from_image(normal_img)
	leather_mat.normal_scale = 1.15
	var orm_tex := ImageTexture.create_from_image(orm_img)
	leather_mat.ao_enabled = true
	leather_mat.ao_texture = orm_tex
	leather_mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	leather_mat.roughness = 1.0
	leather_mat.roughness_texture = orm_tex
	leather_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	leather_mat.metallic = 0.0
	leather_mat.cull_mode = BaseMaterial3D.CULL_BACK

	var lace_mat := StandardMaterial3D.new()
	lace_mat.albedo_color = Color(0.95, 0.94, 0.91)
	lace_mat.roughness = 0.44
	lace_mat.metallic = 0.0
	lace_mat.cull_mode = BaseMaterial3D.CULL_BACK

	var mesh := ArrayMesh.new()
	_add_body_surface(mesh, leather_mat)
	_add_laces_surface(mesh, lace_mat)

	var total_tris := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
			total_tris += (idx as PackedInt32Array).size() / 3
		else:
			total_tris += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	var aabb := mesh.get_aabb()
	print("build_football: %d tris, aabb size=%s center=%s" % [total_tris, aabb.size, aabb.get_center()])

	var root := Node3D.new()
	root.name = "Football"
	var mi := MeshInstance3D.new()
	mi.name = "Football"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root

	var out_path := ProjectSettings.globalize_path(_args.output)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_scene(root, state) != OK:
		push_error("build_football: GLTFDocument.append_from_scene failed")
		root.free()
		return 1
	var err := doc.write_to_filesystem(state, out_path)
	root.free()
	print("build_football: wrote %s (err=%d)" % [out_path, err])
	return 0 if err == OK else 1


## Exact pro-football surface radius at normalized axial t in [-1, 1] and angle theta in [0, TAU).
static func _surface_radius(t: float, theta: float) -> float:
	var base := MAX_RADIUS * pow(maxf(1.0 - t * t, 0.0), PROFILE_EXP)
	# 4 recessed panel seams at 0, 90, 180, 270 deg.
	var q := fmod(theta + PI * 0.25, PI * 0.5) - PI * 0.25
	var seam_dist := absf(q)
	var pole_fade := clampf((0.92 - absf(t)) / 0.12, 0.0, 1.0)
	var groove := 0.0
	if seam_dist < 0.055:
		var u := 1.0 - seam_dist / 0.055
		groove = 0.0014 * u * u * pole_fade
	return maxf(base - groove, 0.0)


static func _surface_point(t: float, theta: float, extra_r := 0.0) -> Vector3:
	var r := _surface_radius(t, theta) + extra_r
	return Vector3(r * cos(theta), r * sin(theta), t * HALF_LEN)


func _add_body_surface(mesh: ArrayMesh, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	for r_i in RINGS + 1:
		var v := float(r_i) / float(RINGS)
		# Slight cosine bunching near poles keeps the pointed tips smooth.
		var t := -cos(v * PI)
		var v_tex := (t + 1.0) * 0.5
		for s_i in SEGS + 1:
			var u := float(s_i) / float(SEGS)
			var theta := u * TAU
			var pos := _surface_point(t, theta)
			st.set_uv(Vector2(u, v_tex))
			st.add_vertex(pos)
	var stride := SEGS + 1
	for r_i in RINGS:
		for s_i in SEGS:
			var a := r_i * stride + s_i
			var b := a + 1
			var c := a + stride
			var d := c + 1
			if r_i > 0:
				st.add_index(a)
				st.add_index(c)
				st.add_index(b)
			if r_i < RINGS - 1:
				st.add_index(b)
				st.add_index(c)
				st.add_index(d)
	st.generate_normals()
	st.generate_tangents()
	st.commit(mesh)


func _add_laces_surface(mesh: ArrayMesh, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)

	# 1) Center spine lace along +Y seam (theta = PI/2), z in [-0.049, +0.049].
	var spine_pts := PackedVector3Array()
	var spine_ups := PackedVector3Array()
	for i in 13:
		var f := float(i) / 12.0
		var z := lerpf(-0.049, 0.049, f)
		var t := z / HALF_LEN
		var end_tuck := smoothstep(0.0, 0.08, f) * smoothstep(1.0, 0.92, f)
		var lift := lerpf(-0.0005, 0.0022, end_tuck)
		spine_pts.append(_surface_point(t, PI * 0.5, lift))
		spine_ups.append(Vector3.UP)
	_append_tube(st, spine_pts, spine_ups, 0.0028, 0.0015, 6)

	# 2) 8 arched cross-laces over the spine.
	for k in 8:
		var z := -0.04375 + float(k) * 0.0125
		var t := z / HALF_LEN
		var arch_pts := PackedVector3Array()
		var arch_ups := PackedVector3Array()
		var steps := 10
		for i in steps + 1:
			var f := float(i) / float(steps)
			var dtheta := lerpf(-0.22, 0.22, f)
			var theta := PI * 0.5 + dtheta
			var crown := sin(f * PI)
			# Proud over the spine at center, tucking into eyelets at ends.
			var lift := lerpf(-0.0014, 0.0044, pow(crown, 0.72))
			arch_pts.append(_surface_point(t, theta, lift))
			arch_ups.append(Vector3(cos(theta), sin(theta), 0.0).normalized())
		_append_tube(st, arch_pts, arch_ups, 0.0021, 0.0014, 6)

	st.generate_normals()
	st.commit(mesh)


func _append_tube(st: SurfaceTool, pts: PackedVector3Array, ups: PackedVector3Array,
		rx: float, ry: float, sides: int) -> void:
	var n := pts.size()
	var ring_verts: Array[PackedVector3Array] = []
	for i in n:
		var tan_v: Vector3
		if i == 0:
			tan_v = (pts[1] - pts[0]).normalized()
		elif i == n - 1:
			tan_v = (pts[n - 1] - pts[n - 2]).normalized()
		else:
			tan_v = (pts[i + 1] - pts[i - 1]).normalized()
		var up := ups[i]
		var side := tan_v.cross(up).normalized()
		up = side.cross(tan_v).normalized()
		var ring := PackedVector3Array()
		for j in sides:
			var a := float(j) / float(sides) * TAU
			var offset := side * (cos(a) * rx) + up * (sin(a) * ry)
			ring.append(pts[i] + offset)
		ring_verts.append(ring)

	for i in n - 1:
		var r0 := ring_verts[i]
		var r1 := ring_verts[i + 1]
		for j in sides:
			var jn := (j + 1) % sides
			var v00 := r0[j]
			var v01 := r0[jn]
			var v10 := r1[j]
			var v11 := r1[jn]
			st.set_uv(Vector2(float(j) / float(sides), float(i) / float(n - 1)))
			st.add_vertex(v00)
			st.set_uv(Vector2(float(j) / float(sides), float(i + 1) / float(n - 1)))
			st.add_vertex(v10)
			st.set_uv(Vector2(float(jn) / float(sides), float(i) / float(n - 1)))
			st.add_vertex(v01)

			st.set_uv(Vector2(float(jn) / float(sides), float(i) / float(n - 1)))
			st.add_vertex(v01)
			st.set_uv(Vector2(float(j) / float(sides), float(i + 1) / float(n - 1)))
			st.add_vertex(v10)
			st.set_uv(Vector2(float(jn) / float(sides), float(i + 1) / float(n - 1)))
			st.add_vertex(v11)


## Loads the shield JPG/PNG and flood-fills its outer pure-black background to transparent.
func _load_shield_with_alpha(path: String) -> Image:
	if path.begins_with("res://"):
		path = ProjectSettings.globalize_path(path)
	if path == "" or not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	if img.load(path) != OK:
		return null
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var visited := PackedByteArray()
	visited.resize(w * h)
	var queue := PackedInt32Array()
	for x in w:
		queue.append(x)
		queue.append((h - 1) * w + x)
	for y in h:
		queue.append(y * w)
		queue.append(y * w + (w - 1))
	var head := 0
	while head < queue.size():
		var idx := queue[head]
		head += 1
		if visited[idx] != 0:
			continue
		var px := idx % w
		var py := idx / w
		var c := img.get_pixel(px, py)
		var lum := maxf(c.r, maxf(c.g, c.b))
		if lum > 0.14:
			continue
		visited[idx] = 1
		img.set_pixel(px, py, Color(0, 0, 0, 0))
		if px > 0 and visited[idx - 1] == 0:
			queue.append(idx - 1)
		if px + 1 < w and visited[idx + 1] == 0:
			queue.append(idx + 1)
		if py > 0 and visited[idx - w] == 0:
			queue.append(idx - w)
		if py + 1 < h and visited[idx + w] == 0:
			queue.append(idx + w)

	# Crop tightly to non-transparent bounding box.
	var min_x := w
	var min_y := h
	var max_x := 0
	var max_y := 0
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.05:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	if max_x <= min_x or max_y <= min_y:
		return null
	return img.get_region(Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1))


func _build_textures(shield: Image) -> Dictionary:
	var n := TEX_SIZE
	# Cellular Voronoi pebble grid: 216 around circumference x 112 along length -> round pebbles in 3D.
	var gx := 216
	var gy := 112
	var jitter_x := PackedFloat32Array()
	var jitter_y := PackedFloat32Array()
	jitter_x.resize(gx * gy)
	jitter_y.resize(gx * gy)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40410
	for i in gx * gy:
		jitter_x[i] = rng.randf_range(0.18, 0.82)
		jitter_y[i] = rng.randf_range(0.18, 0.82)

	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var albedo := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var orm := Image.create(n, n, false, Image.FORMAT_RGBA8)

	# Rich pro-football reddish-brown leather palette (matching reference photo).
	var col_peak := Color(0.56, 0.17, 0.095)
	var col_mid := Color(0.41, 0.115, 0.062)
	var col_valley := Color(0.20, 0.05, 0.028)
	var col_seam := Color(0.10, 0.025, 0.015)

	# Lace eyelet coordinates in UV (16 holes flanking top seam u=0.25).
	var eyelets: Array[Vector2] = []
	for k in 8:
		var z := -0.04375 + float(k) * 0.0125
		var v_e := (z / HALF_LEN + 1.0) * 0.5
		eyelets.append(Vector2(0.25 - 0.21 / TAU, v_e))
		eyelets.append(Vector2(0.25 + 0.21 / TAU, v_e))

	for py in n:
		var v := (float(py) + 0.5) / float(n)
		var t := v * 2.0 - 1.0
		var fy := v * float(gy)
		var cy := int(floor(fy))
		var pole_fade := clampf((0.93 - absf(t)) / 0.10, 0.0, 1.0)
		for px in n:
			var u := (float(px) + 0.5) / float(n)
			var fx := u * float(gx)
			var cx := int(floor(fx))

			# Nearest & second-nearest Voronoi feature for crisp rounded cowhide pebbles.
			var d1 := 99.0
			var d2 := 99.0
			for oy in range(-1, 2):
				var ny := clampi(cy + oy, 0, gy - 1)
				for ox in range(-1, 2):
					var nx := (cx + ox + gx) % gx
					var idx := ny * gx + nx
					var dx := (float(cx + ox) + jitter_x[idx]) - fx
					var dy := (float(cy + oy) + jitter_y[idx]) - fy
					var d := dx * dx + dy * dy
					if d < d1:
						d2 = d1
						d1 = d
					elif d < d2:
						d2 = d
			var edge := sqrt(d2) - sqrt(d1)
			var pebble := smoothstep(0.03, 0.26, edge)
			# Subtle dome curvature on each pebble top.
			pebble *= clampf(1.08 - sqrt(d1) * 0.35, 0.72, 1.0)

			# 4-panel recessed seams at u = 0, 0.25, 0.50, 0.75.
			var su := absf(fmod(u + 0.125, 0.25) - 0.125)
			var seam_mask := (1.0 - smoothstep(0.0025, 0.0085, su)) * pole_fade

			# Lace eyelets along top seam.
			var eyelet_mask := 0.0
			if absf(u - 0.25) < 0.055 and absf(v - 0.5) < 0.22:
				for e_uv in eyelets:
					var du := (u - e_uv.x) * 2.0
					var dv := v - e_uv.y
					var ed := sqrt(du * du + dv * dv)
					if ed < 0.011:
						eyelet_mask = maxf(eyelet_mask, 1.0 - smoothstep(0.004, 0.011, ed))

			var h_val := pebble * (1.0 - seam_mask * 0.95) * (1.0 - eyelet_mask * 0.9)
			heights[py * n + px] = h_val

			# Leather color: rich pebbled red-brown with slight natural tonal warmth.
			var col := col_valley.lerp(col_mid, smoothstep(0.0, 0.55, pebble))
			col = col.lerp(col_peak, smoothstep(0.55, 1.0, pebble))
			col = col.lerp(col_seam, clampf(seam_mask + eyelet_mask * 0.95, 0.0, 1.0))

			var ao := lerpf(0.66, 1.0, pebble) * (1.0 - seam_mask * 0.45) * (1.0 - eyelet_mask * 0.5)
			var rough := lerpf(0.68, 0.40, pebble)
			rough = lerpf(rough, 0.85, clampf(seam_mask + eyelet_mask, 0.0, 1.0))

			albedo.set_pixel(px, py, col)
			orm.set_pixel(px, py, Color(ao, rough, 0.0, 1.0))

	# Stamp the 4TH & YEET shield crest on BOTH upper panels (+X at u=0.125 and -X at u=0.375),
	# right below the white laces, upright and unmirrored from each viewing side!
	if shield != null:
		_stamp_shield(albedo, orm, heights, shield, 0.125, 0.50, false)
		_stamp_shield(albedo, orm, heights, shield, 0.375, 0.50, true)

	# Build tangent-space normal map from heights via Sobel filter.
	var normal_img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var strength := 2.4
	for py in n:
		var ym := maxi(py - 1, 0)
		var yp := mini(py + 1, n - 1)
		for px in n:
			var xm := (px - 1 + n) % n
			var xp := (px + 1) % n
			var tl := heights[ym * n + xm]
			var tc := heights[ym * n + px]
			var tr := heights[ym * n + xp]
			var ml := heights[py * n + xm]
			var mr := heights[py * n + xp]
			var bl := heights[yp * n + xm]
			var bc := heights[yp * n + px]
			var br := heights[yp * n + xp]
			var dx := (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)
			var dy := (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)
			var nv := Vector3(-dx * strength, -dy * strength, 1.0).normalized()
			normal_img.set_pixel(px, py, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))

	return {"albedo": albedo, "normal": normal_img, "orm": orm}


## Stamps the upright shield onto an upper panel.
## On +X panel (flip_side=false): +theta (higher u) is UP, -z (lower v) is RIGHT.
## On -X panel (flip_side=true): -theta (lower u) is UP, +z (higher v) is RIGHT.
func _stamp_shield(albedo: Image, orm: Image, heights: PackedFloat32Array, shield: Image,
		center_u: float, center_v: float, flip_side: bool) -> void:
	var n := albedo.get_width()
	var sw := shield.get_width()
	var sh := shield.get_height()
	var aspect := float(sw) / float(sh)
	# Shield physical size on the ball: ~4.6 cm tall along circumference (du), proportional along Z (dv).
	# Circumference ~0.54 m -> 0.048 m = 0.089 in u; length 0.28 m -> 0.048*aspect / 0.28 in v.
	var half_du := 0.056
	var half_dv := (half_du * 0.54 * aspect) / 0.28

	var u_min := maxi(int(floor((center_u - half_du) * n)) - 1, 0)
	var u_max := mini(int(ceil((center_u + half_du) * n)) + 1, n - 1)
	var v_min := maxi(int(floor((center_v - half_dv) * n)) - 1, 0)
	var v_max := mini(int(ceil((center_v + half_dv) * n)) + 1, n - 1)

	for py in range(v_min, v_max + 1):
		var v := (float(py) + 0.5) / float(n)
		var nx := ((v - center_v) / half_dv) if flip_side else ((center_v - v) / half_dv)
		if absf(nx) > 1.0:
			continue
		var sx := clampi(int((nx * 0.5 + 0.5) * float(sw - 1)), 0, sw - 1)
		for px in range(u_min, u_max + 1):
			var u := (float(px) + 0.5) / float(n)
			var ny := ((u - center_u) / half_du) if flip_side else ((center_u - u) / half_du)
			if absf(ny) > 1.0:
				continue
			var sy := clampi(int((ny * 0.5 + 0.5) * float(sh - 1)), 0, sh - 1)
			var sc := shield.get_pixel(sx, sy)
			if sc.a < 0.05:
				continue
			var base := albedo.get_pixel(px, py)
			var h := heights[py * n + px]
			# Subtle pebble shading through the printed ink, just like a real stamped pro ball.
			var ink := Color(sc.r, sc.g, sc.b, 1.0) * lerpf(0.84, 1.02, h)
			albedo.set_pixel(px, py, base.lerp(ink, sc.a))
			var o := orm.get_pixel(px, py)
			orm.set_pixel(px, py, Color(o.r, lerpf(o.g, 0.34, sc.a), 0.0, 1.0))
			heights[py * n + px] = lerpf(h, h * 0.6 + 0.35, sc.a * 0.5)
