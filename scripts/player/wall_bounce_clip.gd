# Wall and fence bounce reaction clip choice (issue #756).
#
# The clips are authored for a wall on the character's left (+X), with the ball
# in the right arm. The `_right` copies are the same body action for a wall on
# the right, still with the ball in the right arm. PlayerVisual mirrors every
# `ball_hand` clip for a left-handed carrier, and that full-clip mirror swaps
# BOTH the body side and the ball arm: a left-handed carrier therefore starts
# from the opposite authored side so the ball ends up in the left hand.
class_name WallBounceClip
extends RefCounted

const WALL := &"wall_bounce_react"
const WALL_RIGHT := &"wall_bounce_react_right"
const FENCE := &"fence_bounce_react"
const FENCE_RIGHT := &"fence_bounce_react_right"


## The registered clip to play for this impact. `away_local` is the wall's
## normal in the body's own axes (pointing away from the wall): facing +Z, +X
## is the body's left, so a wall on the left has `away_local.x <= 0`.
static func clip_for(is_fence: bool, away_local: Vector3, left_handed: bool) -> StringName:
	var wall_on_left := away_local.x <= 0.0
	var base := FENCE if is_fence else WALL
	var right := FENCE_RIGHT if is_fence else WALL_RIGHT
	# Right-handed: wall left -> base, wall right -> _right.
	# Left-handed: the load-time mirror swaps the side, so the other source is used.
	return base if wall_on_left != left_handed else right


## True for any of the wall or fence bounce reaction clips.
static func is_clip(clip_name: StringName) -> bool:
	return clip_name == WALL or clip_name == WALL_RIGHT \
			or clip_name == FENCE or clip_name == FENCE_RIGHT
