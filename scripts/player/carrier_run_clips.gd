# Ball carrier locomotion and turn-in-place clip logic (issue #752, batch 7).
# Pure state & math: PlayerVisual feeds it held-ball, speed, and yaw rate each
# physics frame and applies the returned blend and turn clip. Looks only: nothing
# here alters movement or game rules.
class_name CarrierRunClips
extends RefCounted

const CARRIER_IDLE := &"carrier_idle"
const CARRIER_JOG := &"carrier_jog"
const CARRIER_SPRINT := &"carrier_sprint"
const TURN_IN_PLACE_LEFT_90 := &"turn_in_place_left_90"
const TURN_IN_PLACE_RIGHT_90 := &"turn_in_place_right_90"

## Short ease between plain and carrier locomotion so catches and handoffs do not pop.
const CARRIER_BLEND_S := 0.12
## Minimum body yaw rate (rad/s) while slower than RUN_START_FROM_MPS to trigger a turn clip.
const TURN_START_RAD_S := 1.2
## Ignore single-frame angle teleports/resets far above normal turn rates.
const TURN_TELEPORT_RAD_S := 30.0
const TURN_MIN_SCALE := 0.6
const TURN_MAX_SCALE := 2.0

## 0.0 = plain locomotion blend space, 1.0 = carrier locomotion blend space.
var carrier_blend := 0.0
## Active turn-in-place clip (TURN_IN_PLACE_LEFT_90, TURN_IN_PLACE_RIGHT_90, or &"").
var turn_clip := &""
var turn_age_s := 0.0
var turn_scale := 1.0


## Playback speed that fits a 90-degree turn clip to `yaw_rate_rad_s`.
static func turn_scale_for(yaw_rate_rad_s: float, clip_len_s: float) -> float:
	if clip_len_s <= 0.0 or absf(yaw_rate_rad_s) <= 0.0:
		return 1.0
	var target_s := (PI * 0.5) / absf(yaw_rate_rad_s)
	return clampf(clip_len_s / target_s, TURN_MIN_SCALE, TURN_MAX_SCALE)


## Maps plain gait event clip names to the carrier clips while carrier locomotion is active.
static func gait_length_clip(plain_clip: StringName, carrier_active: bool) -> StringName:
	if not carrier_active:
		return plain_clip
	if plain_clip == &"Jog":
		return CARRIER_JOG
	if plain_clip == &"Sprint":
		return CARRIER_SPRINT
	return plain_clip


## True once the carrier locomotion blend is carrying the majority of the pose.
func is_carrier_active() -> bool:
	return carrier_blend > 0.5


## Eases `carrier_blend` toward 1.0 when holding a ball and carrier clips are ready, else 0.0.
func step_carrier_blend(delta: float, has_ball: bool, has_clips: bool) -> float:
	var target := 1.0 if (has_ball and has_clips) else 0.0
	if delta <= 0.0:
		return carrier_blend
	var step := delta / maxf(CARRIER_BLEND_S, 0.001)
	carrier_blend = move_toward(carrier_blend, target, step)
	return carrier_blend


## Updates turn-in-place state from body yaw rate while slower than `run_start_from_mps`.
func step_turn(delta: float, speed_mps: float, yaw_rate_rad_s: float, grounded: bool,
		blocked: bool, run_start_from_mps: float, left_len_s: float, right_len_s: float) -> void:
	turn_age_s += delta
	if blocked or not grounded or speed_mps >= run_start_from_mps:
		turn_clip = &""
		return
	var wanted := &""
	if absf(yaw_rate_rad_s) <= TURN_TELEPORT_RAD_S:
		if yaw_rate_rad_s >= TURN_START_RAD_S:
			wanted = TURN_IN_PLACE_LEFT_90
		elif yaw_rate_rad_s <= -TURN_START_RAD_S:
			wanted = TURN_IN_PLACE_RIGHT_90
	if turn_clip != &"":
		var active_len := left_len_s if turn_clip == TURN_IN_PLACE_LEFT_90 else right_len_s
		var play_s := active_len / maxf(turn_scale, 0.01)
		if wanted != &"" and wanted != turn_clip:
			_start_turn(wanted, yaw_rate_rad_s, left_len_s, right_len_s)
		elif turn_age_s >= play_s:
			turn_clip = &""
		return
	if wanted != &"":
		_start_turn(wanted, yaw_rate_rad_s, left_len_s, right_len_s)


func reset() -> void:
	carrier_blend = 0.0
	turn_clip = &""
	turn_age_s = 0.0
	turn_scale = 1.0


func _start_turn(clip: StringName, yaw_rate_rad_s: float, left_len_s: float, right_len_s: float) -> void:
	turn_clip = clip
	turn_age_s = 0.0
	var clip_len := left_len_s if clip == TURN_IN_PLACE_LEFT_90 else right_len_s
	turn_scale = turn_scale_for(yaw_rate_rad_s, clip_len)
