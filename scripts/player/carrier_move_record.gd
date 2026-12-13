# One carrier move's resolution (issue #636): an immutable (kind, variant,
# result) record, plus the style flag and combo the moment it resolved.
#
# CarrierMoves emits it when a move ends or when it beats a tackle, and
# PlayerController relays it as move_recorded(). The Yeet Meter scores the record
# instead of reaching into CarrierMoves' live state afterwards, so a late whiff,
# the next move on the carry or the end of the play cannot change what a record
# says. Fields are filled once, in _init.
class_name CarrierMoveRecord
extends RefCounted

## What became of the move.
enum Result {
	COMPLETED, ## Ran its full duration. A completed taunt is the one completion that scores.
	INTERRUPTED, ## Cancelled into another move, or the play ended before it finished.
	BEAT_TACKLE, ## A tackler's attempt whiffed because of this move.
}

## variant for a kind with no look of its own: everything but a juke.
const NO_VARIANT := -1

## The move, a CarrierMoves.State. Never State.NONE.
var kind: int
## The look, a CarrierMoves.JukeVariant for a juke, else NO_VARIANT.
var variant: int
## A Result.
var result: int
## True when the move was the style version (LT + move) at the moment it resolved.
var style: bool
## Carrier moves chained on this carry at resolution; 1 when it stood alone.
var combo: int


func _init(p_kind: int, p_variant: int, p_result: int, p_style := false, p_combo := 1) -> void:
	kind = p_kind
	variant = p_variant
	result = p_result
	style = p_style
	combo = p_combo
