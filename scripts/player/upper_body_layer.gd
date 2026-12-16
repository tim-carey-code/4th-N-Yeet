# Upper-body animation layer (issue #549): plays an authored clip on the spine,
# arms and head only, while the run clips keep the hips and legs. It is a filtered
# one-shot blend node on the player's AnimationTree (PlayerVisual builds it from
# the helpers here); this class holds the clip table, the bone filter, the clip
# retargeting and the little state the rest of the game reads.
#
# Adding a clip later (a throw, a stiff arm; docs/upper-body-layer.md):
# 1. Put the armature-only .glb in assets/animations/ with its tracks on
#    `Skeleton3D:<Bone>`.
# 2. Add one entry to CLIPS below (clip name -> file and the clip's name inside it).
# 3. Call PlayerVisual.play_upper_body(name) from whatever decides the moment.
# The tree, the filter and the retargeting need no change. Anything that wants to
# know whether the arms are busy (the IK work, #553) reads active_clip().
class_name UpperBodyLayer
extends RefCounted

## The one-shot node's name in the tree, and its request and clip-select params.
const NODE := &"upper_body"
const CLIP_SELECT_NODE := &"upper_clip"
const NONE := &"none"
const ONE_SHOT_PARAM := "parameters/upper_body/request"
const ONE_SHOT_ACTIVE_PARAM := "parameters/upper_body/active"
const CLIP_PARAM := "parameters/upper_clip/transition_request"
## A seek node between the one-shot and the clips (#704): a throw clip is scrubbed
## to fit the ball's windup, so its release frame is when the ball leaves the hand.
## Left alone (no request), the clip just plays.
const SEEK_NODE := &"upper_seek"
const SEEK_PARAM := "parameters/upper_seek/seek_request"

## Layer clips: name in the player's animation library -> the file and the clip's
## own name inside it.
const CLIPS := {
	&"catch_hands": {
		"scene": preload("res://assets/animations/catch_hands.glb"),
		"source": &"CatchHands",
	},
	&"stiff_arm": {
		"scene": preload("res://assets/animations/stiff_arm.glb"),
		"source": &"StiffArm",
	},
	&"ball_switch_hands": {
		"scene": preload("res://assets/animations/ball_switch_hands.glb"),
		"source": &"BallSwitchHands",
	},
	# The QB's throw on the run and option pitch (#704), authored right-handed and
	# mirrored at load for a left-handed QB (#760).
	&"qb_throw_on_run": {
		"scene": preload("res://assets/animations/qb_throw_on_run.glb"),
		"source": &"QBThrowOnRun",
		"ball_hand": true,
	},
	&"qb_pitch_lateral": {
		"scene": preload("res://assets/animations/qb_pitch_lateral.glb"),
		"source": &"QBPitchLateral",
		"ball_hand": true,
	},
	# A grabbed carrier's underhand pitch (Haymaker), one clip per side.
	&"pitch_lateral_grabbed": {
		"path": "res://assets/animations/pitch_lateral_grabbed.glb",
		"source": &"PitchLateralGrabbed",
	},
	&"pitch_lateral_grabbed_left": {
		"path": "res://assets/animations/pitch_lateral_grabbed_left.glb",
		"source": &"PitchLateralGrabbedLeft",
	},
	# The QB catching the shotgun snap (#739), right-handed.
	&"qb_catch_snap": {
		"scene": preload("res://assets/animations/qb_catch_snap.glb"),
		"source": &"QBCatchSnap",
	},
	# Batch-2 contact clips (#737), looked up by path so a file that is not there yet is
	# just a missing clip. "ball_hand" clips are authored for the right hand and mirrored
	# at load for a left-handed player (the strip arm is the dominant hand).
	&"strip_swipe": {
		"path": "res://assets/animations/strip_swipe.glb",
		"source": &"StripSwipe",
		"ball_hand": true,
		"quick_fade": true,
	},
	&"hit_react": {
		"path": "res://assets/animations/hit_react.glb",
		"source": &"HitReact",
		"ball_hand": true,
	},
	# Batch-5 style stiff arm (#745): the stiff arm that tosses the defender, same length
	# and key frames as stiff_arm; the off arm is the mirror side for a left-hander.
	&"style_stiff_arm": {
		"path": "res://assets/animations/style_stiff_arm.glb",
		"source": &"StyleStiffArm",
		"ball_hand": true,
	},
	# Batch-3 upper taunts (#738), looked up by path like #737's. The ball arm is the
	# run carry (right hand) in both, so they mirror for a left-handed carrier.
	&"taunt_chest_thump": {
		"path": "res://assets/animations/taunt_chest_thump.glb",
		"source": &"TauntChestThump",
		"ball_hand": true,
	},
	&"taunt_ball_spin": {
		"path": "res://assets/animations/taunt_ball_spin.glb",
		"source": &"TauntBallSpin",
		"ball_hand": true,
	},
	# Batch-10 ball plays (#755), picked by BallPlayClips.
	&"qb_handoff": {
		"path": "res://assets/animations/qb_handoff.glb",
		"source": &"QBHandoff",
		"ball_hand": true,
		"quick_fade": true,
	},
	&"rb_take_handoff": {
		"path": "res://assets/animations/rb_take_handoff.glb",
		"source": &"RBTakeHandoff",
		"ball_hand": true,
		"quick_fade": true,
	},
	&"qb_pump_fake": {
		"path": "res://assets/animations/qb_pump_fake.glb",
		"source": &"QBPumpFake",
		"ball_hand": true,
		"quick_fade": true,
	},
	&"catch_over_shoulder": {
		"path": "res://assets/animations/catch_over_shoulder.glb",
		"source": &"CatchOverShoulder",
		"ball_hand": true,
	},
	&"catch_high": {
		"path": "res://assets/animations/catch_high.glb",
		"source": &"CatchHigh",
		"ball_hand": true,
	},
	&"drop_react": {
		"path": "res://assets/animations/drop_react.glb",
		"source": &"DropReact",
	},
}

static var _clip_cache: Dictionary = {}

var _active: StringName = &""
var _age_s := 0.0
var _length_s := 0.0


## Clip names in the order the tree's clip-select node lists them.
static func clip_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for key: Variant in CLIPS:
		names.append(key as StringName)
	names.sort()
	return names


## True when a pass should draw the receiver's hands now: it is within the clip's
## lead time of arriving (so the hands meet it at the clip's contact moment) and
## it lands close enough to this body to be his ball.
static func catch_should_start(time_left_s: float, landing_dist_m: float, t: UpperBodyTuning) -> bool:
	if t == null or time_left_s <= 0.0:
		return false
	return time_left_s <= t.catch_contact_s and landing_dist_m <= t.catch_trigger_radius_m


## The bone and every bone below it, as the animation tree's filter paths
## ("Armature/Skeleton3D:Spine"). `skeleton_path` is the skeleton's path from the
## animation player's root node. Empty when the bone does not exist.
static func filter_paths(skeleton: Skeleton3D, skeleton_path: String, root_bone: StringName) -> PackedStringArray:
	var paths := PackedStringArray()
	if skeleton == null:
		return paths
	var root := skeleton.find_bone(String(root_bone))
	if root < 0:
		return paths
	var todo: Array[int] = [root]
	while not todo.is_empty():
		var bone: int = todo.pop_back()
		paths.append("%s:%s" % [skeleton_path, skeleton.get_bone_name(bone)])
		for child in skeleton.get_bone_children(bone):
			todo.append(child)
	return paths


## The clip `clip_name` with its tracks pointed at `skeleton_path` (the clip file
## names them `Skeleton3D:<Bone>`). Null for an unknown clip or a file without it.
## With `mirror_table` set, a "ball_hand" clip comes back mirrored (ClipMirror, #632).
static func load_clip(clip_name: StringName, skeleton_path: String,
		mirror_table: BoneMirrorTable = null) -> Animation:
	if not CLIPS.has(clip_name):
		return null
	if not _clip_cache.has(clip_name):
		var entry: Dictionary = CLIPS[clip_name]
		var scene: PackedScene = null
		if entry.has("scene"):
			scene = entry["scene"] as PackedScene
		elif ResourceLoader.exists(String(entry.get("path", ""))):
			scene = load(String(entry["path"])) as PackedScene
		var source := entry["source"] as StringName
		var anim: Animation = null
		if scene != null:
			var root := scene.instantiate()
			var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap != null and ap.has_animation(source):
				anim = ap.get_animation(source).duplicate() as Animation
			root.free()
		_clip_cache[clip_name] = anim
	var cached := _clip_cache[clip_name] as Animation
	if cached == null:
		return null
	var out := cached.duplicate() as Animation
	for i in out.get_track_count():
		var path := String(out.track_get_path(i))
		if path.begins_with("Skeleton3D:"):
			out.track_set_path(i, NodePath(skeleton_path + ":" + path.get_slice(":", 1)))
	if mirror_table != null and CLIPS[clip_name].get("ball_hand", false):
		out = ClipMirror.mirror_animation(out, mirror_table)
	return out


## Starts `clip_name` (restarting it if it is already playing). False for a clip
## the layer does not have.
func play(clip_name: StringName, length_s: float) -> bool:
	if not CLIPS.has(clip_name):
		return false
	_active = clip_name
	_age_s = 0.0
	_length_s = maxf(length_s, 0.0)
	return true


func stop() -> void:
	_active = &""
	_age_s = 0.0


## The clip the arms are playing, or &"" when the layer is idle.
func active_clip() -> StringName:
	return _active


func is_playing() -> bool:
	return _active != &""


## Seconds into the active clip.
func age_s() -> float:
	return _age_s


## Moves the clock on; the layer goes idle when the clip has run its length.
func step(delta: float) -> void:
	if _active == &"":
		return
	_age_s += delta
	if _age_s >= _length_s:
		stop()
