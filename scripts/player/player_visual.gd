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
#
# Wall jump sequence (#259): with no clip yet, the model is posed in code. During
# a wall run it leans out from the wall with its feet on it and bobs with each
# quick wall step; on the wall jump it stretches up and settles (the spring).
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
## Seconds since the last wall jump spring started; INF before the first.
var spring_age_s := INF

var _rest := Transform3D.IDENTITY


func _ready() -> void:
	for e in tuning.validate():
		push_error("PlayerVisual: invalid tuning: %s" % e)
	if controller == null:
		controller = get_parent() as PlayerController
	_rest = transform
	if controller != null:
		controller.wall_jumped.connect(func() -> void: spring_age_s = 0.0)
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


func _physics_process(delta: float) -> void:
	if controller == null:
		return
	spring_age_s += delta
	_apply_wall_pose()
	var down := controller.carrier_moves.state == CarrierMoves.State.DIVE
	apply(controller.get_speed(), controller.is_airborne() or controller.is_wall_catching(), down)


## The wall run and spring pose on top of the model's rest transform.
func _apply_wall_pose() -> void:
	var pose := Transform3D.IDENTITY
	if controller.is_wall_running():
		var away := controller.global_basis.inverse() * controller.wall_moves.wall_normal
		pose = wall_run_pose(away, controller.wall_moves.wall_run_time(), tuning)
	elif spring_age_s < tuning.spring_s:
		pose = spring_pose(spring_age_s, tuning)
	transform = pose * _rest


## Pose while wall running: the body leans out from the wall (away_local is the
## wall's normal in the body's own axes, pointing away from the wall) with the
## feet planted on it, and bobs once per step.
static func wall_run_pose(away_local: Vector3, run_time_s: float, t: PlayerVisualTuning) -> Transform3D:
	var lean_to := Vector3(away_local.x, 0.0, away_local.z)
	var basis := Basis.IDENTITY
	if lean_to.length_squared() > 0.000001:
		var axis := Vector3.UP.cross(lean_to.normalized())
		basis = Basis(axis, deg_to_rad(t.wall_lean_deg))
	var bob := absf(sin(run_time_s * t.wall_step_hz * PI)) * t.wall_step_bob_m
	return Transform3D(basis, Vector3.UP * bob)


## Pose just after the spring off the wall: stretched up, settling back to 1.
static func spring_pose(age_s: float, t: PlayerVisualTuning) -> Transform3D:
	var left := clampf(1.0 - age_s / t.spring_s, 0.0, 1.0)
	return Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 1.0 + t.spring_stretch * left, 1.0)), Vector3.ZERO)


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
