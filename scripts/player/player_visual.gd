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
#
# Action poses (#288): dive layout (horizontal lunge near the turf while
# CarrierMoves.State.DIVE is active), tackle / big-hit / dive-tackle lunges,
# strip-ball swipe, and brief carrier hit-react recoil on Tackle signals.
class_name PlayerVisual
extends Node3D

## Active procedural action pose (#288).
## Style trick throws (#388): chosen from where the pass is going.
enum Trick { NONE, BEHIND_BACK, THROUGH_LEGS }

enum Action { NONE, DIVE, TACKLE, BIG_HIT, DIVE_TACKLE, STRIP, HIT_REACT, BIG_HIT_REACT,
		DIVE_CATCH, LAYOUT_CATCH, WALL_REACH }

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
## Where the throw being drawn is going (#388): the flat yaw to the target in the
## body's own axes, and the trick throw if the Style modifier was held.
var _aim_yaw := 0.0
var _trick := Trick.NONE
var _windup_age_s := INF
var _release_age_s := INF
var _watched_ball: Ball
var _watched_tackle: Tackle
## The throw pose last computed, composed in _write_transform().
var _throw_pose := Transform3D.IDENTITY
## The wall run or spring pose last computed (identity when neither), composed
## with the run motion in _write_transform().
var _wall_pose := Transform3D.IDENTITY
## Current one-shot action (#288) and seconds elapsed since it started.
var _action: Action = Action.NONE
var _action_age_s := INF
## Where a catch motion (#390) reaches, as a flat world direction toward the ball
## (read each frame in the body's own axes, as the body turns).
var _action_world_dir := Vector3.ZERO
## A wall catch fires wall_caught then caught: the second must not replace it.
var _wall_catch_pending := false
## Smooth 0..1 blend for a carrier dive (CarrierMoves.State.DIVE).
var _dive_blend := 0.0
## Turf slide after a dive (#389): seconds since the dive ended, INF when none.
var _slide_age_s := INF
var _was_diving := false
## The wall just kicked off, in world space (#392), so the kick-off pose can tip
## and shift the body away from it while the body turns.
var _spring_wall_normal := Vector3.ZERO
## Action pose last computed, composed in _write_transform().
var _action_pose := Transform3D.IDENTITY


func _ready() -> void:
	for e in tuning.validate():
		push_error("PlayerVisual: invalid tuning: %s" % e)
	if controller == null:
		controller = get_parent() as PlayerController
	_refresh_style()
	_rest = transform
	if controller != null:
		controller.wall_jumped.connect(_on_wall_jumped)
		controller.jumped.connect(_on_jumped)
		controller.swatted.connect(_on_swatted)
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


func _exit_tree() -> void:
	_unwatch_ball()
	if is_instance_valid(_watched_tackle):
		_watched_tackle.tackle_attempted.disconnect(_on_tackle_attempted)
		_watched_tackle.strip_attempted.disconnect(_on_strip_attempted)
		_watched_tackle.tackle_resolved.disconnect(_on_tackle_resolved)
	_watched_tackle = null


func _physics_process(delta: float) -> void:
	if controller == null:
		return
	spring_age_s += delta
	_watch_ball()
	_watch_tackle()
	_step_throw(delta)
	_apply_wall_pose()
	var down := controller.carrier_moves.state == CarrierMoves.State.DIVE
	_step_action(delta, down)
	var airborne := controller.is_airborne() or controller.is_wall_catching()
	_refresh_style()
	apply(controller.get_speed(), airborne, down)
	# The wall run and action poses have their own lean, so run motion eases out.
	step_motion(delta, controller.get_speed(), _yaw_rate(delta),
			airborne or controller.is_wall_running(), down or is_in_action())


## Follows the controller's ball for its throw signals (the ball is handed to the
## body after this node is ready, so look each frame).
func _watch_ball() -> void:
	var ball := controller.ball
	if ball == _watched_ball:
		return
	_unwatch_ball()
	_watched_ball = ball if is_instance_valid(ball) else null
	if _watched_ball != null:
		for pair in _ball_signals(_watched_ball):
			(pair[0] as Signal).connect(pair[1])


func _unwatch_ball() -> void:
	if is_instance_valid(_watched_ball):
		for pair in _ball_signals(_watched_ball):
			if (pair[0] as Signal).is_connected(pair[1]):
				(pair[0] as Signal).disconnect(pair[1])
	_watched_ball = null


## The ball signals this node listens to: [signal, handler] pairs.
func _ball_signals(ball: Ball) -> Array:
	return [
		[ball.throw_started, _on_throw_started], [ball.throw_aimed, _on_throw_aimed],
		[ball.throw_released, _on_throw_released], [ball.throw_cancelled, _on_throw_cancelled],
		[ball.caught, _on_caught], [ball.wall_caught, _on_wall_caught],
		[ball.intercepted, _on_intercepted],
	]


## A press of Jump with a pass coming (the catch press) lays the body out toward
## where the ball will arrive (#390). A wall catch plants instead, and a jump
## with no pass is no catch.
func _on_jumped() -> void:
	if controller.pass_incoming() and not controller.is_wall_catching():
		_play_catch(Action.DIVE_CATCH, _incoming_direction())


## A defender's swat leaps for the ball the same way (#390).
func _on_swatted() -> void:
	_play_catch(Action.DIVE_CATCH, _incoming_direction())


func _on_wall_caught(catcher: BallCatcher) -> void:
	if _is_me(catcher):
		_wall_catch_pending = true
		_play_catch(Action.WALL_REACH, -controller.wall_moves.wall_normal)


func _on_caught(catcher: BallCatcher) -> void:
	_on_ball_taken(catcher)


func _on_intercepted(catcher: BallCatcher) -> void:
	_on_ball_taken(catcher)


## A catch near the edge of the catch radius stretches toward the ball (#390).
func _on_ball_taken(catcher: BallCatcher) -> void:
	if not _is_me(catcher):
		return
	if _wall_catch_pending:
		_wall_catch_pending = false
		return
	if _watched_ball == null or _watched_ball.tuning == null:
		return
	var to_ball := _watched_ball.global_position - controller.global_position
	to_ball.y = 0.0
	if is_layout_catch(to_ball.length(), _watched_ball.tuning.catch_radius_m, tuning):
		_play_catch(Action.LAYOUT_CATCH, to_ball)


## True when a catch this far (flat meters) from the catcher is a stretch: past
## catch_layout_share of the catch radius.
static func is_layout_catch(distance_m: float, catch_radius_m: float, t: PlayerVisualTuning) -> bool:
	return distance_m > catch_radius_m * t.catch_layout_share


## The flat direction from the body to where the incoming pass comes down.
func _incoming_direction() -> Vector3:
	var ball := controller.incoming_ball
	if not is_instance_valid(ball):
		return Vector3.ZERO
	var at := ball.position_in(ball.flight_time_left()) - controller.global_position
	at.y = 0.0
	return at


func _play_catch(action: Action, world_dir: Vector3) -> void:
	var flat := Vector3(world_dir.x, 0.0, world_dir.z)
	_action_world_dir = flat.normalized() if flat.length_squared() > 0.0001 else controller.global_basis.z
	play_action(action)


## Follows the controller's tackle node for tackle, strip and hit-react cues (#288).
func _watch_tackle() -> void:
	var tackle := controller.tackle
	if tackle == _watched_tackle:
		return
	if is_instance_valid(_watched_tackle):
		_watched_tackle.tackle_attempted.disconnect(_on_tackle_attempted)
		_watched_tackle.strip_attempted.disconnect(_on_strip_attempted)
		_watched_tackle.tackle_resolved.disconnect(_on_tackle_resolved)
	_watched_tackle = tackle if is_instance_valid(tackle) else null
	if _watched_tackle != null:
		_watched_tackle.tackle_attempted.connect(_on_tackle_attempted)
		_watched_tackle.strip_attempted.connect(_on_strip_attempted)
		_watched_tackle.tackle_resolved.connect(_on_tackle_resolved)


func _on_tackle_attempted(_carrier: Node3D, tackler: Node3D, attempt: int) -> void:
	if not _is_me(tackler):
		return
	match attempt:
		Tackle.Attempt.BIG_HIT:
			play_action(Action.BIG_HIT)
		Tackle.Attempt.DIVE:
			play_action(Action.DIVE_TACKLE)
		_:
			play_action(Action.TACKLE)


func _on_strip_attempted(_carrier: Node3D, tackler: Node3D) -> void:
	if _is_me(tackler):
		play_action(Action.STRIP)


func _on_tackle_resolved(carrier: Node3D, _tackler: Node3D, outcome: int) -> void:
	if not _is_me(carrier):
		return
	if outcome == Tackle.Outcome.BIG_HIT:
		play_action(Action.BIG_HIT_REACT)
	elif outcome in [Tackle.Outcome.STUMBLE, Tackle.Outcome.WRAP, Tackle.Outcome.FUMBLE]:
		play_action(Action.HIT_REACT)


## Triggers a one-shot action motion (#288). Public so tests can drive it.
func play_action(action: Action) -> void:
	_action = action
	_action_age_s = 0.0 if action != Action.NONE else INF


## The action currently driving the pose (DIVE takes priority while diving).
func current_action() -> Action:
	if _dive_blend > 0.01 or _slide_age_s < tuning.dive_slide_s:
		return Action.DIVE
	return _action


func is_in_action() -> bool:
	return current_action() != Action.NONE


func _step_action(delta: float, diving: bool) -> void:
	_dive_blend = _ease(_dive_blend, 1.0 if diving else 0.0, delta)
	if not diving and _dive_blend < 0.005:
		_dive_blend = 0.0
	# The turf slide (#389) starts the moment the dive ends and holds the layout.
	if diving:
		_slide_age_s = INF
	elif _was_diving:
		_slide_age_s = 0.0
	elif _slide_age_s < INF:
		_slide_age_s += delta
	_was_diving = diving
	if _action != Action.NONE:
		_action_age_s += delta
		if _action_age_s >= _action_duration(_action):
			_action = Action.NONE
			_action_age_s = INF
	var left := controller != null and controller.player_data != null \
			and controller.player_data.dominant_hand == PlayerData.Hand.LEFT
	var layout := maxf(_dive_blend, slide_blend(_slide_age_s, tuning))
	if layout > 0.0:
		_action_pose = dive_pose(layout, tuning)
	else:
		match _action:
			Action.TACKLE:
				_action_pose = tackle_pose(_action_age_s, Tackle.Attempt.WRAP, tuning)
			Action.BIG_HIT:
				_action_pose = tackle_pose(_action_age_s, Tackle.Attempt.BIG_HIT, tuning)
			Action.DIVE_TACKLE:
				_action_pose = tackle_pose(_action_age_s, Tackle.Attempt.DIVE, tuning)
			Action.STRIP:
				_action_pose = strip_pose(_action_age_s, left, tuning)
			Action.HIT_REACT:
				_action_pose = hit_react_pose(_action_age_s, false, tuning)
			Action.BIG_HIT_REACT:
				_action_pose = hit_react_pose(_action_age_s, true, tuning)
			Action.DIVE_CATCH, Action.LAYOUT_CATCH, Action.WALL_REACH:
				var local := controller.global_basis.inverse() * _action_world_dir
				match _action:
					Action.DIVE_CATCH:
						_action_pose = dive_catch_pose(_action_age_s, local, tuning)
					Action.LAYOUT_CATCH:
						_action_pose = layout_catch_pose(_action_age_s, local, tuning)
					_:
						_action_pose = wall_reach_pose(_action_age_s, local, tuning)
			_:
				_action_pose = Transform3D.IDENTITY


func _action_duration(action: Action) -> float:
	match action:
		Action.TACKLE, Action.BIG_HIT, Action.DIVE_TACKLE:
			return tuning.tackle_lunge_s
		Action.STRIP:
			return tuning.strip_swipe_s
		Action.HIT_REACT, Action.BIG_HIT_REACT:
			return tuning.hit_react_s
		Action.DIVE_CATCH:
			return tuning.catch_dive_s
		Action.LAYOUT_CATCH:
			return tuning.catch_layout_s
		Action.WALL_REACH:
			return tuning.wall_reach_s
	return 0.0


## Envelope that snaps to 1.0 in the first quarter of `duration_s` and settles
## smoothly back to 0.0 over the remaining three quarters.
static func _action_envelope(age_s: float, duration_s: float) -> float:
	if age_s < 0.0 or duration_s <= 0.0 or age_s >= duration_s:
		return 0.0
	var t := age_s / duration_s
	if t < 0.25:
		var u := t / 0.25
		return u * u * (3.0 - 2.0 * u)
	var u := 1.0 - (t - 0.25) / 0.75
	return u * u * (3.0 - 2.0 * u)


## Horizontal dive layout (#288): pitches forward close to the turf as blend goes
## from 0 to 1, and settles upright as blend returns to 0.
static func dive_pose(blend: float, t: PlayerVisualTuning) -> Transform3D:
	var k := clampf(blend, 0.0, 1.0)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var basis := Basis.from_euler(Vector3(deg_to_rad(t.dive_pitch_deg) * k, 0.0, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	var shift := Vector3(0.0, -t.dive_drop_m * k, t.dive_reach_m * k)
	return Transform3D(basis, pivot - basis * pivot + shift)


## How much of the dive layout is still held while the body skids to a stop after
## a dive (#389): 1 at the landing, easing to 0 over dive_slide_s.
static func slide_blend(age_s: float, t: PlayerVisualTuning) -> float:
	if t.dive_slide_s <= 0.0 or age_s < 0.0 or age_s >= t.dive_slide_s:
		return 0.0
	var u := 1.0 - age_s / t.dive_slide_s
	return u * u * (3.0 - 2.0 * u)


## Diving catch (#390): the body turns toward the ball (`to_ball_local`, a flat
## direction in the body's own axes, facing +Z) by up to catch_dive_turn_max_deg and
## lays out head first like a dive, snapping out in the first quarter and settling.
static func dive_catch_pose(age_s: float, to_ball_local: Vector3, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.catch_dive_s)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var limit := deg_to_rad(t.catch_dive_turn_max_deg)
	var yaw := clampf(atan2(to_ball_local.x, to_ball_local.z), -limit, limit) if to_ball_local.length_squared() > 0.0001 else 0.0
	var basis := Basis.from_euler(Vector3(deg_to_rad(t.catch_dive_pitch_deg) * k, yaw * k, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	var reach := basis * Vector3(0.0, 0.0, t.catch_dive_reach_m * k)
	return Transform3D(basis, pivot - basis * pivot + reach + Vector3(0.0, -t.catch_dive_drop_m * k, 0.0))


## Layout extension (#390): a stretch toward the ball. The body leans and reaches
## toward `to_ball_local` (flat, in the body's axes) and settles back.
static func layout_catch_pose(age_s: float, to_ball_local: Vector3, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.catch_layout_s)
	var dir := Vector3(to_ball_local.x, 0.0, to_ball_local.z)
	if k <= 0.0 or dir.length_squared() < 0.0001:
		return Transform3D.IDENTITY
	dir = dir.normalized()
	var basis := Basis(Vector3.UP.cross(dir), deg_to_rad(t.catch_layout_deg) * k)
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + dir * t.catch_layout_reach_m * k)


## Wall catch plant (#390): leans into the wall (`to_wall_local`, the way the
## ball is reached, flat in the body's axes) and stretches up for the ball.
static func wall_reach_pose(age_s: float, to_wall_local: Vector3, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.wall_reach_s)
	var dir := Vector3(to_wall_local.x, 0.0, to_wall_local.z)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var basis := Basis.IDENTITY.scaled(Vector3(1.0, 1.0 + t.wall_reach_stretch * k, 1.0))
	if dir.length_squared() >= 0.0001:
		basis = Basis(Vector3.UP.cross(dir.normalized()), deg_to_rad(t.wall_reach_lean_deg) * k) * basis
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot)


## Tackle, big-hit or dive-tackle lunge (#288).
static func tackle_pose(age_s: float, attempt: int, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.tackle_lunge_s)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var pitch_deg := t.tackle_pitch_deg
	var lunge_m := t.tackle_lunge_m
	var drop_m := 0.12
	var twist_deg := 0.0
	if attempt == Tackle.Attempt.BIG_HIT:
		pitch_deg = t.big_hit_pitch_deg
		lunge_m = t.big_hit_lunge_m
		drop_m = 0.18
		twist_deg = 16.0
	elif attempt == Tackle.Attempt.DIVE:
		pitch_deg = t.dive_pitch_deg
		lunge_m = t.big_hit_lunge_m
		drop_m = t.dive_drop_m
	var basis := Basis.from_euler(Vector3(deg_to_rad(pitch_deg) * k, deg_to_rad(twist_deg) * k, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, -drop_m * k, lunge_m * k))


## Strip-ball swipe (#288): forward lean + torso twist into the dominant-hand swipe.
static func strip_pose(age_s: float, left_handed: bool, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.strip_swipe_s)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var twist := deg_to_rad(t.strip_twist_deg) * k
	if left_handed:
		twist = -twist
	var basis := Basis.from_euler(Vector3(deg_to_rad(t.strip_pitch_deg) * k, twist, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, 0.0, t.strip_reach_m * k))


## Brief backward recoil when the carrier takes a hit or stumble (#288).
static func hit_react_pose(age_s: float, heavy: bool, t: PlayerVisualTuning) -> Transform3D:
	var k := _action_envelope(age_s, t.hit_react_s)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var pitch := -deg_to_rad(t.big_hit_react_pitch_deg if heavy else t.hit_react_pitch_deg) * k
	var back_m := (-0.25 if heavy else -0.15) * k
	var basis := Basis.from_euler(Vector3(pitch, 0.0, 0.0))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, 0.0, back_m))


func _is_me(thrower: Node3D) -> bool:
	return thrower != null and (thrower == controller or thrower.get_parent() == controller)


func _on_throw_started(thrower: Node3D, windup_s: float) -> void:
	if _is_me(thrower):
		_windup_s = windup_s
		_windup_age_s = 0.0
		_release_age_s = INF
		_aim_yaw = 0.0
		_trick = Trick.NONE


## The throw's target and Style modifier (#388): turn toward it and pick the trick.
func _on_throw_aimed(thrower: Node3D, aim: Vector3, style: bool) -> void:
	if not _is_me(thrower) or controller == null:
		return
	var local := controller.global_basis.inverse() * aim
	local.y = 0.0
	if local.length_squared() > 0.0001:
		_aim_yaw = atan2(local.x, local.z)
	var left := controller.player_data != null and controller.player_data.dominant_hand == PlayerData.Hand.LEFT
	_trick = trick_for(local, left) if style else Trick.NONE


## The trick a Style throw uses (#388), from the target in the body's own axes
## (facing +Z, so the right hand is on the -X side): a target on the throwing
## hand's side is thrown through the legs, one across the body behind the back.
static func trick_for(aim_local: Vector3, left_handed: bool) -> Trick:
	var throwing_side := 1.0 if left_handed else -1.0
	return Trick.THROUGH_LEGS if aim_local.x * throwing_side >= 0.0 else Trick.BEHIND_BACK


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
	_throw_pose = throw_pose(share, _release_age_s, left, tuning, _aim_yaw, _trick)


## The throw pose about the hips (#263, #388): windup_share 0 to 1 through the
## windup, then seconds since the release (INF if none yet). In the first
## throw_plant_share of the windup the body plants and turns its front shoulder
## toward the target (aim_yaw, the yaw to it in the body's axes); the rest cocks
## the arm back with the elbow up by the ear (lean back, turn away from the
## throwing hand, roll). The release whips forward and follows through, settling
## over throw_follow_s. A Style `trick` swaps the cock: behind-the-back wraps the
## chest and rolls hard, through-the-legs folds forward. Identity when idle. A
## left-handed thrower is the mirror image.
static func throw_pose(windup_share: float, since_release_s: float, left_handed: bool,
		t: PlayerVisualTuning, aim_yaw := 0.0, trick := Trick.NONE) -> Transform3D:
	var aim_turn := clampf(aim_yaw, -deg_to_rad(t.throw_aim_max_deg), deg_to_rad(t.throw_aim_max_deg)) \
			* t.throw_aim_share
	var lean := 0.0
	var twist := 0.0
	var roll := 0.0
	var turn := 0.0
	if since_release_s < t.throw_follow_s:
		var k := 1.0 - since_release_s / t.throw_follow_s
		lean = deg_to_rad(t.throw_follow_deg) * k
		# The chest swings through toward the target, half the windup's turn.
		twist = -deg_to_rad(t.throw_twist_deg) * k * 0.5
		turn = aim_turn * k
	elif windup_share > 0.0:
		var plant := _smooth(windup_share / t.throw_plant_share)
		var cock := _smooth((windup_share - t.throw_plant_share) / (1.0 - t.throw_plant_share))
		turn = aim_turn * plant
		match trick:
			Trick.BEHIND_BACK:
				lean = -deg_to_rad(t.throw_lean_back_deg) * 0.5 * cock
				twist = deg_to_rad(t.behind_back_twist_deg) * cock
				roll = deg_to_rad(t.behind_back_roll_deg) * cock
			Trick.THROUGH_LEGS:
				lean = deg_to_rad(t.through_legs_pitch_deg) * cock
			_:
				lean = -deg_to_rad(t.throw_lean_back_deg) * cock
				twist = deg_to_rad(t.throw_twist_deg) * cock
				roll = deg_to_rad(t.throw_cock_roll_deg) * cock
	else:
		return Transform3D.IDENTITY
	# Facing +Z, a positive turn about Y swings the chest toward the body's left:
	# a right-hander cocks the arm back by turning the other way, and rolls the
	# shoulders the other way too.
	if not left_handed:
		twist = -twist
		roll = -roll
	var basis := Basis.from_euler(Vector3(lean, twist + turn, roll))
	var pivot := Vector3(0.0, t.pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot)


static func _smooth(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## Works out the wall run and spring pose. step_motion() then writes it, composed
## with the run motion, on top of the model's rest transform.
func _apply_wall_pose() -> void:
	_wall_pose = Transform3D.IDENTITY
	if controller.is_wall_running():
		var away := controller.global_basis.inverse() * controller.wall_moves.wall_normal
		_wall_pose = wall_run_pose(away, controller.wall_moves.wall_run_time(), tuning)
	elif spring_age_s < tuning.spring_s:
		var away := controller.global_basis.inverse() * _spring_wall_normal
		_wall_pose = spring_pose(spring_age_s, tuning, away)


func _on_wall_jumped() -> void:
	spring_age_s = 0.0
	if controller != null:
		_spring_wall_normal = controller.wall_moves.wall_normal


## Pose while wall running: the body leans out from the wall (away_local is the
## wall's normal in the body's own axes, pointing away from the wall) with the
## feet planted on it, bobs once per quick step and rolls side to side as the
## knees drive up the wall (#392).
static func wall_run_pose(away_local: Vector3, run_time_s: float, t: PlayerVisualTuning) -> Transform3D:
	var lean_to := Vector3(away_local.x, 0.0, away_local.z)
	var basis := Basis.IDENTITY
	if lean_to.length_squared() > 0.000001:
		var axis := Vector3.UP.cross(lean_to.normalized())
		basis = Basis(axis, deg_to_rad(t.wall_lean_deg))
	var phase := run_time_s * t.wall_step_hz * PI
	basis = basis * Basis(Vector3.BACK, deg_to_rad(t.wall_knee_roll_deg) * sin(phase))
	return Transform3D(basis, Vector3.UP * (absf(sin(phase)) * t.wall_step_bob_m))


## Pose just after the spring off the wall: stretched up, settling back to 1.
## With away_local (the wall's normal in the body's axes, #392) it is a one-foot
## kick-off: the body tips and shifts away from the wall as the foot pushes off,
## and settles over spring_s.
static func spring_pose(age_s: float, t: PlayerVisualTuning, away_local := Vector3.ZERO) -> Transform3D:
	var left := clampf(1.0 - age_s / t.spring_s, 0.0, 1.0)
	var basis := Basis.IDENTITY.scaled(Vector3(1.0, 1.0 + t.spring_stretch * left, 1.0))
	var shift := Vector3.ZERO
	var away := Vector3(away_local.x, 0.0, away_local.z)
	if away.length_squared() > 0.000001:
		away = away.normalized()
		var kick := left * left
		basis = Basis(Vector3.UP.cross(away), deg_to_rad(t.spring_kick_deg) * kick) * basis
		shift = away * t.spring_kick_m * kick
	return Transform3D(basis, shift)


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
	transform = _wall_pose * _throw_pose * _action_pose * motion * _rest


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
