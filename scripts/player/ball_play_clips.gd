# Batch 10 ball play clips (issue #755): which clip a handoff, pump fake, catch,
# drop or fumble recovery shows, and the state of a recovery while it plays.
# PlayerVisual feeds it and plays what it says. Looks only: nothing here moves a
# body or the ball's logic.
class_name BallPlayClips
extends RefCounted

## Upper-layer clips (UpperBodyLayer.CLIPS).
const QB_HANDOFF := &"qb_handoff"
const RB_TAKE_HANDOFF := &"rb_take_handoff"
const QB_PUMP_FAKE := &"qb_pump_fake"
const CATCH_OVER_SHOULDER := &"catch_over_shoulder"
const CATCH_HIGH := &"catch_high"
const DROP_REACT := &"drop_react"
## Full-body clips (PlayerVisual.MOVE_CLIPS).
const RECOVER_SCOOP := &"recover_scoop"
const RECOVER_FALL_ON := &"recover_fall_on"
const GET_UP_PRONE := &"get_up_prone"

## Frames of the clips, at 30 fps (tools/blender/moves/clips_ball_plays.py): the
## ball leaves the QB's hand, and a recovery's hand takes it off the turf.
const HANDOFF_RELEASE_S := 4.0 / 30.0
const SCOOP_GRAB_S := 5.0 / 30.0
const FALL_ON_GRAB_S := 10.0 / 30.0

## The recovery clip in effect (RECOVER_SCOOP, RECOVER_FALL_ON or &"") and its age.
var recover := &""
var recover_age_s := 0.0

var _clip_s := 0.0
var _getup_s := 0.0


## The catch clip for a pass about to arrive. Coming down along the receiver's run
## (CatchStride's in-stride angle) it is taken over the shoulder; else one still
## well over his head (height_m above his feet as the clip starts) is taken high;
## anything else keeps default_clip.
static func catch_clip_for(default_clip: StringName, height_m: float, receiver_velocity: Vector3,
		ball_velocity: Vector3, stride: CatchStrideTuning, t: BallPlayTuning) -> StringName:
	if stride != null and CatchStride.is_in_stride(receiver_velocity, ball_velocity, false, false, stride):
		return CATCH_OVER_SHOULDER
	if t != null and height_m >= t.high_catch_height_m:
		return CATCH_HIGH
	return default_clip


## True when an incomplete pass came down within radius_m of the body on the turf,
## so it reached his hands.
static func drop_reached(ball_pos: Vector3, body_pos: Vector3, radius_m: float) -> bool:
	return Vector2(ball_pos.x - body_pos.x, ball_pos.z - body_pos.z).length() <= radius_m


## Scooped on the run, fallen on when slow or still.
static func recover_clip_for(speed_mps: float, t: BallPlayTuning) -> StringName:
	return RECOVER_SCOOP if t != null and speed_mps >= t.scoop_min_speed_mps else RECOVER_FALL_ON


static func is_recover_clip(clip: StringName) -> bool:
	return clip == RECOVER_SCOOP or clip == RECOVER_FALL_ON


## Starts a recovery: clip for clip_s seconds, and after a fall on the ball the
## prone get-up for getup_s.
func start_recovery(clip: StringName, clip_s: float, getup_s: float) -> void:
	recover = clip
	recover_age_s = 0.0
	_clip_s = maxf(clip_s, 0.0)
	_getup_s = maxf(getup_s, 0.0) if clip == RECOVER_FALL_ON else 0.0


## Moves the recovery on. It ends when its time is up, when something else has
## taken the body (blocked), or when a man who fell on the ball is off running.
func step(delta: float, speed_mps: float, blocked: bool, t: BallPlayTuning) -> void:
	if recover == &"":
		return
	recover_age_s += delta
	var ran_off := recover == RECOVER_FALL_ON and t != null and speed_mps > t.recover_cancel_speed_mps
	if blocked or ran_off or recover_age_s >= _clip_s + _getup_s:
		reset()


## The full-body clip the recovery wants now, or &"".
func active_clip() -> StringName:
	if recover == &"":
		return &""
	return recover if recover_age_s < _clip_s else GET_UP_PRONE


## True until the recovering hand has reached the ball, so it is drawn on the turf.
func is_ball_on_turf() -> bool:
	match recover:
		RECOVER_SCOOP:
			return recover_age_s < SCOOP_GRAB_S
		RECOVER_FALL_ON:
			return recover_age_s < FALL_ON_GRAB_S
	return false


func reset() -> void:
	recover = &""
	recover_age_s = 0.0
	_clip_s = 0.0
	_getup_s = 0.0
