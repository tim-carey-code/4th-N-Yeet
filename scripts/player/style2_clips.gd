# Batch 12 style variants and celebration clip selection (issue #757).
# Pure clip-selection helpers + visual-only defensive celebration tracker;
# nothing here alters game rules, clock, or RNG.
class_name Style2Clips
extends RefCounted

const STYLE_SPIN := &"style_spin"
const STYLE_DIVE := &"style_dive"
const STYLE_TRUCK := &"style_truck"
const CELEBRATE_SHIMMY := &"celebrate_shimmy"
const CELEBRATE_BOW := &"celebrate_bow"
const CELEBRATE_DOUBLE_FLEX := &"celebrate_double_flex"
const CELEBRATE_KNEE_SLIDE := &"celebrate_knee_slide"
const CELEBRATE_POINT_SKY := &"celebrate_point_sky"
const CELEBRATE_SACK := &"celebrate_sack"
const CELEBRATE_PICK := &"celebrate_pick"
const CELEBRATE_BIG_HIT := &"celebrate_big_hit"
const CELEBRATE_FORCED_FUMBLE := &"celebrate_forced_fumble"

## Priority order when multiple defensive play signals fire on one play.
const _PRIORITY := {
	FlairPose.Celebration.BIG_HIT: 1,
	FlairPose.Celebration.SACK: 2,
	FlairPose.Celebration.FORCED_FUMBLE: 3,
	FlairPose.Celebration.PICK: 4,
}

var _pending_actor: PlayerController = null
var _pending_kind: int = -1


static func spin_clip_for(is_style: bool, has_style: bool, has_plain: bool) -> StringName:
	if is_style and has_style:
		return STYLE_SPIN
	return &"spin_move" if has_plain else &""


static func dive_clip_for(is_style: bool, has_style: bool, has_plain: bool) -> StringName:
	if is_style and has_style:
		return STYLE_DIVE
	return &"carrier_dive" if has_plain else &""


static func truck_clip_for(is_style: bool, has_style: bool, has_plain: bool) -> StringName:
	if is_style and has_style:
		return STYLE_TRUCK
	return CarrierMoveClips.TRUCK_SHOULDER if has_plain else &""


static func celebration_clip_for(kind: int) -> StringName:
	match kind:
		FlairPose.Celebration.SPIKE:
			return &"celebrate_spike"
		FlairPose.Celebration.BACKFLIP:
			return &"celebrate_backflip"
		FlairPose.Celebration.ARCADE_POSE:
			return &"celebrate_arcade_pose"
		FlairPose.Celebration.SHIMMY:
			return CELEBRATE_SHIMMY
		FlairPose.Celebration.BOW:
			return CELEBRATE_BOW
		FlairPose.Celebration.DOUBLE_FLEX:
			return CELEBRATE_DOUBLE_FLEX
		FlairPose.Celebration.KNEE_SLIDE:
			return CELEBRATE_KNEE_SLIDE
		FlairPose.Celebration.POINT_SKY:
			return CELEBRATE_POINT_SKY
		FlairPose.Celebration.SACK:
			return CELEBRATE_SACK
		FlairPose.Celebration.PICK:
			return CELEBRATE_PICK
		FlairPose.Celebration.BIG_HIT:
			return CELEBRATE_BIG_HIT
		FlairPose.Celebration.FORCED_FUMBLE:
			return CELEBRATE_FORCED_FUMBLE
	return &""


static func is_style_ball_tucked(clip: StringName) -> bool:
	return clip == STYLE_SPIN or clip == STYLE_TRUCK


static func _controller_for(node: Node) -> PlayerController:
	if node == null or not is_instance_valid(node):
		return null
	if node is PlayerController:
		return node as PlayerController
	return node.get_parent() as PlayerController


func _record(node: Node, kind: int) -> void:
	var actor := _controller_for(node)
	if actor == null:
		return
	if int(_PRIORITY.get(kind, 0)) >= int(_PRIORITY.get(_pending_kind, 0)):
		_pending_actor = actor
		_pending_kind = kind


func record_sack(tackler: Node3D) -> void:
	_record(tackler, FlairPose.Celebration.SACK)


func record_pick(catcher: Node) -> void:
	_record(catcher, FlairPose.Celebration.PICK)


func record_big_hit(tackler: Node3D, tier: int) -> void:
	if tier >= HitTier.Tier.HEAVY:
		_record(tackler, FlairPose.Celebration.BIG_HIT)


func record_forced_fumble(tackler: Node3D) -> void:
	_record(tackler, FlairPose.Celebration.FORCED_FUMBLE)


func trigger_on_whistle() -> void:
	var actor := _pending_actor
	var kind := _pending_kind
	reset()
	if actor != null and is_instance_valid(actor) and kind >= 0:
		actor.celebrate(kind)


func reset() -> void:
	_pending_actor = null
	_pending_kind = -1
