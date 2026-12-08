# Tutorial drill 4 (issue #173): defense. A scripted ball carrier runs upfield
# and the player defends with three defenders, switching between them the way a
# match does (HumanControl): switch to the next defender, bring the carrier down
# with a big hit (turbo + tackle), then strip the ball loose. The tackle, the
# big hit and the strip resolve through the same live Tackle node and
# HumanTackle the match uses — no duplicate rules. (The swat has no gameplay yet
# — the drill grows it when the move lands.)
class_name DrillDefense
extends TutorialDrill

enum Task { SWITCH, BIG_HIT, STRIP }

const DEFENDER_OFFSETS := [Vector3(-0.8, 0.0, 6.0), Vector3(0.8, 0.0, 6.0), Vector3(0.0, 0.0, 10.0)]
const RUNNER_START := Vector3(0.0, 0.0, 2.0)

var _task: int = Task.SWITCH
var _human_control: HumanControl
var _human_tackle := HumanTackle.new()
var _tackle: Tackle
var _runner: PlayerController
var _defenders: Array[PlayerController] = []


func title_key() -> StringName:
	return &"TUT_D4_TITLE"


func task_key() -> StringName:
	match _task:
		Task.SWITCH:
			return &"TUT_D4_SWITCH"
		Task.BIG_HIT:
			return &"TUT_D4_BIG_HIT"
		_:
			return &"TUT_D4_STRIP"


func task_actions() -> Array[StringName]:
	match _task:
		Task.SWITCH:
			return [&"switch_defender"] as Array[StringName]
		Task.BIG_HIT:
			return [&"turbo", &"tackle"] as Array[StringName]
		_:
			return [&"strip"] as Array[StringName]


func start() -> void:
	var ball: Ball = tutorial.ball
	ball.team = 1
	ball.human_team = -1  # the player is on defense; the ball ignores pass buttons
	_runner = _spawn_body(1, RUNNER_START)
	ball.give_to(_runner)
	for offset: Vector3 in DEFENDER_OFFSETS:
		_defenders.append(_spawn_body(0, offset))
	_human_control = HumanControl.new(0, tutorial.human_switch_margin_m())
	_tackle = Tackle.new()
	_tackle.events = tutorial.events
	_tackle.rng.seed = tutorial.seed_value * 31 + 7
	_tackle.fumble_rng.seed = tutorial.seed_value * 17 + 3
	_own(_tackle)
	tutorial.add_child(_tackle)
	# A strip that knocks the ball loose makes it a live loose ball (like the match).
	_connect(_tackle.forced_fumble, func(_carrier: Node3D, _tackler: Node3D, velocity: Vector3) -> void:
		ball.fumble(velocity))
	_connect(ball.fumbled, _on_fumbled)
	_set_phase(MatchStateMachine.Phase.PLAY_CALL)
	_set_phase(MatchStateMachine.Phase.PRE_SNAP)
	_set_phase(MatchStateMachine.Phase.LIVE)
	_task = Task.SWITCH


func tick(_delta: float) -> void:
	var switch := pressed(&"switch_defender")
	var chosen := _human_control.choose(tutorial.ball, _defenders, switch)
	_human_control.apply(chosen, _defenders)
	_human_tackle.advance(_delta)
	_run_carrier(_delta)
	_chase_with_off_defenders(chosen)
	if _task == Task.SWITCH:
		if switch:
			_task = Task.BIG_HIT
		return
	if chosen == null or tutorial.ball.state != Ball.State.HELD:
		return
	var tackle_pressed := pressed(&"tackle")
	var dive_pressed := pressed(&"dive_tackle")
	var strip_pressed := pressed(&"strip")
	if not tackle_pressed and not dive_pressed and not strip_pressed:
		return
	var carrier := _carrier_body()
	if carrier == null:
		return
	if _task == Task.STRIP and strip_pressed:
		_human_tackle.strip(chosen, carrier, _tackle, tutorial.defense_ai())
		return
	if strip_pressed:
		return
	var outcome := _human_tackle.attempt(chosen, carrier, _tackle, tutorial.defense_ai(),
			dive_pressed, chosen.read_turbo_input())
	if outcome != Tackle.Outcome.NONE and not dive_pressed and chosen.read_turbo_input() \
			and Tackle.is_down_outcome(outcome) and _task == Task.BIG_HIT:
		_on_carrier_brought_down()


## The scripted carrier sprints upfield and loops back before the end wall.
func _run_carrier(_delta: float) -> void:
	_runner.move_command = Vector3(0.0, 0.0, 1.0)
	_runner.turbo_command = true
	if _runner.global_position.z > tutorial.arena_half_length_m() - 8.0:
		_reset_runner()


## The defenders the learner is not playing shadow the ball, the way pursuit
## looks in a match — so the carrier is never alone out there.
func _chase_with_off_defenders(chosen: PlayerController) -> void:
	for defender in _defenders:
		if defender == chosen or not is_instance_valid(defender):
			continue
		var to_ball: Vector3 = tutorial.ball.global_position - defender.global_position
		defender.move_command = Vector3(to_ball.x, 0.0, to_ball.z).normalized() \
			if Vector3(to_ball.x, 0.0, to_ball.z).length() > 0.5 else Vector3.ZERO


func _carrier_body() -> PlayerController:
	var ball: Ball = tutorial.ball
	if ball.holder == null or not is_instance_valid(ball.holder):
		return null
	if ball.holder == _runner:
		return _runner
	return ball.holder.get_parent() as PlayerController


## The big hit landed: reset the runner for the strip.
func _on_carrier_brought_down() -> void:
	_task = Task.STRIP
	_reset_runner()
	_set_phase(MatchStateMachine.Phase.PLAY_CALL)
	_set_phase(MatchStateMachine.Phase.PRE_SNAP)
	_set_phase(MatchStateMachine.Phase.LIVE)


func _on_fumbled() -> void:
	if _task == Task.STRIP:
		_finish()


func _reset_runner() -> void:
	_runner.global_position = RUNNER_START
	_runner.velocity = Vector3.ZERO
	_runner.movement.velocity = Vector3.ZERO
	tutorial.ball.give_to(_runner)
