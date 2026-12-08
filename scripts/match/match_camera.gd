# Follow camera for a playable match (issue #86, feeds #28 gate build).
# Smoothly tracks the ball carrier or ball in flight from behind the offense
# (+Z or -Z depending on attack_dir), frames routes downfield, and clamps
# inside ArenaData bounds so it never clips through the arena walls on either
# 7v7 or 11v11 fields.
class_name MatchCamera
extends Camera3D

const DEFAULT_TUNING := preload("res://data/match/camera_tuning.tres")
const DEFAULT_ARENA := preload("res://data/arenas/capsule_7v7.tres")

@export var tuning: CameraTuning = DEFAULT_TUNING
@export var arena: ArenaData = DEFAULT_ARENA

## Live match ball to follow (carrier when HELD, ball itself when IN_FLIGHT/LATERAL/LOOSE).
var ball: Ball = null
## Fallback 3D node to frame when ball is null or DEAD (e.g., QB or scrimmage marker).
var focus_node: Node3D = null
## Downfield attack direction (+1 toward +Z, -1 toward -Z). Updated from ball.attack_dir when set.
var attack_dir: int = 1

## True on the play-call screen: a wide, high shot of both formations that sits
## left of center, behind the play picker (GDD 11).
var play_call_shot: bool = false

var _look_target: Vector3 = Vector3.ZERO
var _initialized: bool = false


func _ready() -> void:
	if tuning == null:
		push_error("MatchCamera: no camera tuning")
		return
	for err: String in tuning.validate():
		push_error("MatchCamera: invalid camera tuning: %s" % err)
	fov = tuning.fov_deg
	snap_to_target()


func _physics_process(delta: float) -> void:
	step_camera(delta)


## Wires the camera to the match's Ball, ArenaData, attack direction, and optional focus node.
func setup(p_ball: Ball, p_arena: ArenaData, p_attack_dir: int = 1, p_focus: Node3D = null) -> void:
	ball = p_ball
	if p_arena != null:
		arena = p_arena
	attack_dir = 1 if p_attack_dir >= 0 else -1
	focus_node = p_focus
	if tuning != null:
		fov = tuning.fov_deg
	if is_inside_tree():
		snap_to_target()


## Shifts the picture sideways and up without moving the camera (big-play shake
## and wall-catch lean, #171), in meters at the focus distance. Applied as the
## camera's own frustum offset, so the follow smoothing never feels it.
func set_view_offset(offset: Vector2) -> void:
	h_offset = offset.x
	v_offset = offset.y


## Switches the play-call shot on or off. Turning it on cuts straight to the shot;
## turning it off lets step_camera ease back to the follow framing.
func set_play_call_shot(on: bool) -> void:
	play_call_shot = on
	if on:
		snap_to_target()


## Instantly places the camera on its desired framing (use on PLAY_CALL / PRE_SNAP resets).
func snap_to_target() -> void:
	if tuning == null:
		return
	fov = desired_fov()
	_look_target = desired_look_target()
	global_position = desired_position()
	_aim_at(_look_target)
	_initialized = true


## Advances camera position and look-at smoothly by delta seconds. Public for deterministic tests.
func step_camera(delta: float) -> void:
	if tuning == null or delta <= 0.0:
		return
	if not _initialized:
		snap_to_target()
		return
	var target_pos := desired_position()
	var target_look := desired_look_target()
	var pos_alpha := 1.0 - exp(-tuning.position_smooth_hz * delta)
	var look_alpha := 1.0 - exp(-tuning.look_smooth_hz * delta)
	fov = lerpf(fov, desired_fov(), look_alpha)
	global_position = clamp_to_arena(global_position.lerp(target_pos, pos_alpha))
	_look_target = _look_target.lerp(target_look, look_alpha)
	_aim_at(_look_target)


## True when the ball is actively flying or loose on the turf.
func is_tracking_flight() -> bool:
	if ball == null or not is_instance_valid(ball):
		return false
	return ball.state in [Ball.State.IN_FLIGHT, Ball.State.LATERAL, Ball.State.LOOSE]


## World position of what the camera is currently focusing on.
func focus_position() -> Vector3:
	# On the play-call screen the shot is about the line of scrimmage, not the ball.
	if play_call_shot and focus_node != null and is_instance_valid(focus_node) and focus_node.is_inside_tree():
		return focus_node.global_position
	if ball != null and is_instance_valid(ball) and ball.is_inside_tree():
		if is_tracking_flight():
			return ball.global_position
		if ball.state == Ball.State.HELD and ball.holder != null and is_instance_valid(ball.holder):
			if ball.holder is Node3D and (ball.holder as Node3D).is_inside_tree():
				return (ball.holder as Node3D).global_position
	if focus_node != null and is_instance_valid(focus_node) and focus_node.is_inside_tree():
		return focus_node.global_position
	if ball != null and is_instance_valid(ball) and ball.is_inside_tree():
		return ball.global_position
	return Vector3.ZERO


## Vertical field of view the camera is heading for.
func desired_fov() -> float:
	if tuning == null:
		return fov
	return tuning.play_call_fov_deg if play_call_shot else tuning.fov_deg


## Desired camera world position before smoothing, clamped inside arena walls.
func desired_position() -> Vector3:
	if tuning == null:
		return global_position
	var focus := focus_position()
	var dir := float(_effective_attack_dir())
	if play_call_shot:
		return clamp_to_arena(Vector3(focus.x - dir * tuning.play_call_shift_m, tuning.play_call_height_m, focus.z - dir * tuning.play_call_back_m))
	var back := tuning.flight_back_m if is_tracking_flight() else tuning.follow_back_m
	var height := tuning.flight_height_m if is_tracking_flight() else tuning.follow_height_m
	var raw := Vector3(focus.x, maxf(height, tuning.min_height_m), focus.z - dir * back)
	return clamp_to_arena(raw)


## Desired world point the camera aims toward.
func desired_look_target() -> Vector3:
	if tuning == null:
		return Vector3.ZERO
	var focus := focus_position()
	var dir := float(_effective_attack_dir())
	if play_call_shot:
		return Vector3(focus.x - dir * tuning.play_call_shift_m, 0.0, focus.z)
	var ahead := tuning.flight_look_ahead_m if is_tracking_flight() else tuning.look_ahead_m
	var look_y := maxf(focus.y, tuning.look_height_m) if is_tracking_flight() else tuning.look_height_m
	return Vector3(focus.x, look_y, focus.z + dir * ahead)


## Clamps a world position inside the arena walls (by wall_margin_m) and above min_height_m.
func clamp_to_arena(pos: Vector3) -> Vector3:
	var out := pos
	if tuning != null:
		out.y = maxf(out.y, tuning.min_height_m)
	if arena == null or tuning == null:
		return out
	var max_x := maxf(arena.total_width_m() / 2.0 - tuning.wall_margin_m, 0.0)
	var max_z := maxf(arena.total_length_m() / 2.0 - tuning.wall_margin_m, 0.0)
	out.x = clampf(out.x, -max_x, max_x)
	out.z = clampf(out.z, -max_z, max_z)
	return out


func _effective_attack_dir() -> int:
	if ball != null and is_instance_valid(ball) and ball.attack_dir != 0:
		return 1 if ball.attack_dir > 0 else -1
	return 1 if attack_dir >= 0 else -1


func _aim_at(target: Vector3) -> void:
	if not is_inside_tree():
		return
	var offset := target - global_position
	if offset.length_squared() < 1e-6:
		return
	# Avoid collinear up-vector when looking straight down.
	var up := Vector3.UP
	if absf(offset.normalized().dot(up)) > 0.999:
		up = Vector3(0.0, 0.0, float(_effective_attack_dir()))
	look_at(target, up)
