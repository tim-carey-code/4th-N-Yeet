# Checks the keyframed move clips in assets/animations/ (issue #497): each .glb
# imports with its one named animation, the length and loop flag in the clip
# notes, tracks only on bones the base_player skeleton has, and no root motion
# (the hips stay over the origin; the game moves the capsule).
class_name AnimationsTest
extends GdUnitTestSuite

const CHARACTER := "res://assets/characters/base_player.glb"
## file -> [animation name, length in seconds, loops]
const CLIPS := {
	"stance_three_point": [&"StanceThreePoint", 1.5, true],
	"qb_dropback": [&"QBDropback", 0.8, true],
	"juke_left": [&"JukeLeft", 0.4, false],
	"juke_right": [&"JukeRight", 0.4, false],
	"spin_move": [&"SpinMove", 0.5, false],
	"catch_hands": [&"CatchHands", 0.4667, false],
	"stiff_arm": [&"StiffArm", 0.367, false],
	"ball_switch_hands": [&"BallSwitchHands", 0.30, false],
}
## How far the hips may drift sideways or back and forth from the origin.
const MAX_HIPS_DRIFT_M := 0.25


func _find(node: Node, type: String) -> Node:
	if node.is_class(type):
		return node
	for child in node.get_children():
		var found := _find(child, type)
		if found != null:
			return found
	return null


func _clip(file: String) -> Array:
	var scene: PackedScene = load("res://assets/animations/%s.glb" % file)
	assert_object(scene).override_failure_message("%s.glb did not import" % file).is_not_null()
	var root := scene.instantiate()
	var player: AnimationPlayer = _find(root, "AnimationPlayer")
	var skeleton: Skeleton3D = _find(root, "Skeleton3D")
	var anim: Animation = null
	if player != null and player.has_animation(CLIPS[file][0]):
		anim = player.get_animation(CLIPS[file][0])
	var bones: Array[String] = []
	if skeleton != null:
		for i in skeleton.get_bone_count():
			bones.append(skeleton.get_bone_name(i))
	root.free()
	return [anim, bones]


func _character_bones() -> Array[String]:
	var root: Node = (load(CHARACTER) as PackedScene).instantiate()
	var skeleton: Skeleton3D = _find(root, "Skeleton3D")
	var bones: Array[String] = []
	for i in skeleton.get_bone_count():
		bones.append(skeleton.get_bone_name(i))
	root.free()
	return bones


func test_each_clip_has_its_animation_length_and_loop() -> void:
	for file: String in CLIPS:
		var anim: Animation = _clip(file)[0]
		assert_object(anim).override_failure_message("%s has no %s" % [file, CLIPS[file][0]]).is_not_null()
		if anim == null:
			continue
		assert_float(anim.length).override_failure_message("%s length %.3f" % [file, anim.length]) \
				.is_equal_approx(CLIPS[file][1], 0.02)
		var loops := anim.loop_mode != Animation.LOOP_NONE
		assert_bool(loops).override_failure_message("%s loop should be %s" % [file, CLIPS[file][2]]) \
				.is_equal(CLIPS[file][2])


func test_clips_only_animate_base_player_bones() -> void:
	var character := _character_bones()
	for file: String in CLIPS:
		var clip := _clip(file)
		var anim: Animation = clip[0]
		if anim == null:
			continue
		for bone: String in clip[1]:
			if bone == "Armature":  # the armature object itself, imported as the skeleton's top bone
				continue
			assert_bool(character.has(bone)).override_failure_message(
				"%s has bone %s that base_player lacks" % [file, bone]).is_true()
		for t in anim.get_track_count():
			var bone := String(anim.track_get_path(t).get_concatenated_subnames())
			assert_bool(character.has(bone)).override_failure_message(
				"%s animates %s, not a base_player bone" % [file, bone]).is_true()


func test_clips_have_no_root_motion() -> void:
	for file: String in CLIPS:
		var root: Node = (load("res://assets/animations/%s.glb" % file) as PackedScene).instantiate()
		add_child(root)
		var player: AnimationPlayer = _find(root, "AnimationPlayer")
		var skeleton: Skeleton3D = _find(root, "Skeleton3D")
		var hips := skeleton.find_bone("Hips")
		player.play(CLIPS[file][0])
		var length: float = player.current_animation_length
		for step in 11:
			player.seek(length * step / 10.0, true)
			var pos := skeleton.global_transform * skeleton.get_bone_global_pose(hips).origin
			var flat := Vector2(pos.x, pos.z).length()
			assert_float(flat).override_failure_message(
				"%s hips %.2f m off the origin at %.2f s" % [file, flat, length * step / 10.0]) \
					.is_less_equal(MAX_HIPS_DRIFT_M)
			assert_float(pos.y).override_failure_message(
				"%s hips at height %.2f m at %.2f s" % [file, pos.y, length * step / 10.0]) \
					.is_between(0.4, 1.1)
		root.queue_free()
