# Ball clearance for every body type (#890): the "lean" body shape slims the forearms, chest
# and belly, so a slimmer body must not leave the carried ball hanging off the arm in the
# carry clips. Skins the body on the CPU at each body type's lean, seats the ball on the
# carry palm the way MotionQA does, and measures the gap from the ball to the nearest skin
# that is not the hand (the hands keep their size, so they always touch the ball).
extends GdUnitTestSuite

const MODEL := preload("res://assets/characters/base_player.glb")
const QA_TUNING := preload("res://data/players/motion_qa_tuning.tres")
const LOOK_TUNING := preload("res://data/players/player_look_tuning.tres")
## The carry clips a ball carrier spends most of a run in.
const CLIPS := ["carrier_idle", "carrier_jog", "carrier_sprint"]
## Most the ball may sit off the skin (m) at any body type, averaged over the hold window.
const MAX_MEAN_GAP_M := 0.012
## Most it may sit off the skin on any sampled frame (m).
const MAX_GAP_M := 0.015
const FRAME_STEP := 4

var _rest: PackedVector3Array
var _lean: PackedVector3Array
var _bones: PackedInt32Array
var _weights: PackedFloat32Array
var _per := 4
var _bind_bone: Array[int] = []
var _rest_inverse: Array[Transform3D] = []
var _bind_name: Array[StringName] = []
var _skeleton: Skeleton3D


func before() -> void:
	var model: Node = auto_free(MODEL.instantiate())
	add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var body := model.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D
	var mesh := body.mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	_rest = arrays[Mesh.ARRAY_VERTEX]
	var index := -1
	for i in mesh.get_blend_shape_count():
		if mesh.get_blend_shape_name(i) == PlayerLook.LEAN_SHAPE:
			index = i
	# Godot keeps blend shapes as whole positions, not offsets.
	_lean = mesh.surface_get_blend_shape_arrays(0)[index][Mesh.ARRAY_VERTEX]
	_bones = arrays[Mesh.ARRAY_BONES]
	_weights = arrays[Mesh.ARRAY_WEIGHTS]
	_per = _bones.size() / _rest.size()
	var to_root := Transform3D.IDENTITY
	var node: Node = _skeleton
	while node != model and node is Node3D:
		to_root = (node as Node3D).transform * to_root
		node = node.get_parent()
	for b in body.skin.get_bind_count():
		var bone_name := body.skin.get_bind_name(b)
		var bone := _skeleton.find_bone(bone_name)
		_bind_name.append(bone_name)
		_bind_bone.append(bone)
		_rest_inverse.append((to_root * _skeleton.get_bone_global_rest(bone)).affine_inverse())


## Vertices skinned mostly to the hands and fingers: left out of the gap.
func _is_hand(i: int) -> bool:
	var hand := 0.0
	for k in _per:
		var bone_name := String(_bind_name[_bones[i * _per + k]])
		if bone_name.contains("Hand") or bone_name.contains("Proximal") or bone_name.contains("Intermediate") \
				or bone_name.contains("Distal") or bone_name.contains("Metacarpal") or bone_name.contains("leaf"):
			hand += _weights[i * _per + k]
	return hand > 0.2


## [mean gap, largest gap] (m) of the carried ball over the clip's hold window at `lean`.
func _gaps(file: String, lean: float) -> Vector2:
	var scene: PackedScene = load("res://assets/animations/%s.glb" % file)
	var root := scene.instantiate()
	var player: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	var names := Array(player.get_animation_list()).filter(func(n: String) -> bool: return n != "RESET")
	root.free()
	var clip := MotionQA.sample(scene, StringName(names[0]), self)
	var window: Vector2 = QA_TUNING.ball_holds[file]
	var total := 0.0
	var largest := -1.0
	var count := 0
	var to: int = mini(int(window.y * MotionQA.FPS), clip["frames"])
	for f in range(int(window.x * MotionQA.FPS), to + 1, FRAME_STEP):
		var pose: Dictionary = clip["global"][f]
		var skin: Array[Transform3D] = []
		for b in _bind_bone.size():
			skin.append((pose[_bind_name[b]] as Transform3D) * _rest_inverse[b])
		var centre := MotionQA.ball_centre(clip, f, QA_TUNING)
		var nearest := INF
		for i in _rest.size():
			if _is_hand(i):
				continue
			var p := _rest[i].lerp(_lean[i], lean)
			var q := Vector3.ZERO
			for k in _per:
				var w := _weights[i * _per + k]
				if w > 0.0:
					q += w * (skin[_bones[i * _per + k]] * p)
			nearest = minf(nearest, (q - centre).length())
		var gap := nearest - QA_TUNING.ball_radius_m
		total += gap
		largest = maxf(largest, gap)
		count += 1
	return Vector2(total / count, largest)


func test_the_carried_ball_stays_against_the_arm_for_every_body_type() -> void:
	var leans: Array[float] = []
	for lean in LOOK_TUNING.lean_by_body_type:
		if not lean in leans:
			leans.append(lean)
	for file: String in CLIPS:
		for lean in leans:
			var gaps := _gaps(file, lean)
			assert_float(gaps.x).override_failure_message("%s at lean %.2f: ball %.0f mm off the arm on average"
					% [file, lean, gaps.x * 1000.0]).is_less_equal(MAX_MEAN_GAP_M)
			assert_float(gaps.y).override_failure_message("%s at lean %.2f: ball %.0f mm off the arm"
					% [file, lean, gaps.y * 1000.0]).is_less_equal(MAX_GAP_M)
