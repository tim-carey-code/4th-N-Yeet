# Photo Mode (issue #184, docs/gdd/11): opened from the pause menu. The match
# stays frozen; this node flies a bounded free camera around the stadium, can
# hide the match HUD and cycles colour filters, for clean screenshots.
#
# It runs only while the tree is paused (PROCESS_MODE_WHEN_PAUSED), so it never
# advances physics or the game clocks. It reads the pad and keyboard directly
# (no input actions), so project.godot is untouched.
#
# Controls
#   Pad:      left stick pan, right stick look, triggers down/up, bumpers zoom,
#             Y next filter, X hide or show the HUD, B back to Pause.
#   Keyboard: WASD pan, Q/E down/up, arrows or right mouse drag look,
#             Z/C zoom, F next filter, H hide or show the HUD, Esc back.
#
# Enter and exit restore the match camera, the HUD's visibility and the
# environment's colour adjustment exactly as they were.
class_name PhotoMode
extends Node

const DEFAULT_TUNING := preload("res://data/match/photo_mode_tuning.tres")
const HINT_KEYS: Array[StringName] = [&"HUD_PHOTO_HINT_MOVE", &"HUD_PHOTO_HINT_LOOK",
		&"HUD_PHOTO_HINT_ZOOM", &"HUD_PHOTO_HINT_FILTER", &"HUD_PHOTO_HINT_HUD",
		&"HUD_PHOTO_HINT_BACK"]

## Photo Mode closed; the pause menu should come back.
signal exited

@export var tuning: PhotoModeTuning = DEFAULT_TUNING

var arena: ArenaData = null

var _source_camera: Camera3D = null
var _environment: Environment = null
var _hud_nodes: Array[Node] = []
var _camera: Camera3D = null
var _layer: CanvasLayer = null
var _hint: Label = null
var _filter_label: Label = null
var _active := false
var _hud_hidden := false
var _filter_index := 0
var _yaw := 0.0
var _pitch := 0.0
var _saved_hud_visible: Array[bool] = []
var _saved_adjustment: Array = []
var _mouse_drag := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	if tuning != null:
		for problem: String in tuning.validate():
			push_error("PhotoMode: invalid tuning: %s" % problem)
	set_process(false)


## source_camera is the match camera to return to; environment is the world's
## (may be null); hud_nodes are the CanvasLayers or Controls the HUD toggle hides.
func setup(p_arena: ArenaData, source_camera: Camera3D, environment: Environment,
		hud_nodes: Array[Node]) -> void:
	arena = p_arena
	_source_camera = source_camera
	_environment = environment
	_hud_nodes = hud_nodes


func is_active() -> bool:
	return _active


func is_hud_hidden() -> bool:
	return _hud_hidden


func get_camera() -> Camera3D:
	return _camera


func get_filter_index() -> int:
	return _filter_index


func get_hint_bar() -> Label:
	return _hint


## Starts at the match camera's view, HUD showing, Standard filter.
func enter() -> bool:
	if _active or _source_camera == null or tuning == null or not is_inside_tree():
		return false
	_active = true
	_hud_hidden = false
	_filter_index = 0
	_saved_hud_visible.clear()
	for n: Node in _hud_nodes:
		_saved_hud_visible.append(bool(n.get("visible")) if is_instance_valid(n) else false)
	_saved_adjustment = _read_adjustment()
	_camera = Camera3D.new()
	_camera.name = "PhotoCamera"
	_camera.fov = clampf(_source_camera.fov, tuning.fov_min_deg, tuning.fov_max_deg)
	add_child(_camera)
	_camera.global_transform = _source_camera.global_transform
	var euler := _camera.global_transform.basis.get_euler()
	_pitch = clampf(euler.x, -deg_to_rad(tuning.max_pitch_deg), deg_to_rad(tuning.max_pitch_deg))
	_yaw = euler.y
	_camera.global_position = clamp_position(_camera.global_position)
	_apply_orientation()
	_camera.make_current()
	_build_hint_bar()
	_apply_filter()
	set_process(true)
	return true


## Puts everything back and tells the match to reopen the pause menu.
func exit() -> void:
	close()
	exited.emit()


## Puts everything back without announcing it (the match resumed instead).
func close() -> void:
	if not _active:
		return
	_active = false
	set_process(false)
	_mouse_drag = false
	for i in _hud_nodes.size():
		if is_instance_valid(_hud_nodes[i]) and i < _saved_hud_visible.size():
			_hud_nodes[i].set("visible", _saved_hud_visible[i])
	_write_adjustment(_saved_adjustment)
	if _source_camera != null and is_instance_valid(_source_camera) and _source_camera.is_inside_tree():
		_source_camera.make_current()
	if _camera != null:
		_camera.queue_free()
		_camera = null
	if _layer != null:
		_layer.queue_free()
		_layer = null
		_hint = null
		_filter_label = null


## Keeps a position inside the stadium: arena walls (less the margin) and the
## height limits. Works for any ArenaData, so 7v7 and 11v11 both fit.
func clamp_position(pos: Vector3) -> Vector3:
	var out := pos
	out.y = clampf(out.y, tuning.min_height_m, tuning.max_height_m)
	if arena != null:
		var max_x := maxf(arena.total_width_m() / 2.0 - tuning.wall_margin_m, 0.0)
		var max_z := maxf(arena.total_length_m() / 2.0 - tuning.wall_margin_m, 0.0)
		out.x = clampf(out.x, -max_x, max_x)
		out.z = clampf(out.z, -max_z, max_z)
	return out


func clamp_fov(value: float) -> float:
	return clampf(value, tuning.fov_min_deg, tuning.fov_max_deg)


## One step of the free camera. move: x right, y up, z forward (each -1 to 1);
## look: x turn right, y look up (each -1 to 1, scaled by look speed);
## zoom: +1 widens the view, -1 narrows it.
func step(delta: float, move: Vector3, look: Vector2, zoom: float) -> void:
	if not _active or delta <= 0.0:
		return
	_turn(look.x * deg_to_rad(tuning.look_speed_deg_s) * delta,
			look.y * deg_to_rad(tuning.look_speed_deg_s) * delta)
	var flat := Basis(Vector3.UP, _yaw)
	var dir := flat * Vector3(move.x, 0.0, -move.z) + Vector3.UP * move.y
	_camera.global_position = clamp_position(_camera.global_position + dir * tuning.move_speed_mps * delta)
	_camera.fov = clamp_fov(_camera.fov + zoom * tuning.fov_speed_deg_s * delta)


## Turns the view by radians (right and up are positive); pitch is limited.
func _turn(yaw_right: float, pitch_up: float) -> void:
	_yaw -= yaw_right
	var limit := deg_to_rad(tuning.max_pitch_deg)
	_pitch = clampf(_pitch + pitch_up, -limit, limit)
	_apply_orientation()


func _apply_orientation() -> void:
	if _camera != null:
		_camera.global_transform.basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))


## Moves to the next filter, wrapping round. Returns the new index.
func next_filter() -> int:
	_filter_index = (_filter_index + 1) % maxi(tuning.filter_count(), 1)
	_apply_filter()
	return _filter_index


## Hides or shows the match HUD (and this mode's own hint bar, so a screenshot is clean).
func toggle_hud() -> void:
	if not _active:
		return
	_hud_hidden = not _hud_hidden
	for i in _hud_nodes.size():
		if is_instance_valid(_hud_nodes[i]):
			var was: bool = _saved_hud_visible[i] if i < _saved_hud_visible.size() else true
			_hud_nodes[i].set("visible", was and not _hud_hidden)
	if _layer != null:
		_layer.visible = not _hud_hidden


func _process(delta: float) -> void:
	if not _active:
		return
	var move := Vector3.ZERO
	var look := Vector2.ZERO
	var zoom := 0.0
	for pad: int in Input.get_connected_joypads():
		move.x += _dead(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X))
		move.z -= _dead(Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		look.x += _dead(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X))
		look.y -= _dead(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		move.y += Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
		zoom += float(Input.is_joy_button_pressed(pad, JOY_BUTTON_RIGHT_SHOULDER)) \
				- float(Input.is_joy_button_pressed(pad, JOY_BUTTON_LEFT_SHOULDER))
	move.x += _key(KEY_D) - _key(KEY_A)
	move.z += _key(KEY_W) - _key(KEY_S)
	move.y += _key(KEY_E) - _key(KEY_Q)
	look.x += _key(KEY_RIGHT) - _key(KEY_LEFT)
	look.y += _key(KEY_UP) - _key(KEY_DOWN)
	zoom += _key(KEY_C) - _key(KEY_Z)
	var flat_move := Vector2(move.x, move.z).limit_length(1.0)
	step(delta, Vector3(flat_move.x, clampf(move.y, -1.0, 1.0), flat_move.y),
			look.limit_length(1.0), clampf(zoom, -1.0, 1.0))


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_mouse_drag = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and _mouse_drag:
		var rel := (event as InputEventMouseMotion).relative
		var k := deg_to_rad(tuning.mouse_look_deg_px)
		_turn(rel.x * k, -rel.y * k)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or event.is_echo() or not event.is_pressed():
		return
	var handled := true
	if event.is_action_pressed(&"ui_cancel") or (InputMap.has_action(&"pause") and event.is_action_pressed(&"pause")):
		exit()
	elif _is_joy_button(event, JOY_BUTTON_Y) or _is_key(event, KEY_F):
		next_filter()
	elif _is_joy_button(event, JOY_BUTTON_X) or _is_key(event, KEY_H):
		toggle_hud()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _dead(v: float) -> float:
	return 0.0 if absf(v) < tuning.stick_deadzone else v


static func _key(code: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(code) else 0.0


static func _is_joy_button(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button


static func _is_key(event: InputEvent, code: Key) -> bool:
	return event is InputEventKey and (event as InputEventKey).physical_keycode == code


func _read_adjustment() -> Array:
	if _environment == null:
		return []
	return [_environment.adjustment_enabled, _environment.adjustment_brightness,
			_environment.adjustment_contrast, _environment.adjustment_saturation]


func _write_adjustment(values: Array) -> void:
	if _environment == null or values.size() != 4:
		return
	_environment.adjustment_enabled = values[0]
	_environment.adjustment_brightness = values[1]
	_environment.adjustment_contrast = values[2]
	_environment.adjustment_saturation = values[3]


func _apply_filter() -> void:
	if _environment != null:
		if _filter_index == 0:
			# Standard is the game's own look: put back whatever the world had.
			_write_adjustment(_saved_adjustment)
		else:
			_environment.adjustment_enabled = true
			_environment.adjustment_brightness = tuning.filter_brightness[_filter_index]
			_environment.adjustment_contrast = tuning.filter_contrast[_filter_index]
			_environment.adjustment_saturation = tuning.filter_saturation[_filter_index]
	_refresh_texts()


func _build_hint_bar() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "PhotoModeLayer"
	_layer.layer = 4
	add_child(_layer)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_top = -64
	box.offset_bottom = -12
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(box)
	_filter_label = _make_label(box, 16)
	_hint = _make_label(box, 14)
	_refresh_texts()


func _make_label(parent: Control, px: int) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", px)
	label.add_theme_color_override(&"font_color", Color.WHITE)
	label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override(&"outline_size", 6)
	parent.add_child(label)
	return label


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_refresh_texts()


func _refresh_texts() -> void:
	if _hint == null or _filter_label == null:
		return
	var parts := PackedStringArray()
	for key: StringName in HINT_KEYS:
		parts.append(String(TranslationServer.translate(key)))
	_hint.text = "   ".join(parts)
	_filter_label.text = "%s: %s" % [String(TranslationServer.translate(&"HUD_PHOTO_MODE")),
			String(TranslationServer.translate(StringName(tuning.filter_name_keys[_filter_index])))]
