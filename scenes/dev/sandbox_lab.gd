# Dev Sandbox Lab (issue #502): interactive playground for inspecting
# animations, procedural carrier moves, throws, wall moves, and tackles
# on the real 7v7 field with slow-mo and an orbit/follow camera.
class_name SandboxLab
extends Node3D

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const YEET_TUNING := preload("res://data/rules/yeet_meter_tuning.tres")
const EventsBus := preload("res://scripts/autoload/events.gd")
const MAIN_MENU_PATH := "res://scenes/menus/main_menu.tscn"

const CARRIER_SPAWN := Vector3(0.0, 0.1, -10.0)
const TACKLER_SPAWN_STATIONARY_M := 3.5
const TACKLER_SPAWN_CHARGING_M := 7.0
const TACKLE_RANGE_M := 1.6
const TACKLE_COOLDOWN_S := 1.5
const THROW_WINDUP_S := 0.35
## Throw Practice (infinite ball): a fresh real Ball goes into the carrier's hands
## this long after the last one is thrown, fumbled or caught by someone else.
const THROW_REFILL_DELAY_S := 0.5
## A spent ball keeps playing out its flight, then is freed after this long, and
## at most this many are kept at once so they never pile up (Steam Deck friendly).
const SPENT_BALL_LIFETIME_S := 5.0
const MAX_SPENT_BALLS := 4
## Stationary receivers for pass slots 1..3, relative to CARRIER_SPAWN (-z is upfield).
const RECEIVER_OFFSETS: Array[Vector3] = [
	Vector3(-6.0, 0.0, -9.0), Vector3(0.0, 0.0, -16.0), Vector3(6.0, 0.0, -9.0)]
const UPFIELD_DIR := -1
const PANEL_HINT := "F1 / Back: dev panel"

const CAM_MIN_DIST_M := 3.0
const CAM_MAX_DIST_M := 22.0
const CAM_DEFAULT_DIST_M := 7.5
const CAM_DEFAULT_YAW_RAD := 0.35
const CAM_DEFAULT_PITCH_RAD := -0.32
const CAM_MIN_PITCH_RAD := -1.2
const CAM_MAX_PITCH_RAD := -0.1
const CAM_KEY_ORBIT_RAD_S := 2.0
const CAM_DRAG_SENS := 0.008
const CAM_ZOOM_STEP_M := 0.8

const PROCEDURAL_ACTIONS: Array[Dictionary] = [
	{"id": &"move:juke_left", "label": "Move: Juke L"},
	{"id": &"move:juke_right", "label": "Move: Juke R"},
	{"id": &"move:spin", "label": "Move: Spin"},
	{"id": &"move:hurdle", "label": "Move: Hurdle"},
	{"id": &"move:stiff_arm", "label": "Move: Stiff Arm"},
	{"id": &"move:dive", "label": "Move: Dive"},
	{"id": &"action:big_hit", "label": "Action: Big Hit"},
	{"id": &"action:strip", "label": "Action: Strip"},
	{"id": &"action:throw", "label": "Action: Throw"},
]

const OUTCOME_NAMES := {
	Tackle.Outcome.NONE: "NONE",
	Tackle.Outcome.BROKEN_TACKLE: "BROKEN TACKLE",
	Tackle.Outcome.STUMBLE: "STUMBLE",
	Tackle.Outcome.WRAP: "WRAP",
	Tackle.Outcome.BIG_HIT: "BIG HIT",
	Tackle.Outcome.WALL_PIN: "WALL PIN",
	Tackle.Outcome.FUMBLE: "FUMBLE",
}

## Called instead of switching to MainMenu (tests).
var back_handler: Callable = Callable()

@onready var _camera: Camera3D = $Camera
@onready var _hud: CanvasLayer = $Hud

var _events: EventsBus
var _tackle: Tackle
var _carrier: PlayerController
var _tackler: PlayerController

var _tackler_charging := false
var _tackler_cooldown_s := 0.0
var _infinite_turbo := false
var _yeet_mode := false
var _throw_practice := true
var _ball: Ball
var _receivers: Array[PlayerController] = []
var _spent_balls: Array[Dictionary] = []
var _refill_left_s := -1.0
var _clip_preview_active := false
var _throw_preview_left_s := -1.0

var _cam_yaw := CAM_DEFAULT_YAW_RAD
var _cam_pitch := CAM_DEFAULT_PITCH_RAD
var _cam_dist := CAM_DEFAULT_DIST_M
var _dragging_camera := false

var _action_dropdown: OptionButton
var _play_btn: Button
var _slow_mo_slider: HSlider
var _slow_mo_label: Label
var _spawn_tackler_btn: Button
var _tackler_mode_btn: Button
var _infinite_turbo_chk: CheckButton
var _yeet_mode_chk: CheckButton
var _throw_practice_chk: CheckButton
var _reset_btn: Button
var _back_btn: Button
var _status_label: Label
var _panel: PanelContainer
var _panel_hint: Label
var _panel_open := false
var _focus_modes: Dictionary = {}


func _ready() -> void:
	_events = EventsBus.new()
	_events.name = "LabEvents"
	add_child(_events)

	_tackle = Tackle.new()
	_tackle.name = "LabTackle"
	_tackle.events = _events
	_tackle.rng.seed = 7
	add_child(_tackle)
	_tackle.tackle_resolved.connect(_on_tackle_resolved)

	_carrier = PLAYER_SCENE.instantiate() as PlayerController
	_carrier.name = "Carrier"
	_carrier.human_controlled = true
	_carrier.carrier_moves_need_ball = false
	_carrier.events = _events
	_carrier.tackle = _tackle
	_carrier.input_camera = _camera
	add_child(_carrier)
	_carrier.global_position = CARRIER_SPAWN

	_arm_live_play()
	_build_hud()
	_populate_actions()
	set_throw_practice(_throw_practice)
	set_panel_open(false)
	_update_camera(1.0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if _is_panel_toggle(event):
		set_panel_open(not _panel_open)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_camera = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_dist = clampf(_cam_dist - CAM_ZOOM_STEP_M, CAM_MIN_DIST_M, CAM_MAX_DIST_M)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_dist = clampf(_cam_dist + CAM_ZOOM_STEP_M, CAM_MIN_DIST_M, CAM_MAX_DIST_M)
	elif event is InputEventMouseMotion and _dragging_camera:
		var mm := event as InputEventMouseMotion
		_cam_yaw -= mm.relative.x * CAM_DRAG_SENS
		_cam_pitch = clampf(_cam_pitch - mm.relative.y * CAM_DRAG_SENS, CAM_MIN_PITCH_RAD, CAM_MAX_PITCH_RAD)


func _process(delta: float) -> void:
	var unscaled_dt := delta / maxf(Engine.time_scale, 0.01)
	if Input.is_key_pressed(KEY_Q):
		_cam_yaw += CAM_KEY_ORBIT_RAD_S * unscaled_dt
	if Input.is_key_pressed(KEY_E):
		_cam_yaw -= CAM_KEY_ORBIT_RAD_S * unscaled_dt
	_update_camera(clampf(unscaled_dt * 12.0, 0.0, 1.0))

	if _clip_preview_active:
		var vis := _carrier_visual()
		if vis != null and (not vis.animation_player.is_playing() or _carrier.get_speed() > 0.3):
			_restore_animation_tree()


func _physics_process(delta: float) -> void:
	if _infinite_turbo and _carrier != null:
		_carrier.refill_turbo()

	if _throw_preview_left_s >= 0.0:
		_throw_preview_left_s -= delta
		if _throw_preview_left_s <= 0.0:
			_throw_preview_left_s = -1.0
			var vis := _carrier_visual()
			if vis != null:
				vis._on_throw_released(_carrier)

	_step_tackler(delta)
	_step_throw_practice(delta)


func is_panel_open() -> bool:
	return _panel_open


func get_panel() -> PanelContainer:
	return _panel


## Opens or closes the dev panel. Closed: hidden, no focus, no UI input, and the
## carrier is driven by gameplay input. Open: the carrier ignores gameplay input
## so the stick, d-pad and buttons only drive the panel.
func set_panel_open(open: bool) -> void:
	_panel_open = open
	if _panel == null:
		return
	_panel.visible = open
	if _panel_hint != null:
		_panel_hint.visible = not open
	if _carrier != null:
		_carrier.human_controlled = not open
		if _ball != null and is_instance_valid(_ball):
			_ball.forward_passes_disabled = open
		if open:
			_carrier.move_command = Vector3.ZERO
			_carrier.turbo_command = false
	for c: Control in _focus_modes:
		if is_instance_valid(c):
			c.focus_mode = _focus_modes[c] if open else Control.FOCUS_NONE
	if open:
		if _action_dropdown != null:
			_action_dropdown.grab_focus()
	else:
		var vp := get_viewport()
		if vp != null:
			var owner_ctrl := vp.gui_get_focus_owner()
			if owner_ctrl != null:
				owner_ctrl.release_focus()


func _is_panel_toggle(event: InputEvent) -> bool:
	if event is InputEventKey:
		var k := event as InputEventKey
		return k.pressed and not k.echo and k.keycode == KEY_F1
	if event is InputEventJoypadButton:
		var b := event as InputEventJoypadButton
		return b.pressed and b.button_index == JOY_BUTTON_BACK
	return false


func get_action_dropdown() -> OptionButton:
	return _action_dropdown


func get_play_button() -> Button:
	return _play_btn


func get_slow_mo_slider() -> HSlider:
	return _slow_mo_slider


func get_spawn_tackler_button() -> Button:
	return _spawn_tackler_btn


func get_tackler_mode_button() -> Button:
	return _tackler_mode_btn


func get_infinite_turbo_toggle() -> CheckButton:
	return _infinite_turbo_chk


func get_yeet_mode_toggle() -> CheckButton:
	return _yeet_mode_chk


func get_throw_practice_toggle() -> CheckButton:
	return _throw_practice_chk


func is_throw_practice() -> bool:
	return _throw_practice


## The ball the carrier holds (or last held), null when Throw Practice is off.
func get_ball() -> Ball:
	return _ball


func get_receivers() -> Array[PlayerController]:
	return _receivers


func get_spent_ball_count() -> int:
	return _spent_balls.size()


func get_reset_button() -> Button:
	return _reset_btn


func get_back_button() -> Button:
	return _back_btn


func get_carrier() -> PlayerController:
	return _carrier


func get_tackler() -> PlayerController:
	return _tackler


func get_tackle() -> Tackle:
	return _tackle


func get_status_label() -> Label:
	return _status_label


func is_tackler_charging() -> bool:
	return _tackler_charging


## Plays the currently selected item in the Animation / Action dropdown.
func play_selected_action() -> void:
	if _action_dropdown == null or _action_dropdown.item_count == 0:
		return
	var idx := _action_dropdown.selected
	if idx < 0:
		idx = 0
	var meta: Variant = _action_dropdown.get_item_metadata(idx)
	if meta == null:
		return
	trigger_action(StringName(meta))


## Triggers a clip ("clip:<name>"), carrier move ("move:<name>"), or action ("action:<name>").
func trigger_action(action_id: StringName) -> void:
	var vis := _carrier_visual()
	if vis == null:
		return
	var key := String(action_id)
	if key.begins_with("clip:"):
		var clip_name := StringName(key.substr(5))
		if vis.animation_player != null and vis.animation_player.has_animation(clip_name):
			if vis.animation_tree != null:
				vis.animation_tree.active = false
			vis.animation_player.play(clip_name)
			_clip_preview_active = true
			_set_status("Playing clip: %s" % String(clip_name))
		return

	_restore_animation_tree()
	var run_vel := _carrier.global_basis.z * maxf(_carrier.get_speed(), 5.0)
	match key:
		"move:juke_left":
			_carrier.carrier_moves.start_juke(-1, run_vel)
			_carrier.juked.emit(-1)
			_set_status("Move: Juke L")
		"move:juke_right":
			_carrier.carrier_moves.start_juke(1, run_vel)
			_carrier.juked.emit(1)
			_set_status("Move: Juke R")
		"move:spin":
			_carrier.carrier_moves.start_spin(run_vel)
			_carrier.spun.emit()
			_set_status("Move: Spin")
		"move:hurdle":
			_carrier.carrier_moves.start_hurdle()
			_carrier.hurdled.emit()
			_set_status("Move: Hurdle")
		"move:stiff_arm":
			_carrier.carrier_moves.start_stiff_arm(run_vel)
			_carrier.stiff_armed.emit()
			_set_status("Move: Stiff Arm")
		"move:dive":
			_carrier.carrier_moves.start_dive(run_vel)
			_carrier.dove.emit()
			_set_status("Move: Dive")
		"action:big_hit":
			vis.play_action(PlayerVisual.Action.BIG_HIT)
			_set_status("Action: Big Hit")
		"action:strip":
			vis.play_action(PlayerVisual.Action.STRIP)
			_set_status("Action: Strip")
		"action:throw":
			vis._on_throw_started(_carrier, THROW_WINDUP_S)
			vis._on_throw_aimed(_carrier, _carrier.global_basis.z * 15.0, false)
			_throw_preview_left_s = THROW_WINDUP_S
			_set_status("Action: Throw")


## Spawns or replaces the defender dummy ahead of the carrier.
func spawn_tackler() -> PlayerController:
	if _tackler != null and is_instance_valid(_tackler):
		_tackler.queue_free()
		_tackler = null
	_arm_live_play()
	_tackler = PLAYER_SCENE.instantiate() as PlayerController
	_tackler.name = "TacklerDummy"
	_tackler.human_controlled = false
	_tackler.events = _events
	_tackler.tackle = _tackle
	add_child(_tackler)

	var dist := TACKLER_SPAWN_CHARGING_M if _tackler_charging else TACKLER_SPAWN_STATIONARY_M
	var forward := _carrier.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.BACK
	forward = forward.normalized()
	_tackler.global_position = _carrier.global_position + forward * dist
	_tackler.look_at(_carrier.global_position, Vector3.UP, true)
	_tackler_cooldown_s = 0.0
	_set_status("Spawned tackler (%s)" % ("Charging" if _tackler_charging else "Stationary"))
	return _tackler


func set_tackler_charging(charging: bool) -> void:
	_tackler_charging = charging
	if _tackler_mode_btn != null:
		_tackler_mode_btn.text = "Mode: Charging" if _tackler_charging else "Mode: Stationary"


func reset_lab() -> void:
	_restore_animation_tree()
	_throw_preview_left_s = -1.0
	if _tackler != null and is_instance_valid(_tackler):
		_tackler.queue_free()
		_tackler = null
	if _carrier != null:
		_carrier.global_position = CARRIER_SPAWN
		_carrier.velocity = Vector3.ZERO
		_carrier.rotation = Vector3.ZERO
		if _carrier.movement != null:
			_carrier.movement.velocity = Vector3.ZERO
		_carrier.carrier_moves.reset()
		_carrier.refill_turbo()
	_cam_yaw = CAM_DEFAULT_YAW_RAD
	_cam_pitch = CAM_DEFAULT_PITCH_RAD
	_cam_dist = CAM_DEFAULT_DIST_M
	_arm_live_play()
	if _throw_practice:
		_clear_throw_practice()
		_start_throw_practice()
	_set_status("Lab reset")


func back_to_menu() -> void:
	Engine.time_scale = 1.0
	if back_handler.is_valid():
		back_handler.call()
		return
	get_tree().change_scene_to_file.call_deferred(MAIN_MENU_PATH)


## Throw Practice (infinite ball): the carrier always holds a real Ball, and
## every throw goes through the game's own path (pass buttons, windup, PassSolver,
## ThrowMotion pose) to stationary receivers. After a throw a new ball is handed
## over; the old one plays out its flight and is freed.
func set_throw_practice(on: bool) -> void:
	_throw_practice = on
	if _throw_practice_chk != null and _throw_practice_chk.button_pressed != on:
		_throw_practice_chk.set_pressed_no_signal(on)
	_clear_throw_practice()
	if on:
		_start_throw_practice()
		_set_status("Throw Practice: pass buttons throw to the receivers; a new ball arrives after each throw.")
	else:
		_set_status("Throw Practice off")


func _start_throw_practice() -> void:
	for offset: Vector3 in RECEIVER_OFFSETS:
		var r := PLAYER_SCENE.instantiate() as PlayerController
		r.name = "Receiver%d" % (_receivers.size() + 1)
		r.human_controlled = false
		r.events = _events
		r.tackle = _tackle
		var catcher := BallCatcher.new()
		catcher.team = 0
		r.add_child(catcher)
		add_child(r)
		r.global_position = CARRIER_SPAWN + offset
		r.look_at(_carrier.global_position, Vector3.UP, true)
		_receivers.append(r)
	_spawn_ball()


func _clear_throw_practice() -> void:
	_refill_left_s = -1.0
	for entry: Dictionary in _spent_balls:
		if is_instance_valid(entry["ball"]):
			(entry["ball"] as Ball).queue_free()
	_spent_balls.clear()
	if _ball != null and is_instance_valid(_ball):
		_ball.queue_free()
	_ball = null
	if _carrier != null:
		_carrier.ball = null
	for r in _receivers:
		if is_instance_valid(r):
			r.queue_free()
	_receivers.clear()


## A new real Ball in the carrier's hands. Each ball has its own event bus so a
## spent ball landing (match_play_ended) cannot cancel the next ball's windup.
func _spawn_ball() -> void:
	var arena := ($Field as Field).arena if has_node(^"Field") else null
	var bus := EventsBus.new()
	bus.name = "BallEvents"
	var ball := BALL_SCENE.instantiate() as Ball
	ball.name = "PracticeBall"
	ball.add_child(bus)
	ball.events = bus
	ball.team = 0
	ball.human_team = 0
	ball.attack_dir = UPFIELD_DIR
	ball.arena = arena
	# Far end of the field, so the carrier can roam without crossing the line.
	ball.line_of_scrimmage_z = -(arena.total_length_m() / 2.0 if arena != null else 40.0)
	ball.rng.seed = 11
	var slots: Array[BallCatcher] = []
	for r in _receivers:
		slots.append(r.get_catcher())
	ball.receivers_by_slot = slots
	ball.forward_passes_disabled = _panel_open
	add_child(ball)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	ball.give_to(_carrier)
	_carrier.ball = ball
	_ball = ball
	_refill_left_s = -1.0


func _retire_ball() -> void:
	if _ball != null and is_instance_valid(_ball):
		_spent_balls.append({"ball": _ball, "left_s": SPENT_BALL_LIFETIME_S})
	_ball = null
	while _spent_balls.size() > MAX_SPENT_BALLS:
		var oldest: Dictionary = _spent_balls.pop_front()
		if is_instance_valid(oldest["ball"]):
			(oldest["ball"] as Ball).queue_free()


func _step_throw_practice(delta: float) -> void:
	for i in range(_spent_balls.size() - 1, -1, -1):
		var entry := _spent_balls[i]
		entry["left_s"] = float(entry["left_s"]) - delta
		if float(entry["left_s"]) <= 0.0 or not is_instance_valid(entry["ball"]):
			if is_instance_valid(entry["ball"]):
				(entry["ball"] as Ball).queue_free()
			_spent_balls.remove_at(i)
	if not _throw_practice or _carrier == null:
		return
	if _ball != null and is_instance_valid(_ball) and _ball.state == Ball.State.HELD \
			and _ball.holder == _carrier:
		_refill_left_s = -1.0
		return
	if _ball == null or not is_instance_valid(_ball):
		_refill_left_s = 0.0
	elif _refill_left_s < 0.0:
		_refill_left_s = THROW_REFILL_DELAY_S
	_refill_left_s -= delta
	if _refill_left_s <= 0.0:
		_retire_ball()
		_spawn_ball()


func _on_throw_practice_toggled(on: bool) -> void:
	set_throw_practice(on)


func _arm_live_play() -> void:
	_events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _step_tackler(delta: float) -> void:
	if _tackler == null or not is_instance_valid(_tackler) or _carrier == null:
		return
	if _tackler_cooldown_s > 0.0:
		_tackler_cooldown_s = maxf(0.0, _tackler_cooldown_s - delta)

	var offset := _carrier.global_position - _tackler.global_position
	offset.y = 0.0
	var dist := offset.length()
	if _tackler_charging and dist > TACKLE_RANGE_M * 0.75:
		_tackler.move_command = offset.normalized()
		_tackler.turbo_command = true
	else:
		_tackler.move_command = Vector3.ZERO
		_tackler.turbo_command = false

	if dist <= TACKLE_RANGE_M and _tackler_cooldown_s <= 0.0:
		_tackler_cooldown_s = TACKLE_COOLDOWN_S
		_arm_live_play()
		var carrier_p := TackleParticipant.create(95.0, _carrier.get_speed())
		var tackler_p := TackleParticipant.create(110.0, _tackler.get_speed(), 50.0, 50.0, 75.0, 75.0)
		_tackle.attempt_tackle(_carrier, carrier_p, _tackler, tackler_p, Tackle.Attempt.WRAP)


func _on_tackle_resolved(_c: Node3D, _t: Node3D, outcome: int) -> void:
	_set_status("Tackle: %s" % str(OUTCOME_NAMES.get(outcome, "?")))


func _on_slow_mo_changed(value: float) -> void:
	Engine.time_scale = value
	if _slow_mo_label != null:
		_slow_mo_label.text = "Slow-Mo: %.2fx" % value


func _on_tackler_mode_pressed() -> void:
	set_tackler_charging(not _tackler_charging)


func _on_infinite_turbo_toggled(toggled: bool) -> void:
	_infinite_turbo = toggled
	if toggled and _carrier != null:
		_carrier.refill_turbo()


func _on_yeet_mode_toggled(toggled: bool) -> void:
	_yeet_mode = toggled
	if _carrier != null:
		_carrier.yeet_active = toggled
		if _carrier.movement != null:
			_carrier.movement.speed_scale = (1.0 + YEET_TUNING.human_speed_bonus) if toggled else 1.0


func _restore_animation_tree() -> void:
	_clip_preview_active = false
	var vis := _carrier_visual()
	if vis != null and vis.animation_tree != null:
		vis.animation_tree.active = true


func _carrier_visual() -> PlayerVisual:
	if _carrier == null:
		return null
	return _carrier.get_node_or_null(^"Visual") as PlayerVisual


func _populate_actions() -> void:
	_action_dropdown.clear()
	var vis := _carrier_visual()
	if vis != null and vis.animation_player != null:
		var clips := vis.animation_player.get_animation_list()
		for clip_name: StringName in clips:
			if clip_name == &"RESET":
				continue
			var idx := _action_dropdown.item_count
			_action_dropdown.add_item("Clip: %s" % String(clip_name))
			_action_dropdown.set_item_metadata(idx, StringName("clip:" + String(clip_name)))
	for entry: Dictionary in PROCEDURAL_ACTIONS:
		var idx := _action_dropdown.item_count
		_action_dropdown.add_item(entry["label"])
		_action_dropdown.set_item_metadata(idx, entry["id"])


func _update_camera(weight: float) -> void:
	if _camera == null or _carrier == null:
		return
	var target := _carrier.global_position + Vector3(0.0, 1.1, 0.0)
	var offset := Vector3(
		sin(_cam_yaw) * cos(_cam_pitch),
		-sin(_cam_pitch),
		cos(_cam_yaw) * cos(_cam_pitch)
	) * _cam_dist
	var desired := target + offset
	_camera.global_position = _camera.global_position.lerp(desired, weight) if weight < 1.0 else desired
	_camera.look_at(target, Vector3.UP)


func _set_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


func _build_hud() -> void:
	var panel := PanelContainer.new()
	panel.name = "DevPanel"
	panel.position = Vector2(12.0, 12.0)
	panel.custom_minimum_size = Vector2(280.0, 0.0)
	_hud.add_child(panel)
	_panel = panel

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 6)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "DEV SANDBOX LAB"
	vbox.add_child(title)

	var anim_row := HBoxContainer.new()
	vbox.add_child(anim_row)
	_action_dropdown = OptionButton.new()
	_action_dropdown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anim_row.add_child(_action_dropdown)
	_play_btn = Button.new()
	_play_btn.text = "Play"
	_play_btn.pressed.connect(play_selected_action)
	anim_row.add_child(_play_btn)

	_slow_mo_label = Label.new()
	_slow_mo_label.text = "Slow-Mo: 1.00x"
	vbox.add_child(_slow_mo_label)

	_slow_mo_slider = HSlider.new()
	_slow_mo_slider.min_value = 0.1
	_slow_mo_slider.max_value = 1.0
	_slow_mo_slider.step = 0.05
	_slow_mo_slider.value = 1.0
	_slow_mo_slider.value_changed.connect(_on_slow_mo_changed)
	vbox.add_child(_slow_mo_slider)

	var tackler_row := HBoxContainer.new()
	vbox.add_child(tackler_row)
	_spawn_tackler_btn = Button.new()
	_spawn_tackler_btn.text = "Spawn Tackler"
	_spawn_tackler_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spawn_tackler_btn.pressed.connect(spawn_tackler)
	tackler_row.add_child(_spawn_tackler_btn)
	_tackler_mode_btn = Button.new()
	_tackler_mode_btn.text = "Mode: Stationary"
	_tackler_mode_btn.pressed.connect(_on_tackler_mode_pressed)
	tackler_row.add_child(_tackler_mode_btn)

	var toggles_row := HBoxContainer.new()
	vbox.add_child(toggles_row)
	_infinite_turbo_chk = CheckButton.new()
	_infinite_turbo_chk.text = "Inf Turbo"
	_infinite_turbo_chk.toggled.connect(_on_infinite_turbo_toggled)
	toggles_row.add_child(_infinite_turbo_chk)
	_yeet_mode_chk = CheckButton.new()
	_yeet_mode_chk.text = "Yeet Mode"
	_yeet_mode_chk.toggled.connect(_on_yeet_mode_toggled)
	toggles_row.add_child(_yeet_mode_chk)

	_throw_practice_chk = CheckButton.new()
	_throw_practice_chk.text = "Throw Practice (infinite ball)"
	_throw_practice_chk.button_pressed = _throw_practice
	_throw_practice_chk.toggled.connect(_on_throw_practice_toggled)
	vbox.add_child(_throw_practice_chk)

	var nav_row := HBoxContainer.new()
	vbox.add_child(nav_row)
	_reset_btn = Button.new()
	_reset_btn.text = "Reset"
	_reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reset_btn.pressed.connect(reset_lab)
	nav_row.add_child(_reset_btn)
	_back_btn = Button.new()
	_back_btn.text = "Back to Menu"
	_back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back_btn.pressed.connect(back_to_menu)
	nav_row.add_child(_back_btn)

	_status_label = Label.new()
	_status_label.text = "Panel open: gameplay input paused. F1 / Back closes it."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_status_label)

	_panel_hint = Label.new()
	_panel_hint.name = "PanelHint"
	_panel_hint.text = PANEL_HINT
	_panel_hint.position = Vector2(12.0, 12.0)
	_panel_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_panel_hint)

	_collect_focus_modes(panel)


func _collect_focus_modes(node: Node) -> void:
	if node is Control:
		_focus_modes[node] = (node as Control).focus_mode
	for child in node.get_children():
		_collect_focus_modes(child)
