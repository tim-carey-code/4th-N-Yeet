# Base handler interface for states managed by PlayerStateQueue.
# Subclasses override only the hooks they need.
class_name PlayerStateHandler
extends RefCounted


## Called when the state becomes the queue head.
## Returning true indicates a one-shot state that finishes immediately.
func enter(_ctx: Variant, _msg: PlayerStateMessage) -> bool:
	return false


## Returns true if another state is allowed to interrupt this state before it
## finishes naturally.
func can_interrupt(_ctx: Variant, _msg: PlayerStateMessage) -> bool:
	return true


## Called when leaving this state (via interruption, drop, or stop_and_clear).
func exit(_ctx: Variant, _msg: PlayerStateMessage) -> void:
	pass


## Called each simulation step when the player is NOT receiving active input,
## or when handle_input returns false without finishing.
## Returning true indicates the state has finished and should pop.
func update(_ctx: Variant, _msg: PlayerStateMessage, _delta: float) -> bool:
	return false


## Called each simulation step when active input is available for this player.
## Returning true indicates the state has finished and should pop.
func handle_input(_ctx: Variant, _msg: PlayerStateMessage, _delta: float) -> bool:
	return false


## Receives out-of-band events (e.g. contact, ball events) while active.
func notify(_ctx: Variant, _msg: PlayerStateMessage, _event_id: StringName, _data: Dictionary = {}) -> void:
	pass


## Returns a mirrored copy of the message when the play direction flips.
func mirror(msg: PlayerStateMessage) -> PlayerStateMessage:
	return msg.duplicate_msg() if msg != null else null
