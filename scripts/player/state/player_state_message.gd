# Message entry queued in PlayerStateQueue for a player's active or pending state.
class_name PlayerStateMessage
extends RefCounted

## State identifier registered with PlayerStateQueue. Empty means no state.
var id: StringName = &""
## Optional integer parameters for lightweight state configuration.
var arg_a: int = 0
var arg_b: int = 0
var arg_c: int = 0
## Optional typed/keyed payload for state-specific parameters.
var payload: Dictionary = {}


static func create(state_id: StringName, p_arg_a: int = 0, p_arg_b: int = 0,
		p_arg_c: int = 0, p_payload: Dictionary = {}) -> PlayerStateMessage:
	var msg := PlayerStateMessage.new()
	msg.id = state_id
	msg.arg_a = p_arg_a
	msg.arg_b = p_arg_b
	msg.arg_c = p_arg_c
	msg.payload = p_payload.duplicate()
	return msg


func is_empty() -> bool:
	return id == &""


func duplicate_msg() -> PlayerStateMessage:
	return PlayerStateMessage.create(id, arg_a, arg_b, arg_c, payload)
