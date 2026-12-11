class_name GameplayInputBuffer
extends RefCounted

## One pending action across the human slot, including across body handoffs.
var action: StringName = &""
var turbo := false
var style := false
var _remaining_s := 0.0
var _held: Dictionary = {}
var _pressed: Dictionary = {}


func sample(slot: int, actions: Array[StringName]) -> void:
	_pressed.clear()
	for name in actions:
		var input := InputService.action_name(slot, name)
		var down := InputMap.has_action(input) and Input.is_action_pressed(input)
		if down and not _held.get(name, false):
			_pressed[name] = true
		_held[name] = down


func pressed(name: StringName) -> bool:
	return _pressed.has(name)


func held(name: StringName) -> bool:
	return _held.get(name, false)


func remember(name: StringName, seconds: float, turbo_held := false, style_held := false) -> void:
	action = name
	_remaining_s = seconds
	turbo = turbo_held
	style = style_held


## Drops this frame's press of `name` and any remembered `name` action (issue #438:
## the press that switched bodies must not act on the new one). The button stays
## held, so the next press comes only after a release.
func consume(name: StringName) -> void:
	_pressed.erase(name)
	if action == name:
		clear()


func advance(delta: float) -> void:
	_remaining_s -= delta
	if _remaining_s < 0.0:
		clear()


## Press edges remain sampled, so a button held across a phase can't replay.
func clear() -> void:
	action = &""
	_remaining_s = 0.0
	turbo = false
	style = false
