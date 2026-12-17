# Instant Replay viewer (issue #261): opened from the pause menu, it plays back a
# clip the ReplayRecorder took (this play, or the last one) by moving every body,
# the ball and its mesh to the recorded transforms. The match stays frozen: this
# node runs only while the tree is paused (PROCESS_MODE_WHEN_PAUSED) and never
# touches rules, the clock or stats.
#
# Enter saves every transform it will move, the HUD's visibility and the camera;
# exit and close put them all back exactly. The character clips are not played
# (the tree is paused), so bodies glide in their paused pose; where they stand
# and face is exact.
#
# Controls (read directly, like Photo Mode, so project.godot is untouched)
#   Pad:      A play/pause, LB/RB scrub, Y speed, X restart, View switch play,
#             R3 camera, right stick orbit, triggers zoom, B back.
#   Keyboard: Space play/pause, Left/Right scrub, F speed, R restart, Tab switch
#             play, C camera, A/D/W/S or right mouse drag orbit, Q/E zoom, Esc back.
# The bar's buttons do the same with the mouse. They take no keyboard focus, so
# the arrow keys always scrub.
class_name InstantReplay
extends Node

const DEFAULT_TUNING := preload("res://data/match/replay_tuning.tres")
const UI_TUNING := preload("res://data/ui/end_of_game_tuning.tres")

enum Which { CURRENT, PREVIOUS }
enum CameraMode { FOLLOW, ORBIT }

## The viewer closed; the pause menu should come back.
signal exited

@export var tuning: ReplayTuning = DEFAULT_TUNING
@export var ui_tuning: EndOfGameTuning = UI_TUNING

var recorder: ReplayRecorder = null
var ball: Ball = null
var rosters: Array = []

var _source_camera: Camera3D = null
var _hud_nodes: Array[Node] = []
var _camera: Camera3D = null
var _active := false
var _clip: ReplayClip = null
var _which := Which.CURRENT
var _t := 0.0
var _playing := false
var _speed_index := 0
var _camera_mode := CameraMode.FOLLOW
var _follow_offset := Vector3.ZERO
var _follow_basis := Basis.IDENTITY
var _yaw := 0.0
var _pitch := 0.0
var _distance := 10.0
var _saved_frame: Array = []
var _saved_hud_visible: Array[bool] = []
var _mouse_drag := false
var _updating_slider := false
var _connected_viewport: Viewport = null

var _layer: CanvasLayer = null
var _bar: PanelContainer = null
var _column: VBoxContainer = null
var _top_row: HBoxContainer = null
var _button_row: HBoxContainer = null
var _header: Label = null
var _time_label: Label = null
var _slider: HSlider = null
var _hint: Label = null
var _hint_keys: Label = null
var _play_btn: Button = null
var _rewind_btn: Button = null
var _forward_btn: Button = null
var _speed_btn: Button = null
var _restart_btn: Button = null
var _switch_btn: Button = null
var _camera_btn: Button = null
var _back_btn: Button = null
var _buttons: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	if tuning != null:
		for problem: String in tuning.validate():
			push_error("InstantReplay: invalid tuning: %s" % problem)
	set_process(false)


func _exit_tree() -> void:
	close()


## source_camera is the match camera to return to; hud_nodes are the CanvasLayers
## or Controls hidden while replaying.
func setup(p_recorder: ReplayRecorder, p_ball: Ball, p_rosters: Array,
		source_camera: Camera3D, hud_nodes: Array[Node]) -> void:
	recorder = p_recorder
	ball = p_ball
	rosters = p_rosters
	_source_camera = source_camera
	_hud_nodes = hud_nodes


func is_active() -> bool:
	return _active


func is_playing() -> bool:
	return _playing


func get_which() -> Which:
	return _which


func get_camera_mode() -> CameraMode:
	return _camera_mode


func get_camera() -> Camera3D:
	return _camera


func get_bar() -> PanelContainer:
	return _bar


func get_buttons() -> Array[Button]:
	return _buttons


func get_slider() -> HSlider:
	return _slider


## The pad controls line and the keyboard controls line under the buttons.
func get_hint() -> Label:
	return _hint


func get_hint_keys() -> Label:
	return _hint_keys


## Seconds into the clip.
func get_time() -> float:
	return _t


func get_duration() -> float:
	return _clip.duration_s() if _clip != null else 0.0


func get_speed() -> float:
	return tuning.speeds[_speed_index]


## True when both this play and the last play have frames to show.
func can_switch() -> bool:
	return recorder != null and _clip_of(Which.CURRENT) != null and _clip_of(Which.PREVIOUS) != null


## Opens the viewer on this play (or the last play), playing from the start.
## False when there is nothing recorded or it is already open. Falls back to the
## other clip when the one asked for is empty.
func enter(which := Which.CURRENT) -> bool:
	if _active or recorder == null or ball == null or not is_instance_valid(ball) \
			or _source_camera == null or tuning == null or not is_inside_tree():
		return false
	var wanted := which
	if _clip_of(wanted) == null:
		wanted = Which.PREVIOUS if which == Which.CURRENT else Which.CURRENT
	if _clip_of(wanted) == null:
		return false
	_active = true
	_which = wanted
	_clip = _clip_of(wanted)
	_saved_frame = ReplayRecorder.snapshot(ball, rosters)
	_saved_hud_visible.clear()
	for n: Node in _hud_nodes:
		_saved_hud_visible.append(bool(n.get("visible")) if is_instance_valid(n) else false)
		if is_instance_valid(n):
			n.set("visible", false)
	_speed_index = tuning.default_speed_index
	_camera_mode = CameraMode.FOLLOW
	_set_replayed_interpolation(false)
	_camera = Camera3D.new()
	_camera.name = "ReplayCamera"
	# Driven from _process, not the physics tick (#548).
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.fov = _source_camera.fov
	add_child(_camera)
	_follow_offset = _source_camera.global_position - ball.global_position
	_follow_basis = _source_camera.global_transform.basis
	_camera.global_transform = Transform3D(_follow_basis, _source_camera.global_position)
	_start_orbit_from_offset()
	_camera.make_current()
	_build_bar()
	apply_sizes(_screen_height())
	var viewport := get_viewport()
	if viewport != null:
		if not viewport.size_changed.is_connected(_on_viewport_resized):
			viewport.size_changed.connect(_on_viewport_resized)
		_connected_viewport = viewport
	_playing = true
	set_process(true)
	seek(0.0)
	return true


## Puts everything back and tells the match to reopen the pause menu.
func exit() -> void:
	close()
	exited.emit()


## Puts every transform, the HUD and the camera back exactly, without announcing
## it (the match resumed instead).
func close() -> void:
	if not _active:
		return
	_active = false
	_playing = false
	_mouse_drag = false
	set_process(false)
	if is_instance_valid(_connected_viewport) and _connected_viewport.size_changed.is_connected(_on_viewport_resized):
		_connected_viewport.size_changed.disconnect(_on_viewport_resized)
	_connected_viewport = null
	if is_instance_valid(ball) and ball.is_inside_tree():
		ReplayRecorder.apply(_saved_frame, ball, rosters)
	_set_replayed_interpolation(true)
	for i in _hud_nodes.size():
		if is_instance_valid(_hud_nodes[i]) and i < _saved_hud_visible.size():
			_hud_nodes[i].set("visible", _saved_hud_visible[i])
	if _source_camera != null and is_instance_valid(_source_camera) and _source_camera.is_inside_tree():
		_source_camera.make_current()
	if _camera != null:
		if is_instance_valid(_camera):
			_camera.queue_free()
		_camera = null
	if _layer != null:
		if is_instance_valid(_layer):
			_layer.queue_free()
		_layer = null
	_bar = null
	_column = null
	_top_row = null
	_button_row = null
	_buttons.clear()
	_clip = null
	_saved_frame = []


# --- Playback ---

## Moves the playhead to t seconds into the clip (clamped) and shows that frame.
func seek(t: float) -> void:
	if not _active or _clip == null:
		return
	_t = clampf(t, 0.0, _clip.duration_s())
	ReplayRecorder.apply(_clip.sample(_clip.start_s() + _t), ball, rosters)
	_update_camera()
	_refresh_bar()


## Advances the playhead by delta real seconds at the playback speed. At the end
## it stops. Called every frame; public so tests can drive it.
func advance(delta: float) -> void:
	if not _active or not _playing or delta <= 0.0:
		return
	var next := _t + delta * get_speed()
	if next >= _clip.duration_s():
		next = _clip.duration_s()
		_playing = false
	seek(next)
	_refresh_texts()


## Plays or pauses. At the end of the clip it starts over instead.
func toggle_play() -> void:
	if not _active:
		return
	if not _playing and _t >= _clip.duration_s() - 0.0001:
		seek(0.0)
	_playing = not _playing
	_refresh_texts()


## Steps the playhead by direction (+1 forward, -1 back) scrub steps and pauses.
func scrub(direction: int) -> void:
	if not _active:
		return
	_playing = false
	seek(_t + float(direction) * tuning.scrub_step_s)
	_refresh_texts()


## Next playback speed, wrapping round. Returns the new speed.
func cycle_speed() -> float:
	_speed_index = (_speed_index + 1) % tuning.speeds.size()
	_refresh_texts()
	return get_speed()


## Back to the start of the clip, playing.
func restart() -> void:
	if not _active:
		return
	seek(0.0)
	_playing = true
	_refresh_texts()


## Swaps between this play and the last play, from the start. False when only
## one of them has frames.
func switch_clip() -> bool:
	if not _active or not can_switch():
		return false
	_which = Which.PREVIOUS if _which == Which.CURRENT else Which.CURRENT
	_clip = _clip_of(_which)
	seek(0.0)
	_playing = true
	_refresh_texts()
	return true


## Follow (the match camera's view, moving with the ball) or Orbit (around the ball).
func cycle_camera() -> CameraMode:
	if not _active:
		return _camera_mode
	_camera_mode = CameraMode.ORBIT if _camera_mode == CameraMode.FOLLOW else CameraMode.FOLLOW
	if _camera_mode == CameraMode.FOLLOW:
		_camera.global_transform.basis = _follow_basis
	_update_camera()
	_refresh_texts()
	return _camera_mode


## Orbit camera: look.x turns right, look.y looks up (each -1 to 1, scaled by the
## look speed); zoom +1 moves away. Pitch and distance stay inside the tuning limits.
func orbit(delta: float, look: Vector2, zoom: float) -> void:
	if not _active or _camera_mode != CameraMode.ORBIT or delta <= 0.0:
		return
	_turn(look.x * deg_to_rad(tuning.look_speed_deg_s) * delta,
			look.y * deg_to_rad(tuning.look_speed_deg_s) * delta)
	_distance = clampf(_distance + zoom * tuning.orbit_zoom_speed_mps * delta,
			tuning.orbit_distance_min_m, tuning.orbit_distance_max_m)
	_update_camera()


func _turn(yaw_right: float, pitch_up: float) -> void:
	_yaw -= yaw_right
	_pitch = clampf(_pitch + pitch_up, deg_to_rad(tuning.orbit_pitch_min_deg),
			deg_to_rad(tuning.orbit_pitch_max_deg))
	_update_camera()


func _start_orbit_from_offset() -> void:
	var length := maxf(_follow_offset.length(), 0.001)
	_distance = clampf(length, tuning.orbit_distance_min_m, tuning.orbit_distance_max_m)
	_yaw = atan2(_follow_offset.x, _follow_offset.z)
	_pitch = clampf(asin(clampf(_follow_offset.y / length, -1.0, 1.0)),
			deg_to_rad(tuning.orbit_pitch_min_deg), deg_to_rad(tuning.orbit_pitch_max_deg))


func _update_camera() -> void:
	if _camera == null or ball == null or not is_instance_valid(ball):
		return
	var focus := ball.global_position
	if _camera_mode == CameraMode.FOLLOW:
		_camera.global_position = focus + _follow_offset
		return
	var dir := Vector3(cos(_pitch) * sin(_yaw), sin(_pitch), cos(_pitch) * cos(_yaw))
	_camera.global_position = focus + dir * _distance
	if _camera.is_inside_tree() and not _camera.global_position.is_equal_approx(focus):
		_camera.look_at(focus, Vector3.UP)


## The replay sets bodies and the ball straight from recorded frames each
## rendered frame, so physics interpolation (#548) would smear them toward the
## last tick. Turn it off while replaying; turning it back on also cuts the
## nodes to their restored pose with no glide.
func _set_replayed_interpolation(on: bool) -> void:
	var mode := Node.PHYSICS_INTERPOLATION_MODE_INHERIT if on else Node.PHYSICS_INTERPOLATION_MODE_OFF
	var nodes: Array[Node3D] = []
	for roster: Array in rosters:
		for body: Node3D in roster:
			if is_instance_valid(body):
				nodes.append(body)
	if ball != null and is_instance_valid(ball):
		nodes.append(ball)
	for n: Node3D in nodes:
		n.physics_interpolation_mode = mode
		if on:
			n.reset_physics_interpolation()


func _clip_of(which: Which) -> ReplayClip:
	if recorder == null:
		return null
	var clip := recorder.current if which == Which.CURRENT else recorder.previous
	return clip if clip != null and not clip.is_empty() else null


# --- Input ---

func _process(delta: float) -> void:
	if not _active:
		return
	var look := Vector2.ZERO
	var zoom := 0.0
	for pad: int in Input.get_connected_joypads():
		look.x += _dead(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X))
		look.y -= _dead(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		zoom += Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
	look.x += _key(KEY_D) - _key(KEY_A)
	look.y += _key(KEY_W) - _key(KEY_S)
	zoom += _key(KEY_E) - _key(KEY_Q)
	advance(delta)
	orbit(delta, look.limit_length(1.0), clampf(zoom, -1.0, 1.0))


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_mouse_drag = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and _mouse_drag and _camera_mode == CameraMode.ORBIT:
		var rel := (event as InputEventMouseMotion).relative
		var k := deg_to_rad(tuning.mouse_look_deg_px)
		_turn(rel.x * k, -rel.y * k)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or event.is_echo() or not event.is_pressed():
		return
	var handled := true
	if event.is_action_pressed(&"ui_cancel") or (InputMap.has_action(&"pause") and event.is_action_pressed(&"pause")):
		exit()
	elif _is_joy_button(event, JOY_BUTTON_A) or _is_key(event, KEY_SPACE):
		toggle_play()
	elif _is_joy_button(event, JOY_BUTTON_LEFT_SHOULDER) or _is_key(event, KEY_LEFT):
		scrub(-1)
	elif _is_joy_button(event, JOY_BUTTON_RIGHT_SHOULDER) or _is_key(event, KEY_RIGHT):
		scrub(1)
	elif _is_joy_button(event, JOY_BUTTON_Y) or _is_key(event, KEY_F):
		cycle_speed()
	elif _is_joy_button(event, JOY_BUTTON_X) or _is_key(event, KEY_R):
		restart()
	elif _is_joy_button(event, JOY_BUTTON_BACK) or _is_key(event, KEY_TAB):
		switch_clip()
	elif _is_joy_button(event, JOY_BUTTON_RIGHT_STICK) or _is_key(event, KEY_C):
		cycle_camera()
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


# --- The bar ---

func _build_bar() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "InstantReplayLayer"
	_layer.layer = 4
	add_child(_layer)
	_bar = PanelContainer.new()
	_bar.name = "ReplayBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = ui_tuning.panel_color
	style.set_corner_radius_all(ui_tuning.panel_corner_px)
	_bar.add_theme_stylebox_override(&"panel", style)
	_layer.add_child(_bar)
	_column = VBoxContainer.new()
	_column.name = "Layout"
	_bar.add_child(_column)

	_top_row = HBoxContainer.new()
	_top_row.name = "TopRow"
	_column.add_child(_top_row)
	var top := _top_row
	_header = _make_label(top)
	_header.add_theme_color_override(&"font_color", ui_tuning.accent_color)
	_slider = HSlider.new()
	_slider.name = "Scrubber"
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.step = 0.01
	_slider.min_value = 0.0
	_slider.max_value = maxf(get_duration(), 0.01)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(_on_slider_changed)
	top.add_child(_slider)
	_time_label = _make_label(top)

	var row := HBoxContainer.new()
	_button_row = row
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_child(row)
	_play_btn = _make_button(row, toggle_play)
	_rewind_btn = _make_button(row, scrub.bind(-1))
	_forward_btn = _make_button(row, scrub.bind(1))
	_speed_btn = _make_button(row, cycle_speed)
	_restart_btn = _make_button(row, restart)
	_switch_btn = _make_button(row, switch_clip)
	_camera_btn = _make_button(row, cycle_camera)
	_back_btn = _make_button(row, exit)
	_buttons = [_play_btn, _rewind_btn, _forward_btn, _speed_btn, _restart_btn,
			_switch_btn, _camera_btn, _back_btn]

	# Two short lines that never wrap, so the bar's height is known.
	_hint = _make_label(_column)
	_hint_keys = _make_label(_column)
	for line: Label in [_hint, _hint_keys]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refresh_texts()


func _make_label(parent: Control) -> Label:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", ui_tuning.text_color)
	parent.add_child(label)
	return label


func _make_button(parent: Control, handler: Callable) -> Button:
	var btn := Button.new()
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var normal := StyleBoxFlat.new()
	normal.bg_color = ui_tuning.button_color
	normal.set_corner_radius_all(ui_tuning.panel_corner_px)
	var hover := StyleBoxFlat.new()
	hover.bg_color = ui_tuning.button_focus_color
	hover.set_corner_radius_all(ui_tuning.panel_corner_px)
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", hover)
	btn.add_theme_stylebox_override(&"pressed", hover)
	btn.add_theme_color_override(&"font_color", ui_tuning.text_color)
	btn.pressed.connect(handler)
	parent.add_child(btn)
	return btn


func _screen_height() -> float:
	var viewport := get_viewport()
	return viewport.get_visible_rect().size.y if viewport != null else EndOfGameTuning.REFERENCE_HEIGHT_PX


func _on_viewport_resized() -> void:
	apply_sizes(_screen_height())


## Scales the bar's fonts, padding and size for a viewport height (720 p = 1:1),
## never below the readable minimum font. Public so tests can try screen sizes.
func apply_sizes(screen_height: float) -> void:
	if _bar == null:
		return
	var k := maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var px := maxi(ui_tuning.min_font_px, roundi(ui_tuning.stats_font_size * k))
	var hint_px := maxi(ui_tuning.min_font_px, roundi(ui_tuning.stats_font_size * 0.8 * k))
	var gap := roundi(ui_tuning.button_gap_px * 0.4 * k)
	for label: Label in [_header, _time_label]:
		label.add_theme_font_size_override(&"font_size", px)
	_hint.add_theme_font_size_override(&"font_size", hint_px)
	_hint_keys.add_theme_font_size_override(&"font_size", hint_px)
	for btn: Button in _buttons:
		btn.add_theme_font_size_override(&"font_size", px)
		btn.custom_minimum_size = Vector2(0.0, ui_tuning.button_min_size_px.y * 0.6 * k)
	_column.add_theme_constant_override(&"separation", gap)
	_top_row.add_theme_constant_override(&"separation", gap * 2)
	_button_row.add_theme_constant_override(&"separation", gap)
	_slider.custom_minimum_size = Vector2(160.0 * k, 0.0)
	var style := _bar.get_theme_stylebox(&"panel") as StyleBoxFlat
	if style != null:
		style.content_margin_left = ui_tuning.panel_padding_px.x * 0.5 * k
		style.content_margin_right = ui_tuning.panel_padding_px.x * 0.5 * k
		style.content_margin_top = ui_tuning.panel_padding_px.y * 0.4 * k
		style.content_margin_bottom = ui_tuning.panel_padding_px.y * 0.4 * k
	# Along the bottom of the screen, as wide as the screen with a small margin.
	var margin := roundi(12.0 * k)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, margin)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _on_slider_changed(value: float) -> void:
	if _updating_slider:
		return
	_playing = false
	seek(value)
	_refresh_texts()


func _refresh_bar() -> void:
	if _slider == null:
		return
	_updating_slider = true
	_slider.max_value = maxf(get_duration(), 0.01)
	_slider.value = _t
	_updating_slider = false
	_refresh_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_refresh_texts()


func _refresh_texts() -> void:
	if _bar == null or _clip == null:
		return
	_header.text = "%s: %s" % [_t_key(&"HUD_REPLAY"), _t_key(
			&"HUD_REPLAY_THIS_PLAY" if _which == Which.CURRENT else &"HUD_REPLAY_LAST_PLAY")]
	_time_label.text = _t_key(&"HUD_REPLAY_TIME") % [("%.1f" % _t), ("%.1f" % get_duration())]
	_play_btn.text = _t_key(&"HUD_REPLAY_PAUSE" if _playing else &"HUD_REPLAY_PLAY")
	_rewind_btn.text = _t_key(&"HUD_REPLAY_REWIND")
	_forward_btn.text = _t_key(&"HUD_REPLAY_FORWARD")
	_speed_btn.text = _t_key(&"HUD_REPLAY_SPEED") % str(get_speed()).trim_suffix(".0")
	_restart_btn.text = _t_key(&"HUD_REPLAY_RESTART")
	_switch_btn.text = _t_key(&"HUD_REPLAY_SWITCH")
	_switch_btn.disabled = not can_switch()
	_camera_btn.text = "%s: %s" % [_t_key(&"HUD_REPLAY_CAMERA"), _t_key(
			&"HUD_REPLAY_CAMERA_FOLLOW" if _camera_mode == CameraMode.FOLLOW else &"HUD_REPLAY_CAMERA_ORBIT")]
	_back_btn.text = _t_key(&"HUD_REPLAY_BACK")
	_hint.text = _t_key(&"HUD_REPLAY_HINT_PAD")
	_hint_keys.text = _t_key(&"HUD_REPLAY_HINT_KEYS")


static func _t_key(key: StringName) -> String:
	return String(TranslationServer.translate(key))
