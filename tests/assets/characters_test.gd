# Checks every character .glb in assets/characters/ against the pipeline targets
# (issue #34): a skeleton with the humanoid bones, and 30k triangles or fewer.
# With no .glb in the folder yet, the suite passes with nothing to check.
class_name CharactersTest
extends GdUnitTestSuite

const CHARACTER_DIR := "res://assets/characters"
const MAX_TRIANGLES := 30000


func _glb_paths() -> Array[String]:
	var paths: Array[String] = []
	for file_name in DirAccess.get_files_at(CHARACTER_DIR):
		# Exported projects list ".glb.remap"; the editor lists the plain name.
		if file_name.ends_with(".glb"):
			paths.append("%s/%s" % [CHARACTER_DIR, file_name])
	return paths


func _count_triangles(node: Node) -> int:
	var total := 0
	if node is MeshInstance3D and node.mesh != null:
		for surface in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(surface)
			var indices = arrays[Mesh.ARRAY_INDEX]
			if indices != null:
				total += indices.size() / 3
			else:
				total += arrays[Mesh.ARRAY_VERTEX].size() / 3
	for child in node.get_children():
		total += _count_triangles(child)
	return total


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func test_characters_stay_in_triangle_budget() -> void:
	for path in _glb_paths():
		var scene: PackedScene = load(path)
		assert_object(scene).override_failure_message("%s did not import" % path).is_not_null()
		var root := scene.instantiate()
		var triangles := _count_triangles(root)
		root.free()
		assert_int(triangles).override_failure_message(
			"%s has %d triangles, budget is %d" % [path, triangles, MAX_TRIANGLES]
		).is_less_equal(MAX_TRIANGLES)


func test_characters_use_humanoid_bone_names() -> void:
	var profile := SkeletonProfileHumanoid.new()
	for path in _glb_paths():
		var scene: PackedScene = load(path)
		if scene == null:
			continue
		var root := scene.instantiate()
		var skeleton := _find_skeleton(root)
		assert_object(skeleton).override_failure_message("%s has no Skeleton3D" % path).is_not_null()
		if skeleton != null:
			for i in profile.bone_size:
				var bone_name: StringName = profile.get_bone_name(i)
				# Only the core body is required; fingers, toes and eyes are optional.
				if bone_name in [&"Hips", &"Spine", &"Chest", &"Head", &"LeftUpperArm", &"RightUpperArm", &"LeftUpperLeg", &"RightUpperLeg", &"LeftFoot", &"RightFoot"]:
					assert_int(skeleton.find_bone(bone_name)).override_failure_message(
						"%s is missing bone %s (set the bone map in the import dock)" % [path, bone_name]
					).is_greater_equal(0)
		root.free()


func test_base_player_has_locomotion_clips() -> void:
	var root: Node = auto_free(load(CHARACTER_DIR + "/base_player.glb").instantiate())
	var player: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	var expected := {
		"Idle_A": Animation.LOOP_LINEAR,
		"Jog": Animation.LOOP_LINEAR,
		"Sprint": Animation.LOOP_LINEAR,
		"Stop": Animation.LOOP_NONE,
		"Turn_Left_90": Animation.LOOP_NONE,
		"Turn_Right_90": Animation.LOOP_NONE,
	}
	for clip: String in expected:
		assert_bool(player.has_animation(clip)).override_failure_message("missing " + clip).is_true()
		if player.has_animation(clip):
			assert_int(player.get_animation(clip).loop_mode).override_failure_message(
				"wrong loop mode on " + clip).is_equal(expected[clip])


# Issue #719 item 1: every finger bone deforms skin, so grips, fists and tucks
# show. tools/art/skin_fingers.py fits the chains to the mesh fingers and
# weights them; a re-rig that loses the finger weights fails here.
const MIN_FINGER_VERTICES := 10


func test_base_player_fingers_are_skinned() -> void:
	var root: Node = auto_free(load(CHARACTER_DIR + "/base_player.glb").instantiate())
	var body: MeshInstance3D = root.find_child("BodyMesh", true, false)
	assert_object(body).override_failure_message("BodyMesh not found").is_not_null()
	if body == null:
		return
	var counts := {}
	for surface in body.mesh.get_surface_count():
		var arrays: Array = body.mesh.surface_get_arrays(surface)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var per_vertex: int = bones.size() / vertices.size()
		for i in bones.size():
			if weights[i] < 0.1:
				continue
			var bind_name := body.skin.get_bind_name(bones[i])
			counts[bind_name] = counts.get(bind_name, 0) + 1
		assert_int(per_vertex).is_greater_equal(4)
	for side in ["Left", "Right"]:
		for finger in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			var joints := ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" \
					else ["Proximal", "Intermediate", "Distal"]
			for joint: String in joints:
				var bone := StringName(side + finger + joint)
				assert_int(counts.get(bone, 0)).override_failure_message(
					"%s deforms %d vertices, want %d or more" % [bone, counts.get(bone, 0), MIN_FINGER_VERTICES]
				).is_greater_equal(MIN_FINGER_VERTICES)
