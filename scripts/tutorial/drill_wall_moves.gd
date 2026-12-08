# Tutorial drill 3 (issue #173): wall run and wall jump on the left sideline.
# The player sprints at (or alongside) the wall, presses Jump to wall run, and
# again during the run to wall jump. Detected on the body's wall move signals,
# so any way the player gets there counts. A refused jump shows nothing here:
# the body's own refusals are part of learning the move.
class_name DrillWallMoves
extends TutorialDrill

enum Task { WALL_RUN, WALL_JUMP }

## Where the drill starts the carrier: this far from the left sideline, this
## far behind the line of scrimmage.
const START_FROM_WALL_M := 5.0
const START_BACK_M := 8.0

var _task: int = Task.WALL_RUN
var _carrier: PlayerController


func title_key() -> StringName:
	return &"TUT_D3_TITLE"


func task_key() -> StringName:
	return &"TUT_D3_RUN" if _task == Task.WALL_RUN else &"TUT_D3_JUMP"


func task_actions() -> Array[StringName]:
	return [&"jump"] as Array[StringName]


func start() -> void:
	var ball: Ball = tutorial.ball
	ball.team = 0
	ball.human_team = 0
	var half_width: float = tutorial.arena_half_width_m()
	_carrier = _spawn_body(0, Vector3(half_width - START_FROM_WALL_M, 0.0, -START_BACK_M), true)
	ball.give_to(_carrier)
	_set_phase(MatchStateMachine.Phase.PLAY_CALL)
	_set_phase(MatchStateMachine.Phase.PRE_SNAP)
	_set_phase(MatchStateMachine.Phase.LIVE)
	_connect(_carrier.wall_run_started, _on_wall_run_started)
	_connect(_carrier.wall_jumped, _on_wall_jumped)


func tick(_delta: float) -> void:
	pass


func _on_wall_run_started(_normal: Vector3) -> void:
	if _task == Task.WALL_RUN:
		_task = Task.WALL_JUMP


func _on_wall_jumped() -> void:
	if _task == Task.WALL_JUMP:
		_finish()
