# The tutorial's on-screen prompt (issue #173): the drill title, one localized
# instruction line, and the glyphs of the actions it names. Text comes from the
# tutorial translation table (translations/tutorial.csv); glyphs come from
# InputService.get_prompt_label(), so they follow rebinding and switch between
# keyboard, Xbox, PlayStation and Steam Deck prompts. The instruction is
# {action}, {action2} .. formatted with the labels of task_actions() in order.
# Input changes are heard on the real Events autoload, like the HUD's
# ReceiverIcons: glyphs are a global concern, not the tutorial bus's.
class_name TutorialPrompt
extends Control

## Shown above the instruction: "DRILL 2 OF 4 - CARRIER MOVES".
@onready var _title_label: Label = $Title
## The instruction line with glyph labels formatted in.
@onready var _text_label: Label = $Instruction
## The always-on hint for the menu button, bottom left.
@onready var _hint_label: Label = $MenuHint

## The InputService whose prompt labels are shown. Null means the autoload.
var input_service: Node = null

var _title := ""
var _key := &""
var _actions: Array[StringName] = []
## Cached glyph labels by action; cleared when bindings or the device change.
var _labels: Dictionary = {}
var _input_bus: Node = null


func _enter_tree() -> void:
	_input_bus = get_node_or_null(^"/root/Events")
	if _input_bus != null:
		_input_bus.input_binding_changed.connect(_on_input_changed)
		_input_bus.input_device_changed.connect(_on_input_changed)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh()


func _exit_tree() -> void:
	if _input_bus != null:
		_input_bus.input_binding_changed.disconnect(_on_input_changed)
		_input_bus.input_device_changed.disconnect(_on_input_changed)
		_input_bus = null


## Shows this task. title is already-localized drill header text; key is the
## instruction's translation key; actions are its {action} placeholders in
## order. No change, no rebuild (called every step).
func set_task(title: String, key: StringName, actions: Array[StringName]) -> void:
	if title == _title and key == _key and actions == _actions:
		return
	_title = title
	_key = key
	_actions = actions.duplicate()
	_title_label.text = title
	_refresh()


## The instruction key now shown (tests).
func task_key() -> StringName:
	return _key


## The glyph label shown for an action in the current task (tests): the
## InputService label, or the action's own name when there is none.
func label_for(action: StringName) -> String:
	if not _labels.has(action):
		_labels[action] = _lookup_label(action)
	return _labels[action]


func _refresh() -> void:
	_hint_label.text = tr(&"TUT_MENU_HINT").format({"action": label_for(&"pause")})
	var args := {}
	for i in _actions.size():
		args["action" if i == 0 else "action%d" % (i + 1)] = label_for(_actions[i])
	_text_label.text = tr(_key).format(args) if not _key.is_empty() else ""
	_text_label.visible = not _key.is_empty()


func _lookup_label(action: StringName) -> String:
	var service := input_service
	if service == null:
		service = get_node_or_null(^"/root/InputService")
	if service != null and service.has_method(&"get_prompt_label"):
		var label: String = service.call(&"get_prompt_label", action)
		if not label.is_empty():
			return label
	return String(action)


func _on_input_changed(_a: Variant = null, _b: Variant = null) -> void:
	_labels.clear()
	_refresh()
