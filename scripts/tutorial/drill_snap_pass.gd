# Tutorial drill 1 (issue #173): snap the ball, pump fake off the LB modifier,
# then complete a pass to any receiver with the buttons over their heads. The
# QB is the player; three receivers stand spread downfield and ReceiverIcons
# shows their buttons. An incomplete pass (a drop or a miss) resets to the
# snap; the pump fake, once made, stays done.
class_name DrillSnapPass
extends TutorialDrill

enum Task { SNAP, FAKE, PASS }

var _task: int = Task.SNAP
var _fake_done := false
var _qb: PlayerController
var _receivers: Array[PlayerController] = []


func title_key() -> StringName:
	return &"TUT_D1_TITLE"


func task_key() -> StringName:
	match _task:
		Task.SNAP:
			return &"TUT_D1_SNAP"
		Task.FAKE:
			return &"TUT_D1_FAKE"
		_:
			return &"TUT_D1_PASS"


func task_actions() -> Array[StringName]:
	match _task:
		Task.SNAP:
			return [&"snap"] as Array[StringName]
		Task.FAKE:
			return [&"pump_fake", &"pass_1"] as Array[StringName]
		_:
			return [&"pass_1"] as Array[StringName]


func start() -> void:
	var ball: Ball = tutorial.ball
	ball.team = 0
	ball.human_team = 0
	_qb = _spawn_body(0, Vector3(0.0, 0.0, -3.0), true)
	for offset_x: float in [-4.0, 0.0, 4.0]:
		_receivers.append(_spawn_body(0, Vector3(offset_x, 0.0, 12.0)))
	ball.receivers_by_slot = [
		_receivers[0].get_catcher(), _receivers[1].get_catcher(), _receivers[2].get_catcher()]
	ball.give_to(_qb)
	# The receiver buttons over their heads (the HUD's own icons, reused).
	var icons := ReceiverIcons.new()
	icons.ball = ball
	icons.camera = tutorial.camera
	tutorial.hud_layer.add_child(icons)
	_own(icons)
	_connect(ball.pump_faked, _on_pump_faked)
	_connect(ball.caught, _on_caught)
	_connect(ball.incomplete, _on_incomplete)
	_set_phase(MatchStateMachine.Phase.PLAY_CALL)
	_set_phase(MatchStateMachine.Phase.PRE_SNAP)
	_task = Task.SNAP


func tick(_delta: float) -> void:
	if _task == Task.SNAP and pressed(&"snap"):
		_set_phase(MatchStateMachine.Phase.LIVE)
		_task = Task.FAKE if not _fake_done else Task.PASS


func _on_pump_faked(_receiver: BallCatcher) -> void:
	if _task == Task.FAKE:
		_fake_done = true
		_task = Task.PASS


func _on_caught(_catcher: BallCatcher) -> void:
	if _task == Task.PASS:
		_finish()


func _on_incomplete() -> void:
	# Back to the snap: PLAY_CALL refills turbo, PRE_SNAP clears the used-up
	# forward pass on the ball.
	_set_phase(MatchStateMachine.Phase.PLAY_CALL)
	_set_phase(MatchStateMachine.Phase.PRE_SNAP)
	tutorial.ball.give_to(_qb)
	_task = Task.SNAP
