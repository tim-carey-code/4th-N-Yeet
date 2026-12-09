# One tutorial drill (issue #173): a short guided practice on the real 7v7
# field. The Tutorial builds the field, ball, camera and prompts once and hands
# this drill the scene; the drill spawns its own bodies, sets the ball up,
# drives the match phases it needs on the Events bus, and reports completion
# through done. stop() tears everything of its own down, so skip and exit are
# clean (and tested). Subclasses set title_key() and keep task_key() /
# task_actions() pointing at what the player should do next; the TutorialPrompt
# renders them every step.
class_name TutorialDrill
extends RefCounted

## The Tutorial running this drill. Set by Tutorial before start().
var tutorial: Node = null
## Set when the player did the last task; the Tutorial advances on it.
var done := false

## Nodes this drill created and signals it connected: stop() frees and
## disconnects them all.
var _owned: Array[Node] = []
var _next_jersey_by_team: Dictionary[int, int] = {}
var _connections: Array = []


## The drill's header text key, rendered above the task (TUT_D*_TITLE).
func title_key() -> StringName:
	return &""


## The instruction's translation key for what to do now (TUT_D1_SNAP ..).
func task_key() -> StringName:
	return &""


## The actions the instruction names, in {action}, {action2} .. order.
func task_actions() -> Array[StringName]:
	return []


func start() -> void:
	pass


## One step of drill logic: read the player's buttons (Tutorial.edge_of()),
## give scripted bodies their commands, and watch the game for progress.
func tick(_delta: float) -> void:
	pass


## Tears the drill down: disconnects its signals and frees its bodies.
func stop() -> void:
	for connection: Array in _connections:
		var sig: Signal = connection[0]
		if sig.get_object() != null and sig.is_connected(connection[1]):
			sig.disconnect(connection[1])
	_connections.clear()
	for node in _owned:
		if is_instance_valid(node):
			node.get_parent().remove_child(node)
			node.free()
	_owned.clear()
	_next_jersey_by_team.clear()


## Marks the drill complete (the last task's handler calls this).
func _finish() -> void:
	done = true


func _own(node: Node) -> void:
	_owned.append(node)


## Connects and remembers, so stop() undoes it.
func _connect(sig: Signal, callable: Callable) -> void:
	sig.connect(callable)
	_connections.append([sig, callable])


func _spawn_body(team: int, pos: Vector3, human := false) -> PlayerController:
	var number: int = _next_jersey_by_team.get(team, 1)
	_next_jersey_by_team[team] = number + 1
	var body: PlayerController = tutorial.spawn_body(team, pos, human, number)
	_own(body)
	return body


func _set_phase(phase: int) -> void:
	tutorial.set_phase(phase)


## A one-step edge of a gameplay action (the snap, the switch, a tackle press).
func pressed(action: StringName) -> bool:
	return tutorial.edge_of(action)
