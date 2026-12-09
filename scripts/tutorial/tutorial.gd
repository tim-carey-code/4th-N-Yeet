# The playable tutorial (issue #173): four short drills on the real 7v7 field —
# snap & pass, carrier moves, wall run & wall jump, and defense — reachable
# once the main menu exists (it does not yet: the scene is standalone until
# then, and `return_scene` is the hookup point for the menu's entry button).
#
# Built in code like the match scene: a Field, the Ball, a MatchCamera, the
# TutorialPrompt HUD and a small controller-first menu (Resume / Skip drill /
# Exit tutorial) on the pause button. Each TutorialDrill spawns its own bodies
# and owns its teardown, so skip and exit are clean.
#
# Gameplay is never duplicated: the drills use the ball's real passing input,
# the bodies' real move signals, HumanControl's real defender switching and the
# match's real Tackle + HumanTackle.
#
# The match phases the drills need are emitted on the Events bus (the ball and
# the bodies listen for LIVE between plays and PRE_SNAP to reset); there is no
# state machine, clock, scoring or AI here — a drill is a playground, not a game.
#
# Tests set auto_run = false before adding the scene and call step(delta),
# which advances the bodies, ball, camera and drill logic in a fixed order.
class_name Tutorial
extends Node3D

signal drill_changed(index: int, total: int)
signal tutorial_finished
signal tutorial_exited

const EventsBus := preload("res://scripts/autoload/events.gd")
const DEFAULT_SETUP := preload("res://data/match/capsule_match.tres")
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const CAMERA_SCENE := preload("res://scenes/match/match_camera.tscn")
const PROMPT_SCENE := preload("res://scenes/tutorial/tutorial_prompt.tscn")
const DRILLS := [
	preload("res://scripts/tutorial/drill_snap_pass.gd"),
	preload("res://scripts/tutorial/drill_carrier_moves.gd"),
	preload("res://scripts/tutorial/drill_wall_moves.gd"),
	preload("res://scripts/tutorial/drill_defense.gd"),
]
## Seconds the "tutorial complete" screen stays before the clean return.
const DONE_DELAY_S := 2.5

@export var setup: MatchSetup = DEFAULT_SETUP
## Start drill 1 as soon as the scene is ready.
@export var auto_start := true
## False: nothing moves on engine frames; call step(delta) (tests).
@export var auto_run := true
## Seed for the ball and tackle contests (repeatable drills).
@export var seed_value := 1
## The InputService player slot of the learner (0 is the first pad or keyboard).
@export var human_slot := 0
## Scene to return to on exit or completion — the main menu once it exists.
## Empty (standalone): the scene stays up and only reports the signals.
@export var return_scene := ""

## The bus to listen and emit on. Null means the Events autoload; tests pass
## their own.
var events: EventsBus = null

var field: Field
var ball: Ball
var camera: MatchCamera
var prompt: TutorialPrompt
var hud_layer: CanvasLayer
## The drill running now, or null before start, after skip teardown and on exit.
var current_drill: TutorialDrill = null
var drill_index := -1
var is_finished := false
var is_exited := false

var _menu_layer: CanvasLayer
var _menu_buttons: Array[Button] = []
var _menu_open := false
var _drills: Array[TutorialDrill] = []
var _phase: int = MatchStateMachine.Phase.NONE
var _action_was: Dictionary = {}
var _done_left := 0.0
var _pause_was_down := false


func _ready() -> void:
	_build()
	if auto_start:
		start.call_deferred()


func _exit_tree() -> void:
	# A menu left open paused the tree; never leave it paused behind us.
	if auto_run and is_inside_tree():
		get_tree().paused = false
	_menu_open = false
	if _menu_layer != null:
		_menu_layer.visible = false


func _physics_process(delta: float) -> void:
	if auto_run:
		_tick(delta)


## One fixed step of the whole tutorial for tests (auto_run = false): bodies,
## ball, camera, then the drill and menu logic.
func step(delta: float) -> void:
	if auto_run or is_exited:
		return
	for body in _bodies():
		body.physics_step(delta)
	ball.advance(delta)
	camera.step_camera(delta)
	_tick(delta)


## Starts the tutorial at drill 1.
func start() -> bool:
	if drill_index >= 0 or is_exited:
		return false
	_start_drill(0)
	return true


## Skips the drill now running (from the menu). Skipping the last drill ends
## the tutorial the same way as completing it.
func skip_drill() -> void:
	if current_drill == null or is_finished or is_exited:
		return
	_advance()


## Leaves the tutorial at once: tears the drill down, reports, and returns to
## `return_scene` when one is set (deferred, so it is safe from a signal).
func exit_tutorial() -> void:
	if is_exited:
		return
	if current_drill != null:
		current_drill.stop()
		current_drill = null
	drill_index = -1
	_close_menu()
	is_exited = true
	prompt.set_task(tr(&"TUT_TITLE"), &"", [])
	tutorial_exited.emit()
	if return_scene != "" and is_inside_tree():
		get_tree().change_scene_to_file.call_deferred(return_scene)


func is_menu_open() -> bool:
	return _menu_open


func toggle_menu() -> void:
	if is_exited or is_finished:
		return
	if _menu_open:
		_close_menu()
	else:
		_open_menu()


func _open_menu() -> void:
	_menu_open = true
	_menu_layer.visible = true
	if auto_run and is_inside_tree():
		get_tree().paused = true
	_menu_buttons[0].grab_focus()


func _close_menu() -> void:
	if not _menu_open:
		return
	_menu_open = false
	_menu_layer.visible = false
	if auto_run and is_inside_tree():
		get_tree().paused = false


# --- Shared helpers the drills call ---


## A capsule body for a drill: on the field, painted for its team, with its
## BallCatcher. physics runs on engine frames in auto_run mode only.
func spawn_body(team: int, pos: Vector3, human := false, jersey_slot := 1) -> PlayerController:
	var body := PLAYER_SCENE.instantiate() as PlayerController
	body.jersey_slot_number = jersey_slot
	body.events = events
	body.human_controlled = human
	body.action_prefix = InputService.slot_prefix(human_slot)
	var catcher := BallCatcher.new()
	catcher.team = team
	body.add_child(catcher)
	add_child(body)
	body.global_position = pos
	body.input_camera = camera
	# The body needs the ball to know it is the carrier (moves, hurdle).
	body.ball = ball
	body.set_physics_process(auto_run)
	var kits := setup.uniforms()
	_paint(body, kits[team] if team < kits.size() else null)
	ControlRing.attach(body)
	return body


## Emits a match phase on the bus: the ball and the bodies reset on PRE_SNAP
## and play live on LIVE.
func set_phase(phase: int) -> void:
	var previous := _phase
	_phase = phase
	_bus().match_phase_changed.emit(phase, previous, false)


## A one-step edge of a gameplay action on the learner's device (the snap, a
## tackle press, the defender switch). Polled, so pauses and menus are safe.
func edge_of(action: StringName) -> bool:
	var mapped := InputService.action_name(human_slot, action)
	if not InputMap.has_action(mapped):
		return false
	var down := Input.is_action_pressed(mapped)
	var was: bool = _action_was.get(action, false)
	var edge: bool = down and not was
	_action_was[action] = down
	return edge


func arena_half_width_m() -> float:
	return setup.arena.total_width_m() / 2.0


func arena_half_length_m() -> float:
	return setup.arena.total_length_m() / 2.0


func human_switch_margin_m() -> float:
	return setup.human_switch_margin_m


func defense_ai() -> DefenseAITuning:
	return setup.defense_ai


func _bodies() -> Array:
	return get_children().filter(func(child: Node) -> bool: return child is PlayerController)


func _bus() -> EventsBus:
	return events if events != null else Events


# --- Building ---


func _build() -> void:
	field = Field.new()
	field.name = "Field"
	field.arena = setup.arena
	add_child(field)

	ball = BALL_SCENE.instantiate() as Ball
	ball.name = "Ball"
	ball.events = events
	ball.rng.seed = seed_value
	ball.arena = setup.arena
	ball.human_team = 0
	ball.input_player_slot = human_slot
	ball.set_physics_process(auto_run)
	ball.set_process(auto_run)
	add_child(ball)

	camera = CAMERA_SCENE.instantiate() as MatchCamera
	camera.name = "Camera"
	camera.setup(ball, setup.arena, 1)
	add_child(camera)
	camera.current = true
	camera.set_physics_process(auto_run)

	hud_layer = CanvasLayer.new()
	hud_layer.name = "Hud"
	add_child(hud_layer)
	prompt = PROMPT_SCENE.instantiate() as TutorialPrompt
	hud_layer.add_child(prompt)
	prompt.set_task(tr(&"TUT_TITLE"), &"TUT_INTRO", [])

	_build_menu()
	var watcher := _PauseWatcher.new()
	watcher.name = "PauseWatcher"
	watcher.process_mode = Node.PROCESS_MODE_ALWAYS
	watcher.tutorial = self
	add_child(watcher)

	_drills.clear()
	for drill_script: GDScript in DRILLS:
		var drill: TutorialDrill = drill_script.new()
		drill.tutorial = self
		_drills.append(drill)


## The controller-first drill menu: Resume, Skip drill, Exit tutorial. Lives on
## its own always-processing layer, so it works while the world is paused.
func _build_menu() -> void:
	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MenuLayer"
	_menu_layer.layer = 5
	_menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_menu_layer.visible = false
	add_child(_menu_layer)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu_layer.add_child(panel)
	var box := VBoxContainer.new()
	box.name = "Actions"
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var title := Label.new()
	title.name = "Title"
	title.text = tr(&"TUT_TITLE")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	for pair: Array in [[&"TUT_MENU_RESUME", _on_resume], [&"TUT_MENU_SKIP", _on_skip],
			[&"TUT_MENU_EXIT", _on_exit]]:
		var button := Button.new()
		button.name = StringName(str(pair[0]))
		button.text = tr(pair[0])
		button.pressed.connect(pair[1])
		box.add_child(button)
		_menu_buttons.append(button)


## Dresses the character model in the team's uniform, as the match does
## (issue #196). It used to paint a capsule "Mesh" node that the model replaced,
## so tutorial players wore no team colours at all.
func _paint(body: PlayerController, colors: UniformColors) -> void:
	if colors != null:
		Gear.dress(body, colors, body.jersey_number())


# --- Stepping ---


func _tick(delta: float) -> void:
	if is_exited:
		return
	# With auto_run the always-processing watcher reads the pause button, so it
	# still closes the menu while the tree is paused; stepped tests poll here.
	if not auto_run and _read_menu_edge():
		toggle_menu()
	if is_finished:
		_done_left -= delta
		if _done_left <= 0.0:
			exit_tutorial()
		return
	if _menu_open:
		return
	if current_drill != null:
		current_drill.tick(delta)
		prompt.set_task(tr(current_drill.title_key()), current_drill.task_key(),
				current_drill.task_actions())
		if current_drill.done:
			_advance()


## The pause button, edge-detected like every other polled action.
func _read_menu_edge() -> bool:
	var mapped := InputService.action_name(human_slot, &"pause")
	if not InputMap.has_action(mapped):
		return false
	var down := Input.is_action_pressed(mapped)
	var edge := down and not _pause_was_down
	_pause_was_down = down
	return edge


func _start_drill(index: int) -> void:
	drill_index = index
	current_drill = _drills[index]
	current_drill.start()
	prompt.set_task(tr(current_drill.title_key()), current_drill.task_key(),
			current_drill.task_actions())
	drill_changed.emit(index, _drills.size())


## The drill finished (or was skipped): tear it down and go to the next, or
## finish the tutorial.
func _advance() -> void:
	if current_drill != null:
		current_drill.stop()
		current_drill = null
	if drill_index + 1 >= _drills.size():
		_finish()
	else:
		_start_drill(drill_index + 1)


func _finish() -> void:
	is_finished = true
	_done_left = DONE_DELAY_S
	prompt.set_task(tr(&"TUT_TITLE"), &"TUT_DONE", [])
	tutorial_finished.emit()


func _on_resume() -> void:
	_close_menu()


func _on_skip() -> void:
	_close_menu()
	skip_drill()


func _on_exit() -> void:
	_close_menu()
	exit_tutorial()


## Reads the pause button on an always-processing node: the Tutorial itself
## stops while the tree is paused, so it could never see the second press that
## closes the drill menu.
class _PauseWatcher:
	extends Node

	var tutorial: Tutorial

	func _physics_process(_delta: float) -> void:
		if tutorial.auto_run and not tutorial.is_exited and tutorial._read_menu_edge():
			tutorial.toggle_menu()
