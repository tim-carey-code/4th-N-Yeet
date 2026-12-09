# One option in the settings screen (issue #140): a focusable row that shows
# "Name   < value >". Left and right step the value, accept steps it forward
# and wraps. Works with a controller (d-pad, stick, A) and the keyboard.
# The row does not know what it edits: the menu connects `stepped`.
class_name OptionRow
extends Button

## The player stepped the value: direction is -1 or +1, wrap is true on accept.
signal stepped(direction: int, wrap: bool)

var title := ""
var value_text := ""


func _ready() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	focus_mode = Control.FOCUS_ALL
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiSfx.bind(self)
	pressed.connect(func() -> void: stepped.emit(1, true))
	_refresh()


func set_texts(p_title: String, p_value: String) -> void:
	title = p_title
	value_text = p_value
	_refresh()


func _refresh() -> void:
	text = "%s     <  %s  >" % [title, value_text]


func _gui_input(event: InputEvent) -> void:
	if event.is_echo() and not event.is_action(&"ui_left") and not event.is_action(&"ui_right"):
		return
	if event.is_action_pressed(&"ui_left"):
		stepped.emit(-1, false)
		accept_event()
	elif event.is_action_pressed(&"ui_right"):
		stepped.emit(1, false)
		accept_event()
