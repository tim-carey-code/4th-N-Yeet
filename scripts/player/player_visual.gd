# Character model that follows a PlayerController (issue #124). Visual only:
# collision, tackles and the ball keep using the capsule shape. The controller
# already turns the whole body to face the move direction, so this node only
# drives the animations from speed and state.
#
# Animation: an AnimationTree with one blend space (Idle_A, Jog, Sprint by
# speed in m/s) feeding a time scale. The time scale matches the clip's stride
# to the real ground speed so planted feet do not slide. While airborne the
# time scale is 0 and the pose is held; a diving or downed player drops to idle.
# There are no jump or tackled clips yet (follow-up work), these are stand-ins.
class_name PlayerVisual
extends Node3D

const DEFAULT_TUNING := preload("res://data/players/player_visual_tuning.tres")
const IDLE := &"Idle_A"
const JOG := &"Jog"
const SPRINT := &"Sprint"
const BLEND_PARAM := "parameters/locomotion/blend_position"
const SCALE_PARAM := "parameters/time_scale/scale"

@export var tuning: PlayerVisualTuning = DEFAULT_TUNING
## The body this follows. Left empty, the parent node is used.
@export var controller: PlayerController

var animation_player: AnimationPlayer
var animation_tree: AnimationTree

## The values last sent to the tree, for tests and the demo readout.
var blend_position := 0.0
var time_scale := 1.0


func _ready() -> void:
	for e in tuning.validate():
		push_error("PlayerVisual: invalid tuning: %s" % e)
	if controller == null:
		controller = get_parent() as PlayerController
	animation_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation_player == null:
		push_error("PlayerVisual: model has no AnimationPlayer")
		return
	animation_tree = AnimationTree.new()
	animation_tree.name = "AnimationTree"
	add_child(animation_tree)
	animation_tree.anim_player = animation_tree.get_path_to(animation_player)
	animation_tree.tree_root = _build_tree()
	animation_tree.active = true
	apply(0.0, false, false)


func _physics_process(_delta: float) -> void:
	if controller == null:
		return
	var down := controller.carrier_moves.state == CarrierMoves.State.DIVE
	apply(controller.get_speed(), controller.is_airborne() or controller.is_wall_catching(), down)


## Sends one frame of state to the animation tree. Public so tests can drive it.
func apply(speed_mps: float, airborne: bool, down: bool) -> void:
	var speed := 0.0 if down else maxf(speed_mps, 0.0)
	blend_position = speed
	time_scale = 0.0 if airborne else scale_for_speed(speed, tuning)
	if animation_tree != null:
		animation_tree.set(BLEND_PARAM, blend_position)
		animation_tree.set(SCALE_PARAM, time_scale)


## Playback rate that keeps planted feet still at this ground speed. Idle plays at
## normal rate; the faster the player runs, the more the rate follows speed.
static func scale_for_speed(speed_mps: float, t: PlayerVisualTuning) -> float:
	if speed_mps <= 0.0:
		return 1.0
	var reference := t.jog_speed_mps
	var run_share := clampf(speed_mps / t.jog_speed_mps, 0.0, 1.0)
	if speed_mps > t.jog_speed_mps:
		var sprint_share := clampf((speed_mps - t.jog_speed_mps) / (t.sprint_speed_mps - t.jog_speed_mps), 0.0, 1.0)
		reference = lerpf(t.jog_speed_mps, t.sprint_speed_mps, sprint_share)
		run_share = 1.0
	var matched := clampf(speed_mps / reference, t.min_time_scale, t.max_time_scale)
	return lerpf(1.0, matched, run_share)


func _build_tree() -> AnimationNodeBlendTree:
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0.0
	space.max_space = tuning.sprint_speed_mps
	space.snap = 0.01
	space.add_blend_point(_clip(IDLE), 0.0, -1, IDLE)
	space.add_blend_point(_clip(JOG), tuning.jog_speed_mps, -1, JOG)
	space.add_blend_point(_clip(SPRINT), tuning.sprint_speed_mps, -1, SPRINT)
	var scale_node := AnimationNodeTimeScale.new()
	var root := AnimationNodeBlendTree.new()
	root.add_node(&"locomotion", space)
	root.add_node(&"time_scale", scale_node)
	root.connect_node(&"time_scale", 0, &"locomotion")
	root.connect_node(&"output", 0, &"time_scale")
	return root


func _clip(clip_name: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node
