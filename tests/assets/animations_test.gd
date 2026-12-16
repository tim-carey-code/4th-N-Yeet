# Checks the keyframed move clips in assets/animations/ (issues #497, #517, #634, #630, #704, #719, #739): each .glb
# imports with its one named animation, the length and loop flag in the clip
# notes, tracks only on bones the base_player skeleton has, and no root motion
# (the hips stay over the origin; the game moves the capsule).
class_name AnimationsTest
extends GdUnitTestSuite

const CHARACTER := "res://assets/characters/base_player.glb"
## file -> [animation name, length in seconds, loops]
const CLIPS := {
	"stance_three_point": [&"StanceThreePoint", 1.5, true],
	"qb_dropback": [&"QBDropback", 0.4, true],
	"juke_left": [&"JukeLeft", 0.4, false],
	"juke_right": [&"JukeRight", 0.4, false],
	"spin_move": [&"SpinMove", 0.5, false],
	"catch_hands": [&"CatchHands", 0.4667, false],
	"stiff_arm": [&"StiffArm", 0.367, false],
	"ball_switch_hands": [&"BallSwitchHands", 0.30, false],
	"hurdle": [&"Hurdle", 0.5, false],
	"style_hurdle": [&"StyleHurdle", 1.1333, false],
	"wall_run": [&"WallRun", 0.4, true],
	"wall_kick_off": [&"WallKickOff", 0.3333, false],
	"wall_bounce_react": [&"WallBounceReact", 0.4667, false],
	"wall_bounce_react_right": [&"WallBounceReactRight", 0.4667, false],
	"fence_bounce_react": [&"FenceBounceReact", 0.4667, false],
	"fence_bounce_react_right": [&"FenceBounceReactRight", 0.4667, false],
	"knockdown_fall": [&"KnockdownFall", 0.5333, false],
	"get_up": [&"GetUp", 0.4, false],
	"tackle_dive_air": [&"TackleDiveAir", 0.3, true],
	"tackle_whiff_land": [&"TackleWhiffLand", 0.5, false],
	"tackle_big_hit_defender": [&"TackleBigHitDefender", 0.6, false],
	"tackle_big_hit_carrier": [&"TackleBigHitCarrier", 0.6, false],
	"broken_tackle_stumble": [&"BrokenTackleStumble", 0.4, false],
	"plant_cut_left": [&"PlantCutLeft", 0.3, false],
	"plant_cut_right": [&"PlantCutRight", 0.3, false],
	"run_start": [&"RunStart", 0.3333, false],
	"run_stop": [&"RunStop", 0.3333, false],
	"qb_throw_bullet": [&"QBThrowBullet", 0.3667, false],
	"qb_throw_lob": [&"QBThrowLob", 0.5, false],
	"qb_throw_on_run": [&"QBThrowOnRun", 0.5333, false],
	"qb_throw_plant": [&"QBThrowPlant", 0.5333, false],
	"block_pancake_finish": [&"BlockPancakeFinish", 0.5333, false],
	"qb_pitch_lateral": [&"QBPitchLateral", 0.3, false],
	"qb_pocket_shuffle_right": [&"QBPocketShuffleRight", 0.4, true],
	"qb_pocket_shuffle_left": [&"QBPocketShuffleLeft", 0.4, true],
	"qb_pocket_set": [&"QBPocketSet", 1.0, true],
	"qb_scramble_run": [&"QBScrambleRun", 0.7333, true],
	"block_engage_blocker": [&"BlockEngageBlocker", 0.6667, true],
	"block_engage_defender": [&"BlockEngageDefender", 0.6667, true],
	"qb_pocket_move": [&"QBPocketMove", 0.6667, true],
	"center_stance": [&"CenterStance", 1.5, true],
	"center_snap": [&"CenterSnap", 0.3333, false],
	"qb_shotgun_stance": [&"QBShotgunStance", 1.5, true],
	"qb_catch_snap": [&"QBCatchSnap", 0.5, false],
	"jump_air": [&"JumpAir", 0.4472, false],
	"swat_leap": [&"SwatLeap", 0.4472, false],
	"land_run": [&"LandRun", 0.2667, false],
	"land_stand": [&"LandStand", 0.3, false],
	"carrier_idle": [&"CarrierIdle", 1.5, true],
	"carrier_jog": [&"CarrierJog", 0.7333, true],
	"grab_struggle_carrier": [&"GrabStruggleCarrier", 0.5333, true],
	"grab_hold_defender": [&"GrabHoldDefender", 0.5333, true],
	"break_free_carrier": [&"BreakFreeCarrier", 0.4000, false],
	"break_free_defender": [&"BreakFreeDefender", 0.5000, false],
	"pitch_lateral_grabbed": [&"PitchLateralGrabbed", 0.6000, false],
	"pitch_lateral_grabbed_left": [&"PitchLateralGrabbedLeft", 0.6000, false],
	"catch_lateral": [&"CatchLateral", 0.6000, false],
	"catch_juggle": [&"CatchJuggle", 0.8667, false],
	"throw_player_defender": [&"ThrowPlayerDefender", 0.8333, false],
	"thrown_player_carrier": [&"ThrownPlayerCarrier", 1.1333, false],
	"swat_one_hand": [&"SwatOneHand", 0.4000, false],
	"press_jam_defender": [&"PressJamDefender", 0.5000, false],
	"press_jam_receiver": [&"PressJamReceiver", 0.5333, false],
	"carrier_sprint": [&"CarrierSprint", 0.6667, true],
	"turn_in_place_left_90": [&"TurnInPlaceLeft90", 0.4, false],
	"turn_in_place_right_90": [&"TurnInPlaceRight90", 0.4, false],
	"truck_shoulder": [&"TruckShoulder", 0.4667, false],
	"juke_hop_left": [&"JukeHopLeft", 0.3333, false],
	"juke_hop_right": [&"JukeHopRight", 0.3333, false],
	"head_fake_left": [&"HeadFakeLeft", 0.4333, false],
	"head_fake_right": [&"HeadFakeRight", 0.4333, false],
	"trucked_fall": [&"TruckedFall", 0.6, false],
	"style_spin": [&"StyleSpin", 0.3667, false],
	"style_dive": [&"StyleDive", 0.8, false],
	"style_truck": [&"StyleTruck", 0.4667, false],
	"celebrate_shimmy": [&"CelebrateShimmy", 2.0, false],
	"celebrate_bow": [&"CelebrateBow", 2.0, false],
	"celebrate_double_flex": [&"CelebrateDoubleFlex", 2.0, false],
	"celebrate_knee_slide": [&"CelebrateKneeSlide", 2.0, false],
	"celebrate_point_sky": [&"CelebratePointSky", 2.0, false],
	"celebrate_sack": [&"CelebrateSack", 2.0, false],
	"celebrate_pick": [&"CelebratePick", 2.0, false],
	"celebrate_big_hit": [&"CelebrateBigHit", 2.0, false],
	"celebrate_forced_fumble": [&"CelebrateForcedFumble", 2.0, false],
	"tackle_lunge_wrap": [&"TackleLungeWrap", 0.3333, false],
	"tackle_lunge_big_hit": [&"TackleLungeBigHit", 0.3333, false],
	"tackle_whiff_stumble": [&"TackleWhiffStumble", 0.4667, false],
	"tackle_wrap_behind_defender": [&"TackleWrapBehindDefender", 1.0667, false],
	"tackle_wrap_behind_carrier": [&"TackleWrapBehindCarrier", 1.0667, false],
	"pump_fake_bite": [&"PumpFakeBite", 0.5, false],
}
## How far the hips may drift sideways or back and forth from the origin.
const MAX_HIPS_DRIFT_M := 0.25
## Lowest and highest the hips may go, in meters.
const MIN_HIPS_HEIGHT_M := 0.4
const MAX_HIPS_HEIGHT_M := 1.1
## The clips that end or start flat on the turf go lower.
const FLOOR_CLIPS: Array[String] = ["knockdown_fall", "get_up", "tackle_whiff_land",
		"tackle_big_hit_carrier", "trucked_fall", "style_dive", "celebrate_knee_slide",
		"tackle_wrap_behind_defender", "tackle_wrap_behind_carrier"]
const FLOOR_HIPS_HEIGHT_M := 0.12
## The toss throws the carrier overhead and over a back flip, so its hips leave the usual band and
## drift; the game places the body, the clip only has to start and end on the ground.
const AIRBORNE_CLIPS: Array[String] = ["thrown_player_carrier"]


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


## Clips whose length the game's tuning sets (#719 item 7): file -> [.tres, field].
## The builder reads the same field (tools/blender/moves/tuning.py), so a tuning
## change needs a rebuild of these clips, and this test says so until it happens.
const DATA_TIMED := {
	"get_up": ["res://data/players/tackle_motion_tuning.tres", &"carrier_getup_s"],
	"tackle_big_hit_defender": ["res://data/players/tackle_motion_tuning.tres", &"big_hit_clip_s"],
	"tackle_big_hit_carrier": ["res://data/players/tackle_motion_tuning.tres", &"big_hit_clip_s"],
}


func test_data_timed_clips_last_as_long_as_the_game_plays_them() -> void:
	for file: String in DATA_TIMED:
		var anim: Animation = _clip(file)[0]
		if anim == null:
			continue
		var tuning: Resource = load(DATA_TIMED[file][0])
		var want: float = tuning.get(DATA_TIMED[file][1])
		assert_float(anim.length).override_failure_message("%s lasts %.3f s but %s is %.3f s: rebuild it" % [
				file, anim.length, DATA_TIMED[file][1], want]).is_equal_approx(want, 1.0 / 60.0)


## The bounce reactions are timed by wall_react_tuning.duration_s (#756). Its 0.45 s
## is not a whole 30 fps frame, so the clip lands on the nearest frame (14 f, 0.467 s)
## and PlayerVisual fits playback to the tuning duration.
func test_wall_bounce_clips_are_timed_by_wall_react_duration() -> void:
	var tuning: Resource = load("res://data/players/wall_react_tuning.tres")
	var want: float = tuning.get(&"duration_s")
	for file: String in ["wall_bounce_react", "wall_bounce_react_right",
			"fence_bounce_react", "fence_bounce_react_right"]:
		var anim: Animation = _clip(file)[0]
		if anim == null:
			continue
		assert_float(anim.length).override_failure_message("%s lasts %.3f s but duration_s is %.3f s: rebuild it" % [
				file, anim.length, want]).is_equal_approx(want, 1.0 / 30.0)


## The upper-body layer's clips are upper-body actions (#719 item 5): they move
## only the layer root (UpperBodyTuning.root_bone) and the bones below it, so the
## file holds what the game plays and nothing the layer filter throws away.
func test_upper_body_layer_clips_move_only_the_upper_body() -> void:
	var tuning: UpperBodyTuning = load("res://data/players/upper_body_tuning.tres")
	var root: Node = (load(CHARACTER) as PackedScene).instantiate()
	var skeleton: Skeleton3D = _find(root, "Skeleton3D")
	var upper: Array[String] = []
	for path in UpperBodyLayer.filter_paths(skeleton, "S", tuning.root_bone):
		upper.append(path.get_slice(":", 1))
	root.free()
	assert_bool(upper.has("RightHand")).is_true()
	for clip_name: StringName in UpperBodyLayer.CLIPS:
		var anim := UpperBodyLayer.load_clip(clip_name, "S")
		# A batch-2 clip (#737) is looked up by path and is just absent until its file lands.
		var optional: bool = UpperBodyLayer.CLIPS[clip_name].has("path") \
				and not ResourceLoader.exists(String(UpperBodyLayer.CLIPS[clip_name]["path"]))
		if anim == null and optional:
			continue
		assert_object(anim).override_failure_message("%s did not load" % clip_name).is_not_null()
		if anim == null:
			continue
		for t in anim.get_track_count():
			var bone := String(anim.track_get_path(t).get_concatenated_subnames())
			if upper.has(bone) or not _track_moves(anim, t):
				continue  # a bone held still (at rest) is not upper-body motion
			fail("%s moves %s, outside the upper-body layer" % [clip_name, bone])


func _track_moves(anim: Animation, track: int) -> bool:
	var first: Variant = anim.track_get_key_value(track, 0)
	for k in range(1, anim.track_get_key_count(track)):
		var v: Variant = anim.track_get_key_value(track, k)
		if v is Quaternion:
			if absf((v as Quaternion).dot(first as Quaternion)) < 0.99999:
				return true
		elif v is Vector3:
			if not (v as Vector3).is_equal_approx(first as Vector3):
				return true
	return false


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
		if file in AIRBORNE_CLIPS:
			continue
		var root: Node = (load("res://assets/animations/%s.glb" % file) as PackedScene).instantiate()
		add_child(root)
		var player: AnimationPlayer = _find(root, "AnimationPlayer")
		var skeleton: Skeleton3D = _find(root, "Skeleton3D")
		var hips := skeleton.find_bone("Hips")
		player.play(CLIPS[file][0])
		var length: float = player.current_animation_length
		var min_height := FLOOR_HIPS_HEIGHT_M if file in FLOOR_CLIPS else MIN_HIPS_HEIGHT_M
		for step in 11:
			player.seek(length * step / 10.0, true)
			var pos := skeleton.global_transform * skeleton.get_bone_global_pose(hips).origin
			var flat := Vector2(pos.x, pos.z).length()
			assert_float(flat).override_failure_message(
				"%s hips %.2f m off the origin at %.2f s" % [file, flat, length * step / 10.0]) \
					.is_less_equal(MAX_HIPS_DRIFT_M)
			assert_float(pos.y).override_failure_message(
				"%s hips at height %.2f m at %.2f s" % [file, pos.y, length * step / 10.0]) \
					.is_between(min_height, MAX_HIPS_HEIGHT_M)
		root.queue_free()


## Fails if any bone's rotation differs between the two poses.
func _assert_same_pose(first: String, first_time: float, second: String, second_time: float) -> void:
	var a: Animation = _clip(first)[0]
	var b: Animation = _clip(second)[0]
	for t in a.get_track_count():
		if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var other := b.find_track(a.track_get_path(t), Animation.TYPE_ROTATION_3D)
		if other < 0:
			continue
		var from := a.rotation_track_interpolate(t, first_time)
		var to := b.rotation_track_interpolate(other, second_time)
		assert_float(from.angle_to(to)).override_failure_message(
			"%s jumps between %s and %s" % [a.track_get_path(t), first, second]) \
				.is_less_equal(0.05)


func test_get_up_starts_where_the_knockdown_ends() -> void:
	_assert_same_pose("knockdown_fall", CLIPS["knockdown_fall"][1], "get_up", 0.0)


func test_get_up_starts_where_trucked_fall_ends() -> void:
	_assert_same_pose("trucked_fall", CLIPS["trucked_fall"][1], "get_up", 0.0)


func test_get_up_starts_where_the_big_hit_leaves_the_carrier() -> void:
	_assert_same_pose("tackle_big_hit_carrier", CLIPS["tackle_big_hit_carrier"][1], "get_up", 0.0)


func test_whiff_landing_starts_on_the_dive_pose() -> void:
	_assert_same_pose("tackle_dive_air", 0.0, "tackle_whiff_land", 0.0)


func test_big_hit_pair_is_the_same_length() -> void:
	var defender: Animation = _clip("tackle_big_hit_defender")[0]
	var carrier: Animation = _clip("tackle_big_hit_carrier")[0]
	assert_float(defender.length).is_equal_approx(carrier.length, 0.001)


## The bounce reactions never lift a foot: both soles stay flat on the turf, so
## there is no swing foot to fold toward the shin and no planted-foot slide (#756).
func test_wall_and_fence_bounce_clips_keep_both_feet_planted() -> void:
	var qa_tuning: MotionQATuning = load("res://data/players/motion_qa_tuning.tres") as MotionQATuning
	for file: String in ["wall_bounce_react", "wall_bounce_react_right",
			"fence_bounce_react", "fence_bounce_react_right"]:
		var scene: PackedScene = load("res://assets/animations/%s.glb" % file) as PackedScene
		var clip := MotionQA.sample(scene, CLIPS[file][0], self)
		var first: Dictionary = clip["global"][0]
		for foot: StringName in [&"LeftToes", &"RightToes", &"LeftFoot", &"RightFoot"]:
			var start: Transform3D = first[foot]
			for f in clip["frames"] + 1:
				var now: Transform3D = clip["global"][f][foot]
				assert_float(now.origin.distance_to(start.origin)).override_failure_message(
						"%s: %s moves at frame %d" % [file, foot, f]).is_less(0.001)
				assert_float(now.basis.z.dot(start.basis.z)).override_failure_message(
						"%s: %s turns at frame %d" % [file, foot, f]).is_greater(0.9999)
		for f in clip["frames"] + 1:
			for toe: StringName in [&"LeftToes", &"RightToes"]:
				assert_float((clip["global"][f][toe] as Transform3D).origin.y).override_failure_message(
						"%s: %s leaves the turf at frame %d" % [file, toe, f]) \
						.is_less_equal(qa_tuning.plant_height_m)


func test_wrap_behind_pair_is_the_same_length() -> void:
	var defender: Animation = _clip("tackle_wrap_behind_defender")[0]
	var carrier: Animation = _clip("tackle_wrap_behind_carrier")[0]
	assert_float(defender.length).is_equal_approx(carrier.length, 0.001)
