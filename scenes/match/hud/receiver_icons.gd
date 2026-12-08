# Receiver button icons over each eligible receiver's head (issue #27,
# docs/gdd/05). Mapped by roster slot like the pass buttons: slot 0 is pass_1.
# Shown only while the human can throw (Ball.accepts_pass_input()), so they
# hide once the QB crosses the line, after the pass, on defense and between
# plays. The label is the bound button (InputService.get_prompt_label), so it
# follows rebinding and the prompt style.
class_name ReceiverIcons
extends Control

@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")

## The ball, for the receivers by slot and whether a throw is allowed.
var ball: Ball = null
## The camera the match is seen through.
var camera: Camera3D = null

var _icons: Array[ReceiverIcon] = []
## Button labels by slot; cleared when bindings or the device change.
var _labels: Dictionary = {}
var _input_bus: Node = null


func _enter_tree() -> void:
	_input_bus = get_node_or_null(^"/root/Events")
	if _input_bus != null:
		_input_bus.input_binding_changed.connect(_on_binding_changed)
		_input_bus.input_device_changed.connect(_on_device_changed)


func _exit_tree() -> void:
	if _input_bus != null:
		_input_bus.input_binding_changed.disconnect(_on_binding_changed)
		_input_bus.input_device_changed.disconnect(_on_device_changed)
		_input_bus = null


func _ready() -> void:
	for problem in tuning.validate():
		push_error("hud_tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	update_icons()


## The icon for a roster slot, or null if there is none yet.
func icon_for(slot: int) -> ReceiverIcon:
	return _icons[slot] if slot >= 0 and slot < _icons.size() else null


## Places, labels and shows or hides every icon.
func update_icons() -> void:
	var ball_ok := ball != null and is_instance_valid(ball)
	var receivers: Array = ball.receivers_by_slot if ball_ok else []
	var can_show := ball_ok and ball.accepts_pass_input() and camera != null \
		and is_instance_valid(camera) and camera.is_inside_tree()
	while _icons.size() < receivers.size():
		var icon := ReceiverIcon.new()
		icon.name = "Slot%d" % (_icons.size() + 1)
		add_child(icon)
		_icons.append(icon)
	var k := get_viewport_rect().size.y / HudTuning.REFERENCE_HEIGHT_PX
	var screen := get_viewport_rect()
	for slot in _icons.size():
		var icon := _icons[slot]
		var r: Variant = receivers[slot] if slot < receivers.size() else null
		var visible_now := can_show and r != null and is_instance_valid(r) and (r as Node).is_inside_tree()
		if visible_now:
			var head: Vector3 = (r as Node3D).global_position + Vector3.UP * tuning.icon_height_m
			if camera.is_position_behind(head):
				visible_now = false
			else:
				var p := camera.unproject_position(head)
				visible_now = screen.has_point(p)
				icon.configure(tuning.shape_for(slot), tuning.color_for(slot), _label_for(slot),
					tuning.icon_size_px * k, roundi(tuning.icon_font_size * k), tuning.outline_color,
					tuning.text_color)
				icon.position = p - icon.size / 2.0
		icon.visible = visible_now


func _on_binding_changed(_action: StringName) -> void:
	_labels.clear()


func _on_device_changed(_device_type: StringName, _device_id: int) -> void:
	_labels.clear()


func _label_for(slot: int) -> String:
	if not _labels.has(slot):
		_labels[slot] = _lookup_label(slot)
	return _labels[slot]


func _lookup_label(slot: int) -> String:
	var action := StringName("pass_%d" % (slot + 1))
	var service := get_node_or_null(^"/root/InputService")
	if service != null and service.has_method(&"get_prompt_label"):
		var label: String = service.get_prompt_label(action)
		if not label.is_empty():
			return label
	return str(slot + 1)
