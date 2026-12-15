# Motion QA over every keyframed clip (issue #719, item 3): no planted foot
# slides, no bone pops, no knee or elbow bends backwards or folds too far, and
# both hands stay on the ball through each two-hand hold. Thresholds live in
# data/players/motion_qa_tuning.tres; tools/blender/moves/motion_qa.py runs the
# same checks when a clip is built.
class_name MotionQATest
extends GdUnitTestSuite

const TUNING := "res://data/players/motion_qa_tuning.tres"
const CLIP_DIR := "res://assets/animations"


func _tuning() -> MotionQATuning:
	return load(TUNING) as MotionQATuning


## file -> animation name, for every single-animation clip in the folder.
func _clips() -> Dictionary:
	var out := {}
	for file_name in DirAccess.get_files_at(CLIP_DIR):
		if not file_name.ends_with(".glb"):
			continue
		var scene: PackedScene = load("%s/%s" % [CLIP_DIR, file_name])
		var root := scene.instantiate()
		var players := root.find_children("*", "AnimationPlayer", true, false)
		if not players.is_empty():
			var names: PackedStringArray = (players[0] as AnimationPlayer).get_animation_list()
			names = Array(names).filter(func(n: String) -> bool: return n != "RESET")
			if names.size() == 1:
				out[file_name.get_basename()] = StringName(names[0])
		root.free()
	return out


func _report(problems: Dictionary) -> String:
	var lines := PackedStringArray()
	for file: String in problems:
		var list: PackedStringArray = problems[file]
		lines.append("%s: %s%s" % [file, ", ".join(list.slice(0, 4)),
				" (+%d more)" % (list.size() - 4) if list.size() > 4 else ""])
	return "\n".join(lines)


## Runs one check over every clip, skipping that clip's known issues.
func _problems(check_name: String) -> Dictionary:
	var t := _tuning()
	var problems := {}
	var clips := _clips()
	for file: String in clips:
		if check_name in t.known_issues.get(file, PackedStringArray()):
			continue
		var scene: PackedScene = load("%s/%s.glb" % [CLIP_DIR, file])
		var found := MotionQA.run(check_name, MotionQA.sample(scene, clips[file], self), file, t)
		if not found.is_empty():
			problems[file] = found
	return problems


func test_tuning_is_valid() -> void:
	assert_array(Array(_tuning().validate())).is_empty()


func test_there_are_clips_to_check() -> void:
	assert_int(_clips().size()).is_greater(20)


func test_planted_feet_do_not_slide() -> void:
	var problems := _problems("foot_slide")
	assert_dict(problems).override_failure_message(_report(problems)).is_empty()


func test_no_bone_pops() -> void:
	var problems := _problems("pops")
	assert_dict(problems).override_failure_message(_report(problems)).is_empty()


func test_knees_bend_forward_and_elbows_do_not_overfold() -> void:
	var problems := _problems("joint_limits")
	assert_dict(problems).override_failure_message(_report(problems)).is_empty()


func test_both_hands_stay_on_the_ball() -> void:
	var t := _tuning()
	for file: String in t.two_hand_holds:
		assert_bool(FileAccess.file_exists("%s/%s.glb" % [CLIP_DIR, file])) \
				.override_failure_message("two_hand_holds names missing clip " + file).is_true()
	var problems := _problems("hand_contact")
	assert_dict(problems).override_failure_message(_report(problems)).is_empty()


## The ball in the carry hand stays out of the torso and thighs (#760).
func test_the_carried_ball_stays_out_of_the_body() -> void:
	var t := _tuning()
	for file: String in t.ball_holds:
		assert_bool(FileAccess.file_exists("%s/%s.glb" % [CLIP_DIR, file])) \
				.override_failure_message("ball_holds names missing clip " + file).is_true()
	var problems := _problems("ball_clearance")
	assert_dict(problems).override_failure_message(_report(problems)).is_empty()


## The known-issue list only shrinks: a clip on it that now passes that check
## must come off it, so the fix is locked in.
func test_known_issues_still_fail() -> void:
	var t := _tuning()
	var clips := _clips()
	for file: String in t.known_issues:
		assert_bool(clips.has(file)).override_failure_message(
				"known_issues names missing clip " + file).is_true()
		if not clips.has(file):
			continue
		var clip := MotionQA.sample(load("%s/%s.glb" % [CLIP_DIR, file]), clips[file], self)
		for check_name: String in t.known_issues[file]:
			assert_bool(MotionQA.run(check_name, clip, file, t).is_empty()).override_failure_message(
					"%s now passes %s: take it off known_issues in %s" % [file, check_name, TUNING]
			).is_false()


## The checks catch what they are meant to: a clip edited to slide a foot, pop
## a bone and bend a knee backwards fails each one.
func test_checks_catch_broken_motion() -> void:
	var t := _tuning()
	var clip := MotionQA.sample(load(CLIP_DIR + "/qb_pocket_set.glb"), &"QBPocketSet", self)
	var mid: int = clip["frames"] / 2
	# slide: kick the planted left ball of foot sideways for one frame
	var bad := clip.duplicate(true)
	var g: Dictionary = bad["global"][mid]
	var toe: Transform3D = g[&"LeftToes"]
	g[&"LeftToes"] = Transform3D(toe.basis, toe.origin + Vector3(0.03, 0, 0))
	assert_array(Array(MotionQA.foot_slide(bad, t))).is_not_empty()
	# pop: turn one bone 60 degrees for one frame
	bad = clip.duplicate(true)
	var l: Dictionary = bad["local"][mid]
	l[&"Spine"] = (l[&"Spine"] as Quaternion) * Quaternion(Vector3.UP, deg_to_rad(60))
	assert_array(Array(MotionQA.pops(bad, t))).is_not_empty()
	# knee bent backwards: push the left knee behind the hip-ankle line
	bad = clip.duplicate(true)
	g = bad["global"][mid]
	var hip: Vector3 = (g[&"LeftUpperLeg"] as Transform3D).origin
	var ankle: Vector3 = (g[&"LeftFoot"] as Transform3D).origin
	var knee: Transform3D = g[&"LeftLowerLeg"]
	var forward: Vector3 = (g[&"LeftToes"] as Transform3D).origin - ankle
	g[&"LeftLowerLeg"] = Transform3D(knee.basis, (hip + ankle) * 0.5 - forward.normalized() * 0.12)
	assert_array(Array(MotionQA.joint_limits(bad, t))).is_not_empty()
	# ball in the belly: put the carry hand where the ball seated on its palm is at the spine
	bad = clip.duplicate(true)
	g = bad["global"][mid]
	var hand: Transform3D = g[&"RightHand"]
	var spine: Vector3 = (g[&"Spine"] as Transform3D).origin
	g[&"RightHand"] = Transform3D(hand.basis, spine - hand.basis.y.normalized() * t.ball_along_m
			+ hand.basis.x.normalized() * t.ball_out_m)
	assert_array(Array(MotionQA.ball_clearance(bad, "qb_pocket_set", t))).is_not_empty()
