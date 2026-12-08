# Tutorial drill 2 (issue #173): the five carrier moves in order, on an open
# stretch of turf past the line of scrimmage (so the pass buttons stay free for
# juke, spin, stiff arm and truck). One move is asked at a time and detected on
# the body's own signals: juked (either side), spun, hurdled, stiff_armed and
# trucked. The body holds the ball the whole time.
class_name DrillCarrierMoves
extends TutorialDrill

enum Task { JUKE, SPIN, HURDLE, STIFF_ARM, TRUCK }

var _task: int = Task.JUKE
var _carrier: PlayerController


func title_key() -> StringName:
	return &"TUT_D2_TITLE"


func task_key() -> StringName:
	match _task:
		Task.JUKE:
			return &"TUT_D2_JUKE"
		Task.SPIN:
			return &"TUT_D2_SPIN"
		Task.HURDLE:
			return &"TUT_D2_HURDLE"
		Task.STIFF_ARM:
			return &"TUT_D2_ARM"
		_:
			return &"TUT_D2_TRUCK"


func task_actions() -> Array[StringName]:
	match _task:
		Task.JUKE:
			return [&"juke_left", &"juke_right"] as Array[StringName]
		Task.SPIN:
			return [&"spin"] as Array[StringName]
		Task.HURDLE:
			return [&"jump"] as Array[StringName]
		Task.STIFF_ARM:
			return [&"stiff_arm"] as Array[StringName]
		_:
			return [&"turbo", &"stiff_arm"] as Array[StringName]


func start() -> void:
	var ball: Ball = tutorial.ball
	ball.team = 0
	ball.human_team = 0
	# Past the line of scrimmage, so the pass buttons belong to the moves.
	_carrier = _spawn_body(0, Vector3(0.0, 0.0, 6.0), true)
	ball.give_to(_carrier)
	_set_phase(MatchStateMachine.Phase.PLAY_CALL)
	_set_phase(MatchStateMachine.Phase.PRE_SNAP)
	_set_phase(MatchStateMachine.Phase.LIVE)
	_connect(_carrier.juked, _on_juked)
	_connect(_carrier.spun, _on_spun)
	_connect(_carrier.hurdled, _on_hurdled)
	_connect(_carrier.stiff_armed, _on_stiff_armed)
	_connect(_carrier.trucked, _on_trucked)


func tick(_delta: float) -> void:
	pass


func _on_juked(_side: int) -> void:
	if _task == Task.JUKE:
		_advance()


func _on_spun() -> void:
	if _task == Task.SPIN:
		_advance()


func _on_hurdled() -> void:
	if _task == Task.HURDLE:
		_advance()


func _on_stiff_armed() -> void:
	if _task == Task.STIFF_ARM:
		_advance()


func _on_trucked() -> void:
	if _task == Task.TRUCK:
		_advance()


func _advance() -> void:
	if _task == Task.TRUCK:
		_finish()
		return
	_task += 1
