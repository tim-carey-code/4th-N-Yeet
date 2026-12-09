# One keybind row in the settings screen (issue #236): a focusable row that
# shows "Action     keyboard | controller". Clicking it or pressing accept
# asks the menu to rebind the action; the menu runs listening mode and feeds
# the result back through set_texts(). Like OptionRow, the row does not know
# about InputService: the menu connects `rebind_requested`.
class_name KeybindRow
extends Button

## The player wants to rebind this row's action.
signal rebind_requested(action: StringName)

var action := &""
var title := ""
var value_text := ""


func _ready() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	focus_mode = Control.FOCUS_ALL
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	pressed.connect(func() -> void: rebind_requested.emit(action))
	_refresh()


func set_texts(p_title: String, p_value: String) -> void:
	title = p_title
	value_text = p_value
	_refresh()


func _refresh() -> void:
	text = "%s     %s" % [title, value_text]
