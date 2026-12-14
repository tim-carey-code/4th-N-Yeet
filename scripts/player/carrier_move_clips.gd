# Batch 8 carrier move clip selection and trucked knockdown state (issue #753).
# Pure logic: PlayerVisual feeds it JukeVariant, move_beat_tackle, and delta
# each physics frame. Looks only: nothing here changes gameplay or movement rules.
class_name CarrierMoveClips
extends RefCounted

const TRUCK_SHOULDER := &"truck_shoulder"
const JUKE_HOP_LEFT := &"juke_hop_left"
const JUKE_HOP_RIGHT := &"juke_hop_right"
const HEAD_FAKE_LEFT := &"head_fake_left"
const HEAD_FAKE_RIGHT := &"head_fake_right"
const TRUCKED_FALL := &"trucked_fall"

var fall_age_s := -1.0
var getup_age_s := -1.0
var _fall_dur_s := 0.0
var _getup_dur_s := 0.0


## Clip name for the carrier's juke variant and direction (`juke_side < 0` is left).
static func juke_clip_for(variant: int, juke_side: int) -> StringName:
	match variant:
		CarrierMoves.JukeVariant.SIDE_HOP:
			return JUKE_HOP_LEFT if juke_side < 0 else JUKE_HOP_RIGHT
		CarrierMoves.JukeVariant.HEAD_FAKE:
			return HEAD_FAKE_LEFT if juke_side < 0 else HEAD_FAKE_RIGHT
	return &"juke_left" if juke_side < 0 else &"juke_right"


## True while `clip` is one of the juke-hop clips whose vertical lift comes from CarrierMotion.
static func is_juke_hop(clip: StringName) -> bool:
	return clip == JUKE_HOP_LEFT or clip == JUKE_HOP_RIGHT


## True for any full-body Batch 8 carrier move clip that tucks the ball in the right forearm.
static func is_carrier_move_clip(clip: StringName) -> bool:
	return clip == TRUCK_SHOULDER or clip == JUKE_HOP_LEFT or clip == JUKE_HOP_RIGHT \
			or clip == HEAD_FAKE_LEFT or clip == HEAD_FAKE_RIGHT


func start_trucked_fall(fall_dur_s: float, getup_dur_s: float) -> void:
	_fall_dur_s = maxf(fall_dur_s, 0.01)
	_getup_dur_s = maxf(getup_dur_s, 0.0)
	fall_age_s = 0.0
	getup_age_s = -1.0


func step(delta: float) -> void:
	if delta <= 0.0:
		return
	if fall_age_s >= 0.0:
		fall_age_s += delta
		if fall_age_s >= _fall_dur_s:
			fall_age_s = -1.0
			if _getup_dur_s > 0.0:
				getup_age_s = 0.0
	elif getup_age_s >= 0.0:
		getup_age_s += delta
		if getup_age_s >= _getup_dur_s:
			getup_age_s = -1.0


func active_fall_clip(has_fall: bool, has_getup: bool) -> StringName:
	if fall_age_s >= 0.0 and has_fall:
		return TRUCKED_FALL
	if getup_age_s >= 0.0 and has_getup:
		return &"get_up"
	return &""


func is_trucked_down() -> bool:
	return fall_age_s >= 0.0 or getup_age_s >= 0.0


func reset() -> void:
	fall_age_s = -1.0
	getup_age_s = -1.0
	_fall_dur_s = 0.0
	_getup_dur_s = 0.0
