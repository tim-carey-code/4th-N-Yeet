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
# Run motion (issue #287): on top of the clips this node leans, banks, bobs and
# sways itself, about the hips, so runners are not stiff and upright. Only this
# node's transform moves, never the body's collision or facing. How much depends
# on the run style the player's archetype picks (RunStyleTuning in the tuning
# data): heavy, agile or balanced.
#
# Wall jump sequence (#259): with no clip yet, the model is posed in code. During
# a wall run it leans out from the wall with its feet on it and bobs with each
# quick wall step; on the wall jump it stretches up and settles (the spring).
#
# Throw pose (#263): when the ball starts a throw's windup for this body the model
# leans back and turns the shoulders away from the throwing hand (the dominant
# hand, #262), snaps forward as the ball is released and settles. A cancelled
# throw (a sack) drops the pose. Procedural for now, like the wall sequence.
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
## The run motion last applied, for tests and the demo readout: forward lean and
## roll into a turn in radians (positive lean is forward; roll is negative when
## the top goes to the body's left), bounce in meters and shoulder twist.
var lean_rad := 0.0
var bank_rad := 0.0
var bob_m := 0.0
var sway_rad := 0.0
## The style in use (set from the controller's player data each frame).
var run_style: RunStyleTuning

var _sprint_clip: StringName = SPRINT
var _stride_phase := 0.0
var _amplitude := 0.0
var _last_speed := 0.0
var _last_yaw := 0.0
var _has_yaw := false
## Seconds since the last wall jump spring started; INF before the first.
var spring_age_s := INF

var _rest := Transform3D.IDENTITY
## The throw being drawn (#263): the windup's length and age while winding up, and
## seconds since the release; INF when not.
var _windup_s := 0.0
var _windup_age_s := INF
var _release_age_s := INF
var _watched_ball: Ball
## The throw pose last computed, composed in _write_transform().
var _throw_pose := Transform3D.IDENTITY
## The wall run or spring pose last computed (identity when neither), composed
## with the run motion in _write_transform().
var _wall_pose := Transform3D.IDENTITY


func _ready() -> void:
	for e in tuning.validate():
		push_error("PlayerVisual: invalid tuning: %s" % e)
	if controller == null:
		controller = get_parent() as PlayerController
	_refresh_style()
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
	_watch_ball()
	_step_throw(delta)
	_apply_wall_pose()
	var down := controller.carrier_moves.state == CarrierMoves.State.DIVE
	var airborne := controller.is_airborne() or controller.is_wall_catching()
	_refresh_style()
	apply(controller.get_speed(), airborne, down)
	# The wall run has its own lean, so the run motion eases out during it.
	step_motion(delta, controller.get_speed(), _yaw_rate(delta),
			airborne or controller.is_wall_running(), down)


## Follows the controller's ball for its throw signals (the ball is handed to the
## body after this node is ready, so look each frame).
func _watch_ball() -> void:
	var ball := controller.ball
	if ball == _watched_ball:
		return
	if is_instance_valid(_watched_ball):
		_watched_ball.throw_started.disconnect(_on_throw_started)
		_watched_ball.throw_released.disconnect(_on_throw_released)
		_watched_ball.throw_cancelled.disconnect(_on_throw_cancelled)
	_watched_ball = ball if is_instance_valid(ball) else null
	if _watched_ball != null:
		_watched_ball.throw_started.connect(_on_throw_started)
		_watched_ball.throw_released.connect(_on_throw_released)
		_watched_ball.throw_cancelled.connect(_on_throw_cancelled)


func _is_me(thrower: Node3D) -> bool:
	return thrower != null and (thrower == controller or thrower.get_parent() == controller)


func _on_throw_started(thrower: Node3D, windup_s: float) -> void:
	if _is_me(thrower):
		_windup_s = windup_s
		_windup_age_s = 0.0
		_release_age_s = INF


func _on_throw_released(thrower: Node3D) -> void:
	if _is_me(thrower):
		_windup_age_s = INF
		_release_age_s = 0.0


func _on_throw_cancelled(thrower: Node3D) -> void:
	if _is_me(thrower):
		_windup_age_s = INF
		_release_age_s = INF


## True while this body winds up a throw (the throw animation's first half).
func is_winding_up() -> bool:
	return _windup_age_s < INF


## True from the release until the follow-through has settled.
func is_following_through() -> bool:
	return _release_age_s < tuning.throw_follow_s


func _step_throw(delta: float) -> void:
	if _windup_age_s < INF:
		_windup_age_s += delta
	if _release_age_s < INF:
		_release_age_s += delta
	var share := clampf(_windup_age_s / _windup_s, 0.0, 1.0) if is_winding_up() and _windup_s > 0.0 else 0.0
	var left := controller.player_data != null and controller.player_data.dominant_hand == PlayerData.Hand.LEFT
	_throw_pose = throw_pose(share, _release_age_s, left, tuning)


## The throw pose about the hips: windup_share 0 to 1 through the windup, then
## seconds since the release (INF if none yet). Leans back and turns away from
## the throwing hand in the windup, snaps forward at the release and settles.
## Identity when idle. A left-handed thrower is the mirror image.
static func throw_pose(windup_share: float, since_release_s: float, left_handed: bool,
		t: PlayerVisualTuning) -> Transform3D:
	var lean := 0.0
	var twist := 0.0
	if since_release_s < t.throw_follow_s:
		var k := 1.0 - since_release_s / t.throw_follow_s
		lean = deg_to_rad(t.throw_follow_deg) * k
		# The chest swings through toward the target, half the windup's turn.
		twist = -deg_to_rad(t.throw_twist_deg) * k * 0.5
	elif windup_share > 0.0:
		var eased := windup_share * windup_share * (3.0 - 2.0 * windup_share)
		lean = -deg_to_rad(t.throw_lean_back_deg) * eased
		twist = deg_to_rad(t.throw_twist_deg) * eased
	else:
		return Transform3D.IDENTITY
	# Facing +Z, a positive turn about Y swings the chest toward the body's left:
	# a right-hander cocks the arm back by turning the other way.
	if not left_handed:
		twist = -twist
	var basis := Basis.from_euler(Vector3(lean, twist, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot)


## Works out the wall run and spring pose. step_motion() then writes it, composed
## with the run motion, on top of the model's rest transform.
func _apply_wall_pose() -> void:
	_wall_pose = Transform3D.IDENTITY
	if controller.is_wall_running():
		var away := controller.global_basis.inverse() * controller.wall_moves.wall_normal
		_wall_pose = wall_run_pose(away, controller.wall_moves.wall_run_time(), tuning)
	elif spring_age_s < tuning.spring_s:
		_wall_pose = spring_pose(spring_age_s, tuning)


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
	if speed > 0.0 and not airborne and run_style != null:
		# The style's cadence nudges the stride rate (heavy steps slower, agile
		# faster), inside the same limits as the speed match.
		time_scale = clampf(time_scale * run_style.cadence_scale, tuning.min_time_scale, tuning.max_time_scale)
	if animation_tree != null:
		animation_tree.set(BLEND_PARAM, blend_position)
		animation_tree.set(SCALE_PARAM, time_scale)


## Moves the run motion one step: lean from speed and acceleration, roll into a
## turn from the turn rate (radians per second, positive turning left), and a
## stride bounce and shoulder twist that follow the clip's pace. All of it
## builds up fast and settles slower, and eases to nothing standing, in the air
## or diving. Public so tests can drive it.
func step_motion(delta: float, speed_mps: float, yaw_rate: float, airborne: bool, down: bool) -> void:
	var style := run_style if run_style != null else tuning.balanced_style
	if delta <= 0.0 or style == null:
		return
	var moving := not airborne and not down
	var speed_share := clampf(speed_mps / tuning.sprint_speed_mps, 0.0, 1.0) if moving else 0.0
	var accel := (speed_mps - _last_speed) / delta if moving else 0.0
	_last_speed = speed_mps
	var max_lean := deg_to_rad(style.max_lean_deg)
	var lean_goal := clampf(deg_to_rad(style.lean_deg_at_sprint) * speed_share \
			+ deg_to_rad(style.accel_lean_deg_per_mps2) * accel, -max_lean * 0.5, max_lean)
	var max_bank := deg_to_rad(style.max_bank_deg)
	var bank_goal := clampf(-yaw_rate * deg_to_rad(style.bank_deg_per_rad_s) * speed_share,
			-max_bank, max_bank)
	lean_rad = _ease(lean_rad, lean_goal, delta)
	bank_rad = _ease(bank_rad, bank_goal, delta)
	_amplitude = _ease(_amplitude, speed_share, delta)
	if moving:
		_stride_phase = fposmod(_stride_phase + TAU * tuning.stride_hz * maxf(time_scale, 0.0) * delta, TAU * 2.0)
	bob_m = style.bob_m * _amplitude * 0.5 * (1.0 - cos(_stride_phase))
	sway_rad = deg_to_rad(style.sway_deg) * _amplitude * sin(_stride_phase * 0.5)
	_write_transform()


## The run style for an archetype (a PlayerData.Archetype value; -1 for a body
## with no player data): heavy, agile, or balanced for everyone else.
static func style_for(archetype: int, t: PlayerVisualTuning) -> RunStyleTuning:
	if archetype >= 0 and t.heavy_archetypes.has(archetype):
		return t.heavy_style
	if archetype >= 0 and t.agile_archetypes.has(archetype):
		return t.agile_style
	return t.balanced_style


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


## Picks the run style from the controller's player data, and swaps the sprint
## clip in the tree when the style names one the model has.
func _refresh_style() -> void:
	var data := controller.player_data if controller != null else null
	run_style = style_for(data.archetype if data != null else -1, tuning)
	var wanted := SPRINT
	if run_style != null and run_style.sprint_clip != &"" and animation_player != null \
			and animation_player.has_animation(run_style.sprint_clip):
		wanted = run_style.sprint_clip
	if wanted != _sprint_clip:
		_sprint_clip = wanted
		if animation_tree != null:
			animation_tree.tree_root = _build_tree()


## Turn rate of the body's facing in radians per second, leaving out a carrier
## move's spin (a spin is not a cut).
func _yaw_rate(delta: float) -> float:
	var yaw := controller.rotation.y - controller.carrier_moves.spin_angle()
	var rate := 0.0
	if _has_yaw and delta > 0.0:
		rate = wrapf(yaw - _last_yaw, -PI, PI) / delta
	_last_yaw = yaw
	_has_yaw = true
	return rate


## Eases toward a goal: fast when the value grows, slower when it settles.
func _ease(current: float, goal: float, delta: float) -> float:
	var hz := tuning.motion_attack_hz if absf(goal) > absf(current) else tuning.motion_release_hz
	return lerpf(current, goal, 1.0 - exp(-hz * delta))


## Leans and rolls about the hips, twists the shoulders and bounces the body,
## then puts the wall pose (#259) and the model's rest transform around it.
func _write_transform() -> void:
	var rotation_basis := Basis.from_euler(Vector3(lean_rad, sway_rad, bank_rad))
	var pivot := Vector3(0.0, tuning.pivot_height_m, 0.0)
	var motion := Transform3D(rotation_basis, pivot - rotation_basis * pivot + Vector3(0.0, bob_m, 0.0))
	transform = _wall_pose * _throw_pose * motion * _rest


func _build_tree() -> AnimationNodeBlendTree:
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0.0
	space.max_space = tuning.sprint_speed_mps
	space.snap = 0.01
	space.add_blend_point(_clip(IDLE), 0.0, -1, IDLE)
	space.add_blend_point(_clip(JOG), tuning.jog_speed_mps, -1, JOG)
	space.add_blend_point(_clip(_sprint_clip), tuning.sprint_speed_mps, -1, SPRINT)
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
