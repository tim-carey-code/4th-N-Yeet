# Follow camera for a playable match (issue #86, feeds #28 gate build).
# Smoothly tracks the ball carrier or ball in flight from behind the offense
# (+Z or -Z depending on attack_dir), frames routes downfield, and clamps
# inside ArenaData bounds so it never clips through the arena walls on either
# 7v7 or 11v11 fields.
class_name MatchCamera
extends Camera3D

const DEFAULT_TUNING := preload("res://data/match/camera_tuning.tres")
const DEFAULT_ARENA := preload("res://data/arenas/capsule_7v7.tres")

## How the camera frames a pass in the air (#273). Persisted as camera/follow_mode.
enum FollowMode { FIELD, WIDE_ACTION, BALL_LOCK }
## How far back and up the camera sits. Persisted as camera/distance.
enum Distance { CLOSE, STANDARD, WIDE }

const SETTINGS_SECTION := &"camera"
const FOLLOW_MODE_NAMES: Array[StringName] = [&"field", &"wide_action", &"ball_lock"]
const DISTANCE_NAMES: Array[StringName] = [&"close", &"standard", &"wide"]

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

var follow_mode: FollowMode = FollowMode.FIELD
var distance: Distance = Distance.STANDARD
## The settings store. Null means the GameSettings autoload; tests pass their own.
## Set it before the camera enters the tree.
var settings: Node = null

## Degrees the field of view is narrowed for a hit-cam punch-in (#472). Set by
## MatchJuice every frame while a punch-in runs, through set_fov_punch().
var fov_punch_deg: float = 0.0
## Optional user FOV override from Advanced Video settings (#692). Values <= 0 use tuning.fov_deg.
var fov_override_deg: float = 0.0

var _look_target: Vector3 = Vector3.ZERO
var _initialized: bool = false
## Wall-play swing (#522): 0 is the normal shot, 1 the side view along the wall.
var _wall_swing: float = 0.0
## The last wall's normal (flat, pointing out of the wall toward the field), kept
## so the camera can swing back out smoothly after the play ends.
var _wall_normal: Vector3 = Vector3.ZERO
## The touchdown scorer the celebration close-up frames (#539), or null.
var _celebration_node: Node3D = null
## Celebration close-up: 0 is the normal shot, 1 the low shot in front of the scorer.
var _celebration: float = 0.0
## The post-play WHISTLE shot (#679) is on. snap_to_target() (the play-call
## cut) clears it.
var _whistle_shot: bool = false
## The node the whistle shot follows (a downed carrier, or the ball holder), or
## null: the shot then holds the whistle-frame ball point.
var _whistle_node: Node3D = null
## Where the ball was on the whistle frame; the whistle shot looks here when no
## node follows.
var _whistle_point: Vector3 = Vector3.ZERO
## Whistle shot: 0 is the normal follow framing, 1 the closer, lower shot.
var _whistle: float = 0.0
## How far the pocket shot is in (#704), 0 to 1.
var _pocket: float = 0.0
## How far the low chase shot is in (#784), 0 to 1.
var _run: float = 0.0
## How far the turbo field-of-view kick is in (#784), 0 to 1.
var _turbo_kick: float = 0.0
## Returns every player body on the field (an Array of Node3D); the Match sets
## it. Bodies too close to the lens are hidden (CameraTuning.body_hide_m).
var bodies_source: Callable = Callable()
## Bodies this camera hid, so it only ever shows what it hid.
var _hidden: Array[Node3D] = []
## Push-in toward the grab shot, 0 to 1 (Haymaker).
var _grab_shot: float = 0.0
## The match's Tackle, read for a live grab; null turns the grab shot off.
var tackle: Tackle = null


func _ready() -> void:
	if tuning == null:
		push_error("MatchCamera: no camera tuning")
		return
	for err: String in tuning.validate():
		push_error("MatchCamera: invalid camera tuning: %s" % err)
	fov = tuning.fov_deg
	_load_options()
	if is_instance_valid(Events) and not Events.setting_changed.is_connected(_on_setting_changed):
		Events.setting_changed.connect(_on_setting_changed)
	snap_to_target()


func _exit_tree() -> void:
	if is_instance_valid(Events) and Events.setting_changed.is_connected(_on_setting_changed):
		Events.setting_changed.disconnect(_on_setting_changed)


func _physics_process(delta: float) -> void:
	step_camera(delta)


## Sets how a pass in the air is framed. Takes effect on the next step.
func set_follow_mode(mode: FollowMode) -> void:
	follow_mode = mode


## Sets the camera distance preset. Takes effect on the next step.
func set_distance(preset: Distance) -> void:
	distance = preset


## Multiplier the distance preset puts on the back and height values.
func distance_scale() -> float:
	if tuning == null:
		return 1.0
	match distance:
		Distance.CLOSE:
			return tuning.close_scale
		Distance.WIDE:
			return tuning.wide_scale
	return 1.0


## Wires the camera to the match's Ball, ArenaData, attack direction, and optional focus node.
func setup(p_ball: Ball, p_arena: ArenaData, p_attack_dir: int = 1, p_focus: Node3D = null) -> void:
	ball = p_ball
	if p_arena != null:
		arena = p_arena
	attack_dir = 1 if p_attack_dir >= 0 else -1
	focus_node = p_focus
	if tuning != null:
		fov = desired_fov()
	if is_inside_tree():
		snap_to_target()


## Shifts the picture sideways and up without moving the camera (big-play shake
## and wall-catch lean, #171), in meters at the focus distance. Applied as the
## camera's own frustum offset, so the follow smoothing never feels it.
func set_view_offset(offset: Vector2) -> void:
	h_offset = offset.x
	v_offset = offset.y


## Narrows the field of view by `degrees` (0 puts it back), for the hit-cam
## punch-in (#472). Takes effect at once: the follow smoothing runs on scaled
## time, so it would lag behind a slow-mo. Never touches the camera's position.
func set_fov_punch(degrees: float) -> void:
	var punch := maxf(degrees, 0.0)
	if is_equal_approx(punch, fov_punch_deg):
		return
	fov_punch_deg = punch
	if tuning != null:
		fov = desired_fov()


## Sets an optional user FOV override (<= 0.0 restores tuning.fov_deg).
func set_fov_override(degrees: float) -> void:
	fov_override_deg = maxf(degrees, 0.0)
	if tuning != null:
		fov = desired_fov()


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
	_wall_swing = 0.0
	_celebration = 0.0
	_celebration_node = null
	_whistle_shot = false
	_whistle_node = null
	_whistle = 0.0
	_run = 0.0
	_turbo_kick = 0.0
	_grab_shot = 0.0
	_look_target = desired_look_target()
	global_position = desired_position()
	_aim_at(_look_target)
	# A jump cut, not a glide: skip the interpolation from the old pose (#548).
	reset_physics_interpolation()
	_initialized = true


## Advances camera position and look-at smoothly by delta seconds. Public for deterministic tests.
func step_camera(delta: float) -> void:
	if tuning == null or delta <= 0.0:
		return
	if not _initialized:
		snap_to_target()
		return
	_update_wall_swing(delta)
	_update_celebration(delta)
	_update_whistle(delta)
	_update_pocket(delta)
	_update_run(delta)
	_update_grab(delta)
	var target_pos := desired_position()
	var target_look := desired_look_target()
	var pos_alpha := 1.0 - exp(-tuning.position_smooth_hz * delta)
	var look_alpha := 1.0 - exp(-tuning.look_smooth_hz * delta)
	fov = lerpf(fov, desired_fov(), look_alpha)
	global_position = clamp_to_arena(global_position.lerp(target_pos, pos_alpha))
	_look_target = _look_target.lerp(target_look, look_alpha)
	_aim_at(_look_target)
	update_near_bodies()


## Hides each body whose feet-to-head segment is within body_hide_m of the
## lens, and shows it again once it is body_hide_hysteresis_m further off. The
## ball carrier and the celebration scorer are never hidden. Public for tests.
func update_near_bodies() -> void:
	var on := tuning != null and tuning.body_hide_m > 0.0 and bodies_source.is_valid()
	var bodies: Array = bodies_source.call() if on else []
	var keep: Array[Node3D] = []
	var lens := global_position
	var carrier := _carrier_body()
	for b: Variant in bodies:
		if typeof(b) != TYPE_OBJECT or not is_instance_valid(b) or not (b is Node3D):
			continue
		var body := b as Node3D
		if not body.is_inside_tree() or body == carrier or body == _celebration_node:
			continue
		var visual := body.get_node_or_null(^"Visual") as Node3D
		if visual == null:
			continue
		var was_hidden := _hidden.has(body)
		var limit := tuning.body_hide_m + (tuning.body_hide_hysteresis_m if was_hidden else 0.0)
		var foot := body.global_position
		var y := clampf(lens.y, foot.y, foot.y + tuning.body_hide_height_m)
		if lens.distance_to(Vector3(foot.x, y, foot.z)) < limit:
			visual.visible = false
			keep.append(body)
		elif was_hidden:
			visual.visible = true
	for body: Node3D in _hidden:
		if not keep.has(body) and is_instance_valid(body):
			var visual := body.get_node_or_null(^"Visual") as Node3D
			if visual != null:
				visual.visible = true
	_hidden = keep


## Bodies the camera has hidden right now.
func hidden_bodies() -> Array[Node3D]:
	return _hidden.duplicate()


## Frames a touchdown scorer in a low close-up in front of him (#539); null ends it.
## It eases in over celebration_in_s; the next play-call cut (snap_to_target) clears it.
func set_celebration_shot(scorer: Node3D) -> void:
	_celebration_node = scorer if scorer != null and is_instance_valid(scorer) else null
	if _celebration_node == null:
		_celebration = 0.0


## How far the shot is swung to the celebration close-up right now, 0 to 1.
func celebration_amount() -> float:
	return _celebration


func _update_celebration(delta: float) -> void:
	if _celebration_node != null and not is_instance_valid(_celebration_node):
		_celebration_node = null
	if tuning == null or _celebration_node == null or tuning.celebration_strength <= 0.0:
		_celebration = 0.0
		return
	if tuning.celebration_in_s <= 0.0:
		_celebration = 1.0
	else:
		_celebration = move_toward(_celebration, 1.0, delta / tuning.celebration_in_s)


## True while the celebration close-up is on and its scorer is still in the tree.
func _celebrating() -> bool:
	return _celebration > 0.0 and _celebration_node != null and is_instance_valid(_celebration_node) \
			and _celebration_node.is_inside_tree()


## Frames the post-play WHISTLE hold (#679): eases from the follow framing
## toward a slightly closer, lower shot on `target` (a downed carrier, or the
## ball holder) over whistle_in_s, aiming at the ball's whistle-frame `point`
## when there is no target (an incomplete pass or throw-away would otherwise
## glide back to the LOS marker). snap_to_target() clears it.
func set_whistle_shot(target: Node3D, point: Vector3) -> void:
	_whistle_shot = true
	_whistle_node = target if target != null and is_instance_valid(target) else null
	_whistle_point = point


## How far the shot has pushed in to the whistle shot right now, 0 to 1.
func whistle_amount() -> float:
	return _whistle


func _update_whistle(delta: float) -> void:
	if _whistle_node != null and not is_instance_valid(_whistle_node):
		_whistle_node = null
	if tuning == null or not _whistle_shot or tuning.whistle_strength <= 0.0:
		_whistle = 0.0
		return
	if tuning.whistle_in_s <= 0.0:
		_whistle = 1.0
	else:
		_whistle = move_toward(_whistle, 1.0, delta / tuning.whistle_in_s)


## How far the low pocket shot is in right now, 0 to 1 (#704).
func pocket_amount() -> float:
	return _pocket


## Eases the pocket shot in while a QB holds the ball in the pocket and out when
## he throws, runs past the line or the play ends. Public for tests.
func step_pocket(delta: float, in_pocket: bool) -> void:
	if tuning == null or tuning.pocket_strength <= 0.0 or delta <= 0.0:
		_pocket = 0.0
		return
	_pocket = move_toward(_pocket, 1.0 if in_pocket else 0.0, delta / maxf(tuning.pocket_in_s, 0.001))


func _update_pocket(delta: float) -> void:
	var body := _carrier_body()
	step_pocket(delta, body != null and body.is_pocket_locked() and not play_call_shot)


## How far the low chase shot is in right now, 0 to 1 (#784).
func run_amount() -> float:
	return _run


## How far the turbo field-of-view kick is in right now, 0 to 1 (#784).
func turbo_kick_amount() -> float:
	return _turbo_kick


## Eases the low chase shot in while a carrier runs with the ball (not a pocket
## QB) and out when he does not, and the turbo kick while he holds turbo. The
## shot holds through the post-play whistle so it does not pull back on the
## pile. Public for tests; step_camera feeds it from the ball carrier.
func step_run(delta: float, running: bool, turbo: bool) -> void:
	if tuning == null or delta <= 0.0:
		return
	if tuning.run_strength <= 0.0:
		_run = 0.0
	elif not _whistle_shot:
		var seconds := tuning.run_in_s if running else tuning.run_out_s
		_run = move_toward(_run, 1.0 if running else 0.0, delta / maxf(seconds, 0.001))
	if tuning.turbo_fov_kick_deg <= 0.0:
		_turbo_kick = 0.0
	else:
		var kick_s := tuning.turbo_fov_in_s if turbo else tuning.turbo_fov_out_s
		_turbo_kick = move_toward(_turbo_kick, 1.0 if turbo else 0.0, delta / maxf(kick_s, 0.001))


func _update_run(delta: float) -> void:
	var body := _carrier_body()
	var running := body != null and not body.is_pocket_locked() and not play_call_shot
	step_run(delta, running, running and body.is_turbo_active())


## How far the shot has pushed in on a live grab right now, 0 to 1.
func grab_amount() -> float:
	return _grab_shot


## Eases the grab shot in while `active` (a defender holds the carrier) and
## out when not. Public for tests; step_camera feeds it from the tackle.
func step_grab(delta: float, active: bool) -> void:
	if tuning == null or delta <= 0.0:
		return
	if tuning.grab_strength <= 0.0:
		_grab_shot = 0.0
		return
	var seconds := tuning.grab_in_s if active else tuning.grab_out_s
	_grab_shot = move_toward(_grab_shot, 1.0 if active else 0.0, delta / maxf(seconds, 0.001))


func _update_grab(delta: float) -> void:
	var active := tackle != null and is_instance_valid(tackle) and not tackle.grab_bodies().is_empty() \
			and not play_call_shot
	step_grab(delta, active)


## The grab push-in weight after easing and strength, 0 when off.
func _grab_weight() -> float:
	if tuning == null or _grab_shot <= 0.0:
		return 0.0
	return smoothstep(0.0, 1.0, _grab_shot) * tuning.grab_strength


## True while the whistle shot is on and pushing in.
func _whistling() -> bool:
	return _whistle > 0.0 and _whistle_shot


## How far the shot is swung to the side view right now, 0 to 1.
func wall_swing_amount() -> float:
	return _wall_swing


## Eases the swing toward the side view while `active` (the carrier is wall running
## or wall jumping), and back out when not. `normal` is the wall's flat normal. Public
## so tests can drive it; step_camera feeds it from the ball carrier.
func step_wall_swing(delta: float, active: bool, normal: Vector3) -> void:
	if tuning == null or delta <= 0.0:
		return
	if active and normal.length_squared() > 0.0001:
		_wall_normal = Vector3(normal.x, 0.0, normal.z).normalized()
	if tuning.wall_swing_strength <= 0.0:
		_wall_swing = 0.0
		return
	var goal := 1.0 if active else 0.0
	var seconds := tuning.wall_swing_in_s if goal > _wall_swing else tuning.wall_swing_out_s
	if seconds <= 0.0:
		_wall_swing = goal
	else:
		_wall_swing = move_toward(_wall_swing, goal, delta / seconds)


## Feeds the swing from the ball carrier's body: wall running, or in the air from a
## wall jump. Nobody carrying (a pass in flight, a loose ball) swings back out.
func _update_wall_swing(delta: float) -> void:
	var body := _carrier_body()
	var active := false
	var normal := Vector3.ZERO
	if body != null and body.wall_moves != null:
		active = body.is_wall_running() or body.is_wall_jump_airborne()
		normal = body.wall_moves.wall_normal
	step_wall_swing(delta, active, normal)


## The player body holding the ball, or null.
func _carrier_body() -> PlayerController:
	if ball == null or not is_instance_valid(ball) or ball.state != Ball.State.HELD:
		return null
	var holder: Variant = ball.holder
	if holder == null or not is_instance_valid(holder):
		return null
	if holder is PlayerController:
		return holder as PlayerController
	return (holder as Node).get_parent() as PlayerController if holder is Node else null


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
	# On the whistle shot the picture stays on the play (#679): the downed
	# carrier or holder while one follows, else the whistle-frame ball point.
	if _whistling():
		if _whistle_node != null and is_instance_valid(_whistle_node) and _whistle_node.is_inside_tree():
			return _whistle_node.global_position
		return _whistle_point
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
	var base_fov := tuning.play_call_fov_deg if play_call_shot else (fov_override_deg if fov_override_deg > 0.0 else tuning.fov_deg)
	if not play_call_shot:
		# Low chase shot (#784): a wider lens, plus a kick while turbo is held.
		var run := smoothstep(0.0, 1.0, _run) * tuning.run_strength
		if run > 0.0:
			base_fov = lerpf(base_fov, maxf(tuning.run_fov_deg, base_fov), run)
		base_fov += _turbo_kick * tuning.turbo_fov_kick_deg
	return base_fov - fov_punch_deg


## Desired camera world position before smoothing, clamped inside arena walls.
func desired_position() -> Vector3:
	if tuning == null:
		return global_position
	var focus := focus_position()
	var dir := float(_effective_attack_dir())
	if play_call_shot:
		return clamp_to_arena(Vector3(focus.x - dir * tuning.play_call_shift_m, tuning.play_call_height_m, focus.z - dir * tuning.play_call_back_m))
	var flying := is_tracking_flight()
	var back := tuning.flight_back_m if flying else tuning.follow_back_m
	var height := tuning.flight_height_m if flying else tuning.follow_height_m
	var extra_back := 0.0
	var extra_lift := 0.0
	if flying:
		match follow_mode:
			FollowMode.FIELD:
				extra_back = tuning.field_flight_pullback_m
				extra_lift = tuning.field_flight_lift_m
			FollowMode.WIDE_ACTION:
				focus = _wide_action_focus(focus)
				extra_back = tuning.wide_action_pullback_m
				extra_lift = tuning.wide_action_lift_m
	var k := distance_scale()
	if _run > 0.0 and not flying:
		# Low chase shot (#784): in close and low behind the carrier.
		var r := smoothstep(0.0, 1.0, _run) * tuning.run_strength
		back = lerpf(back, tuning.run_back_m, r)
		height = lerpf(height, tuning.run_height_m, r)
	if _pocket > 0.0 and not flying:
		# Low and close behind the QB in the pocket (#704).
		var p := smoothstep(0.0, 1.0, _pocket) * tuning.pocket_strength
		back *= lerpf(1.0, tuning.pocket_back_scale, p)
		height *= lerpf(1.0, tuning.pocket_height_scale, p)
	var g := _grab_weight()
	if g > 0.0 and not flying:
		# Grab shot (Haymaker): in close and low on the scrum so the hold,
		# the mash and any pile read big.
		back *= lerpf(1.0, tuning.grab_back_scale, g)
		height *= lerpf(1.0, tuning.grab_height_scale, g)
	var raw := Vector3(focus.x, maxf((height + extra_lift) * k, tuning.min_height_m),
			focus.z - dir * (back + extra_back) * k)
	var swing := smoothstep(0.0, 1.0, _wall_swing) * tuning.wall_swing_strength
	if swing > 0.0 and _wall_normal.length_squared() > 0.0001:
		var side := Vector3(focus.x + _wall_normal.x * tuning.wall_swing_side_m * k,
				maxf(tuning.wall_swing_height_m * k, tuning.min_height_m),
				focus.z - dir * tuning.wall_swing_back_m * k)
		raw = raw.lerp(side, swing)
	if _whistling():
		# Push in from the follow framing toward a closer, lower shot on the
		# pile (#679); whistle_strength 0 keeps today's framing.
		var w_back := (back if not flying else tuning.flight_back_m) * tuning.whistle_back_scale
		var w_height := (height if not flying else tuning.flight_height_m) * tuning.whistle_height_scale
		var whistle := Vector3(focus.x, maxf((w_height + extra_lift) * k, tuning.min_height_m),
				focus.z - dir * (w_back + extra_back) * k)
		raw = raw.lerp(whistle, smoothstep(0.0, 1.0, _whistle) * tuning.whistle_strength)
	if _celebrating():
		var at := _celebration_node.global_position
		# In front of the scorer and toward the middle of the field, low, so he and his
		# teammates face the camera.
		var side_sign := -1.0 if at.x > 0.0 else 1.0
		var close := Vector3(at.x + side_sign * tuning.celebration_side_m,
				maxf(tuning.celebration_height_m, tuning.min_height_m),
				at.z + dir * tuning.celebration_front_m)
		raw = raw.lerp(close, smoothstep(0.0, 1.0, _celebration) * tuning.celebration_strength)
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
	var flying := is_tracking_flight()
	var look_y := tuning.look_height_m
	if flying:
		match follow_mode:
			FollowMode.BALL_LOCK:
				look_y = maxf(focus.y, tuning.look_height_m)
			FollowMode.WIDE_ACTION:
				focus = _wide_action_focus(focus)
				look_y = clampf(focus.y, tuning.look_height_m, tuning.field_look_max_y_m)
			_:
				look_y = clampf(focus.y, tuning.look_height_m, tuning.field_look_max_y_m)
	var g := _grab_weight()
	if g > 0.0 and not flying:
		ahead *= lerpf(1.0, tuning.grab_look_ahead_scale, g)
	var look := Vector3(focus.x, look_y, focus.z + dir * ahead)
	if _whistling():
		# Aim at the play itself during the post-play hold (#679), not ahead of it.
		look = look.lerp(Vector3(focus.x, look_y, focus.z),
				smoothstep(0.0, 1.0, _whistle) * tuning.whistle_strength)
	if _celebrating():
		var at := _celebration_node.global_position
		look = look.lerp(Vector3(at.x, tuning.celebration_look_height_m, at.z),
				smoothstep(0.0, 1.0, _celebration) * tuning.celebration_strength)
	return look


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


## Wide Action: the midpoint of the ball and the line of scrimmage, at turf height,
## so the passer, the receivers and the landing area share the frame.
func _wide_action_focus(ball_pos: Vector3) -> Vector3:
	if focus_node != null and is_instance_valid(focus_node) and focus_node.is_inside_tree():
		var anchor := focus_node.global_position
		return Vector3((ball_pos.x + anchor.x) * 0.5, 0.0, (ball_pos.z + anchor.z) * 0.5)
	return Vector3(ball_pos.x, 0.0, ball_pos.z)


func _settings() -> Node:
	return settings if settings != null else GameSettings


func _load_options() -> void:
	var s := _settings()
	var mode := FOLLOW_MODE_NAMES.find(StringName(s.get_value(SETTINGS_SECTION, &"follow_mode")))
	var dist := DISTANCE_NAMES.find(StringName(s.get_value(SETTINGS_SECTION, &"distance")))
	if mode >= 0:
		follow_mode = mode as FollowMode
	if dist >= 0:
		distance = dist as Distance


func _on_setting_changed(section: StringName, _key: StringName, _value: Variant) -> void:
	if section == SETTINGS_SECTION:
		_load_options()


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
