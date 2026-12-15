# Button prompts and pad shortcuts for the front-end screens (issue #795).
# A, B, X and Y show as the glyph text for the last device used (InputService
# styles: Xbox, PlayStation, Steam Deck or keyboard). X and Y are read straight
# from the pad (or the keyboard keys in FrontEndTuning) because they are menu
# shortcuts, not rebindable gameplay actions.
class_name MenuPrompts
extends RefCounted

const InputServiceScript := preload("res://scripts/autoload/input_service.gd")
## Keyboard text for each face button, used when the keyboard was last used.
const KEYBOARD_TEXT := {&"a": "ENTER", &"b": "ESC"}
const PAD_BUTTONS := {&"x": JOY_BUTTON_X, &"y": JOY_BUTTON_Y}


## Short text for a face button ("A", "Cross", "ENTER", "R") on the last device.
static func glyph(button: StringName, tuning: FrontEndTuning = null) -> String:
	var input := _input_service()
	var style: StringName = InputServiceScript.DEVICE_XBOX if input == null else input.get_glyph_style()
	if style == InputServiceScript.DEVICE_KEYBOARD:
		if KEYBOARD_TEXT.has(button):
			return KEYBOARD_TEXT[button]
		if tuning != null and button == &"x":
			return OS.get_keycode_string(tuning.key_x).to_upper()
		if tuning != null and button == &"y":
			return OS.get_keycode_string(tuning.key_y).to_upper()
		return String(button).to_upper()
	var labels: Dictionary = InputServiceScript.CONTROLLER_LABELS.get(style, InputServiceScript.CONTROLLER_LABELS[InputServiceScript.DEVICE_XBOX])
	return String(labels.get(button, String(button).to_upper())).to_upper()


## True when `event` is a fresh press of the X or Y shortcut (pad or its key).
static func is_shortcut(event: InputEvent, button: StringName, tuning: FrontEndTuning) -> bool:
	if event == null or event.is_echo() or not event.is_pressed():
		return false
	if event is InputEventJoypadButton:
		return (event as InputEventJoypadButton).button_index == PAD_BUTTONS.get(button, -1)
	if event is InputEventKey and tuning != null:
		var key := (event as InputEventKey).keycode
		return key == (tuning.key_x if button == &"x" else tuning.key_y)
	return false


## "A  SELECT" style text for one prompt.
static func prompt_text(button: StringName, action_key: StringName, tuning: FrontEndTuning = null) -> String:
	return "%s  %s" % [glyph(button, tuning), String(TranslationServer.translate(action_key))]


static func _input_service() -> Node:
	var loop := Engine.get_main_loop() as SceneTree
	return loop.root.get_node_or_null(^"InputService") if loop != null else null
