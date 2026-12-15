# Motion QA for keyframed clips (issue #719, item 3): measures a clip frame by
# frame and lists what breaks the rules in MotionQATuning. The same checks run
# at build time in tools/blender/moves/motion_qa.py; tests/scripts/tools/
# motion_qa_test.gd runs these on every clip in assets/animations/, so a clip
# with a sliding foot, a pop, a bent-back knee or a hand off the ball fails CI.
#
# Clip space: the clips are in place (the game moves the capsule), +Y up.
class_name MotionQA
extends RefCounted

const FPS := 30.0
const CHECKS := ["foot_slide", "pops", "joint_limits", "hand_contact", "ball_clearance"]
const FEET := [[&"LeftToes", &"LeftFoot"], [&"RightToes", &"RightFoot"]]
## [upper, lower, end] of each hinge joint.
const KNEES := [[&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot"],
		[&"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]]
const ELBOWS := [[&"LeftUpperArm", &"LeftLowerArm", &"LeftHand"],
		[&"RightUpperArm", &"RightLowerArm", &"RightHand"]]


## Per-frame bone poses of one clip: {frames: int, global: Array[Dictionary
## bone -> Transform3D], local: Array[Dictionary bone -> Quaternion], loops}.
static func sample(scene: PackedScene, anim_name: StringName, host: Node) -> Dictionary:
	var root := scene.instantiate()
	host.add_child(root)
	var player: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var anim := player.get_animation(anim_name)
	var frames := int(round(anim.length * FPS))
	# Skeleton to clip root, without needing the scene tree's global transforms.
	var to_root := Transform3D.IDENTITY
	var node: Node = skeleton
	while node != root and node is Node3D:
		to_root = (node as Node3D).transform * to_root
		node = node.get_parent()
	var out := {"frames": frames, "global": [], "local": [], "rest": {},
			"loops": anim.loop_mode != Animation.LOOP_NONE}
	for b in skeleton.get_bone_count():
		out["rest"][StringName(skeleton.get_bone_name(b))] = \
				(to_root * skeleton.get_bone_global_rest(b)).basis
	player.play(anim_name)
	for f in frames + 1:
		player.seek(minf(f / FPS, anim.length), true)
		var g := {}
		var l := {}
		# Global poses from the local ones (parents come before children), so
		# this works with or without a processed scene tree.
		var pose: Array[Transform3D] = []
		pose.resize(skeleton.get_bone_count())
		for b in skeleton.get_bone_count():
			var bone_name := StringName(skeleton.get_bone_name(b))
			var local := Transform3D(Basis(skeleton.get_bone_pose_rotation(b))
					.scaled(skeleton.get_bone_pose_scale(b)), skeleton.get_bone_pose_position(b))
			var parent := skeleton.get_bone_parent(b)
			pose[b] = pose[parent] * local if parent >= 0 else local
			g[bone_name] = to_root * pose[b]
			l[bone_name] = skeleton.get_bone_pose_rotation(b)
		out["global"].append(g)
		out["local"].append(l)
	root.queue_free()
	return out


static func _pos(clip: Dictionary, f: int, bone: StringName) -> Vector3:
	return (clip["global"][f][bone] as Transform3D).origin


## Planted feet that move unevenly: the ball of a foot that stays on the turf
## for three frames in a row may move at a steady speed (a stride under a moving
## capsule), but its speed may change by at most max_plant_jerk_m a frame.
static func foot_slide(clip: Dictionary, t: MotionQATuning) -> PackedStringArray:
	var out := PackedStringArray()
	for pair: Array in FEET:
		var ball: StringName = pair[0]
		for f in range(1, clip["frames"]):
			var a := _pos(clip, f - 1, ball)
			var b := _pos(clip, f, ball)
			var c := _pos(clip, f + 1, ball)
			if maxf(a.y, maxf(b.y, c.y)) > t.plant_height_m:
				continue
			var jerk := Vector2(c.x - 2.0 * b.x + a.x, c.z - 2.0 * b.z + a.z).length()
			if jerk > t.max_plant_jerk_m:
				out.append("%s slides %.1f mm at frame %d" % [ball, jerk * 1000.0, f])
	return out


## A bone that jumps: its rotation on a frame is far from halfway between the
## frames either side. Smooth motion, however fast, stays close to halfway; a
## one-frame glitch, a snap or a limb rolling over shows up as a big gap.
## Loops wrap around (their last frame repeats the first).
static func pops(clip: Dictionary, t: MotionQATuning) -> PackedStringArray:
	var out := PackedStringArray()
	var n: int = clip["frames"]
	if n < 2:
		return out
	var loops: bool = clip["loops"]
	for bone: StringName in clip["local"][0]:
		for f in range(0 if loops else 1, n if loops else n):
			var prev: int = f - 1 if f > 0 else n - 1
			var q0: Quaternion = clip["local"][prev][bone]
			var q: Quaternion = clip["local"][f][bone]
			var q1: Quaternion = clip["local"][f + 1][bone]
			var gap := rad_to_deg(q.angle_to(q0.slerp(q1, 0.5)))
			if gap > t.pop_min_deg:
				out.append("%s pops %.0f deg at frame %d" % [bone, gap, f])
		if loops:
			var first: Quaternion = clip["local"][0][bone]
			var last: Quaternion = clip["local"][n][bone]
			var seam := rad_to_deg(first.angle_to(last))
			if seam > t.max_loop_seam_deg:
				out.append("%s jumps %.0f deg at the loop seam" % [bone, seam])
	return out


## Bend of a hinge joint in degrees (0 = straight). For a knee it is signed:
## negative when the knee stands behind the hip-to-ankle line, judged against
## the way its foot points (ankle to ball of foot), which follows the leg
## however the body is turned, pitched or lying. Elbows point every way in
## throws and wall moves, so theirs is only how far they fold.
static func bend(clip: Dictionary, f: int, chain: Array, signed := false) -> float:
	var root := _pos(clip, f, chain[0])
	var mid := _pos(clip, f, chain[1])
	var end := _pos(clip, f, chain[2])
	var angle := rad_to_deg((mid - root).angle_to(end - mid))
	if not signed:
		return angle
	var line := end - root
	var off := mid - root
	if line.length_squared() > 1e-8:
		off -= line * (off.dot(line) / line.length_squared())
	var toes := StringName(String(chain[2]).replace("Foot", "Toes"))
	var forward := _pos(clip, f, toes) - end
	return -angle if off.dot(forward) < 0.0 else angle


static func joint_limits(clip: Dictionary, t: MotionQATuning) -> PackedStringArray:
	var out := PackedStringArray()
	for f in clip["frames"] + 1:
		for chain: Array in KNEES:
			var b := bend(clip, f, chain, true)
			if b < t.knee_min_deg or b > t.knee_max_deg:
				out.append("%s bends %.0f deg at frame %d" % [chain[1], b, f])
		for chain: Array in ELBOWS:
			var b := bend(clip, f, chain)
			if b > t.elbow_max_deg:
				out.append("%s folds %.0f deg at frame %d" % [chain[1], b, f])
	return out


## Both hands on the ball: over each window in t.two_hand_holds for this clip,
## the hands stay within max_hand_gap_m of each other.
static func hand_contact(clip: Dictionary, file: String, t: MotionQATuning) -> PackedStringArray:
	var out := PackedStringArray()
	if not t.two_hand_holds.has(file):
		return out
	var window: Vector2 = t.two_hand_holds[file]
	for f in clip["frames"] + 1:
		var s: float = f / FPS
		if s < window.x - 0.001 or s > window.y + 0.001:
			continue
		var gap := _pos(clip, f, &"LeftHand").distance_to(_pos(clip, f, &"RightHand"))
		if gap > t.max_hand_gap_m:
			out.append("hands %.2f m apart at frame %d" % [gap, f])
	return out


## [from bone, to bone, is a thigh] of the capsules the held ball must stay out of;
## the same ones Ball judges its seat against.
const BODY := [[&"Hips", &"Spine", false], [&"Spine", &"Chest", false],
		[&"Chest", &"UpperChest", false], [&"LeftUpperLeg", &"LeftLowerLeg", true],
		[&"RightUpperLeg", &"RightLowerLeg", true]]


## The ball's middle on the carry hand's palm, in clip space.
static func ball_centre(clip: Dictionary, f: int, t: MotionQATuning) -> Vector3:
	var hand: Transform3D = clip["global"][f][&"RightHand"]
	return hand.origin + hand.basis.y.normalized() * t.ball_along_m \
			- hand.basis.x.normalized() * t.ball_out_m


## How far the ball seated on the carry palm sinks into the torso or a thigh (m,
## negative = clear), the worst of the body capsules.
static func ball_overlap(clip: Dictionary, f: int, t: MotionQATuning) -> float:
	var c := ball_centre(clip, f, t)
	var worst := -INF
	for seg: Array in BODY:
		var a := _pos(clip, f, seg[0])
		var ab := _pos(clip, f, seg[1]) - a
		var k := clampf((c - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var radius := t.body_thigh_radius_m if seg[2] else t.body_torso_radius_m
		worst = maxf(worst, radius + t.ball_radius_m - (c - (a + ab * k)).length())
	return worst


## The ball in the carry hand stays out of the body: over each window in
## t.ball_holds for this clip, the ball seated on the right palm sinks into the
## torso or a thigh by at most max_ball_overlap_m (#760). Motion QA reads bones, so
## this stands in for looking at the dressed mesh.
static func ball_clearance(clip: Dictionary, file: String, t: MotionQATuning) -> PackedStringArray:
	var out := PackedStringArray()
	if not t.ball_holds.has(file):
		return out
	var window: Vector2 = t.ball_holds[file]
	for f in clip["frames"] + 1:
		var s: float = f / FPS
		if s < window.x - 0.001 or s > window.y + 0.001:
			continue
		var depth := ball_overlap(clip, f, t)
		if depth > t.max_ball_overlap_m:
			out.append("ball %.0f mm inside the body at frame %d" % [depth * 1000.0, f])
	return out


## One check by name ("foot_slide", "pops", "joint_limits", "hand_contact", "ball_clearance").
static func run(check_name: String, clip: Dictionary, file: String, t: MotionQATuning) -> PackedStringArray:
	match check_name:
		"foot_slide":
			return foot_slide(clip, t)
		"pops":
			return pops(clip, t)
		"joint_limits":
			return PackedStringArray() if file in t.joint_limit_exempt else joint_limits(clip, t)
		"hand_contact":
			return hand_contact(clip, file, t)
		"ball_clearance":
			return ball_clearance(clip, file, t)
	push_error("unknown motion QA check " + check_name)
	return PackedStringArray()


## Every check except the clip's known issues.
static func check(clip: Dictionary, file: String, t: MotionQATuning) -> PackedStringArray:
	var out := PackedStringArray()
	var known: PackedStringArray = t.known_issues.get(file, PackedStringArray())
	for c: String in CHECKS:
		if not c in known:
			out.append_array(run(c, clip, file, t))
	return out
