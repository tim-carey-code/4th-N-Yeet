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
## The arena, for the wall-catch window cue (#479). Null: no wall cue.
var arena: ArenaData = null
## How close to a wall a receiver may wall-catch, for that cue.
@export var wall_tuning: WallMoveTuning = preload("res://data/players/wall_move_tuning.tres")

var _icons: Array[ReceiverIcon] = []
## Button labels by slot; cleared when bindings or the device change.
var _labels: Dictionary = {}
var _input_bus: Node = null
## Seconds for the pulses and blinks of the pass window cues.
var _clock := 0.0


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


func _process(delta: float) -> void:
	update_icons(delta)


## The icon for a roster slot, or null if there is none yet.
func icon_for(slot: int) -> ReceiverIcon:
	return _icons[slot] if slot >= 0 and slot < _icons.size() else null


## Places, labels and shows or hides every icon. `delta` advances the pulses.
func update_icons(delta := 0.0) -> void:
	_clock += delta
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
	var defenders := _defender_positions() if can_show else []
	var qb_pos: Vector3 = (ball.holder as Node3D).global_position if can_show and ball.holder is Node3D else Vector3.ZERO
	var max_range := ball.pass_tuning.max_range_m(ball.holder_throw_power()) if can_show and ball.pass_tuning != null else INF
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
				var flags := PassWindow.evaluate(qb_pos, (r as Node3D).global_position, defenders, arena,
						max_range, wall_tuning.wall_catch_range_m if wall_tuning != null else 0.0, tuning)
				icon.set_window(flags, tuning)
				_apply_motion(icon, flags)
		icon.visible = visible_now


## The pulse of an open icon, the blink of a double-covered one and the dimming
## of an out-of-range one (#479): size and opacity, not only color.
func _apply_motion(icon: ReceiverIcon, flags: int) -> void:
	icon.pivot_offset = icon.size / 2.0
	var s := 1.0
	var alpha := 1.0
	if flags & PassWindow.OPEN:
		s = 1.0 + (tuning.open_pulse_scale - 1.0) * 0.5 * (1.0 + sin(_clock * TAU * tuning.open_pulse_hz))
	if flags & PassWindow.COVERED:
		alpha = lerpf(tuning.covered_blink_alpha, 1.0, 0.5 * (1.0 + sin(_clock * TAU * tuning.covered_blink_hz)))
	if flags & PassWindow.OUT_OF_RANGE:
		alpha = minf(alpha, tuning.out_of_range_alpha)
	icon.scale = Vector2(s, s)
	icon.modulate.a = alpha


## The other team's positions: anyone who could cover a receiver.
func _defender_positions() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for node in get_tree().get_nodes_in_group(BallCatcher.GROUP):
		var c := node as BallCatcher
		if c != null and c.team != ball.team:
			out.append(c.global_position)
	return out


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
