# Pad shortcuts and prompt-bar helpers for the front-end screens (issue #795).
# The prompts themselves are drawn by PromptBar (#796). X and Y are read straight
# from the pad (or the keyboard keys in FrontEndTuning) because they are menu
# shortcuts, not rebindable gameplay actions.
class_name MenuPrompts
extends RefCounted

const PAD_BUTTONS := {&"x": JOY_BUTTON_X, &"y": JOY_BUTTON_Y}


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


## The keyboard key name for the X or Y shortcut ("R", "Tab"), for PromptBar.
static func key_label(button: StringName, tuning: FrontEndTuning) -> String:
	if tuning == null:
		return ""
	return OS.get_keycode_string(tuning.key_x if button == &"x" else tuning.key_y)


## PromptBar sizes are tuned at 720 p; front-end scales are relative to 800 p.
static func prompt_bar_scale(front_end_k: float) -> float:
	return front_end_k * FrontEndTuning.REFERENCE_SIZE_PX.y / 720.0
