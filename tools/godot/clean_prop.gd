extends SceneTree
## Shrink a raw AI-generated prop (.glb) into a game-ready one (issue #214).
##
## Run from the repo root, headless:
##   godot --headless --path . -s res://tools/godot/clean_prop.gd -- \
##       --input /abs/raw.glb --output /abs/clean.glb \
##       [--target-tris 7800] [--length 0.28] [--texture-size 1024] \
##       [--orient flight|upright] [--yaw-deg 0] [--name Football]
##
## What it does: loads the first mesh of the file, simplifies it with Godot's
## built-in LOD generator (meshoptimizer, keeps UV seams), turns the longest axis
## onto -Z (the ball's flight axis in Godot), scales that axis to --length metres,
## centres the model on its origin, shrinks every texture to --texture-size and
## writes a .glb with one single-sided material.
##
## --orient upright (issue #217) is for props that stand on the ground, like the
## floodlight tower: the model keeps +Y up, is turned --yaw-deg degrees about Y,
## its height is scaled to --length metres and its origin sits at the centre of
## its base (y = 0). Raw downloads stay outside the
## repo; only the output goes in assets/.
##
## Meshy textures are cut into many small UV islands. Below about 7.8k
## triangles on the football, the simplifier drags lace and stripe pixels onto
## the leather (speckles), so check a close-up after changing --target-tris.

var _args := {
	"input": "",
	"output": "",
	"target-tris": "7800",
	"length": "0.28",
	"texture-size": "1024",
	"orient": "flight",
	"yaw-deg": "0",
	"name": "Football",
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
	if _args.input == "" or _args.output == "":
		push_error("clean_prop: --input and --output are required")
		quit(2)
		return
	quit(_run())


func _run() -> int:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(_args.input, state) != OK:
		push_error("clean_prop: cannot read %s" % _args.input)
		return 1
	var gmeshes := state.get_meshes()
	if gmeshes.is_empty():
		push_error("clean_prop: no mesh in file")
		return 1
	var src: ImporterMesh = gmeshes[0].mesh
	var arrays: Array = src.get_surface_arrays(0)
	var src_mat: Material = src.get_surface_material(0)
	var src_tris: int = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("before: %d tris, %d verts" % [src_tris, (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()])

	# Simplify. generate_lods makes a chain of index buffers; pick the coarsest
	# one that still has at least the target triangle count.
	var target := int(_args["target-tris"])
	src.generate_lods(25.0, 60.0, [])
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for lod in src.get_surface_lod_count(0):
		var lod_idx := src.get_surface_lod_indices(0, lod)
		print("  lod %d: %d tris" % [lod, lod_idx.size() / 3])
		if lod_idx.size() / 3 >= target:
			indices = lod_idx
	arrays = _compact(arrays, indices)

	# Orient and scale.
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var aabb := AABB(verts[0], Vector3.ZERO)
	for v in verts:
		aabb = aabb.expand(v)
	var basis := Basis.IDENTITY
	var xf: Transform3D
	if _args.orient == "upright":
		# Keep +Y up, scale the height to --length, origin at the base centre.
		basis = Basis(Vector3.UP, deg_to_rad(float(_args["yaw-deg"])))
		var up_scale := float(_args.length) / aabb.size.y
		var base := Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
		xf = Transform3D(basis.scaled(Vector3.ONE * up_scale), Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, -base)
	else:
		# Longest axis onto -Z, scaled to --length, centred.
		var long_axis := aabb.get_longest_axis_index()
		if long_axis == Vector3.AXIS_X:
			basis = Basis(Vector3.UP, PI / 2.0)  # X -> -Z
		elif long_axis == Vector3.AXIS_Y:
			basis = Basis(Vector3.RIGHT, -PI / 2.0)  # Y -> -Z
		var scale := float(_args.length) / aabb.get_longest_axis_size()
		xf = Transform3D(basis.scaled(Vector3.ONE * scale), Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, -aabb.get_center())
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for k in verts.size():
		verts[k] = xf * verts[k]
		normals[k] = (basis * normals[k]).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	# Tangents are rebuilt by the importer from normals + UVs.
	arrays[Mesh.ARRAY_TANGENT] = null

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _shrink_material(src_mat))
	var out_aabb := mesh.get_aabb()
	print("after: %d tris, %d verts, size %s m" % [
		(arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, verts.size(), out_aabb.size])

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


## Keep only the vertices that the simplified index buffer uses.
func _compact(arrays: Array, indices: PackedInt32Array) -> Array:
	var remap := {}
	var new_idx := PackedInt32Array()
	new_idx.resize(indices.size())
	var order := PackedInt32Array()
	for k in indices.size():
		var old := indices[k]
		if not remap.has(old):
			remap[old] = order.size()
			order.append(old)
		new_idx[k] = remap[old]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		var src = arrays[slot]
		if src == null:
			continue
		var dst = src.duplicate()
		dst.resize(order.size())
		for k in order.size():
			dst[k] = src[order[k]]
		out[slot] = dst
	out[Mesh.ARRAY_INDEX] = new_idx
	return out


func _shrink_material(src: Material) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var size := int(_args["texture-size"])
	if src is BaseMaterial3D:
		var b := src as BaseMaterial3D
		mat.albedo_color = b.albedo_color
		mat.metallic = b.metallic
		mat.roughness = b.roughness
		mat.albedo_texture = _shrink(b.albedo_texture, size)
		mat.metallic_texture = _shrink(b.metallic_texture, size)
		mat.metallic_texture_channel = b.metallic_texture_channel
		mat.roughness_texture = mat.metallic_texture
		mat.roughness_texture_channel = b.roughness_texture_channel
		if b.normal_enabled:
			mat.normal_enabled = true
			mat.normal_texture = _shrink(b.normal_texture, size)
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat


func _shrink(tex: Texture2D, size: int) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	if img.get_width() > size:
		img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	img.clear_mipmaps()
	return ImageTexture.create_from_image(img)
