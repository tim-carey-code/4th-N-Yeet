# The football (issue #20, docs/gdd/05-core-gameplay-and-controls.md).
#
# Held by a player, thrown on a solved arc (PassSolver, #19), and resolved on
# arrival by CatchResolver: catch, incomplete or interception.
# - Pressing a receiver's pass button (pass_1, pass_2 .. by roster slot) throws
#   to them. A tap throws a lob, a hold past tuning.hold_threshold_s a bullet.
#   Pass buttons share controller buttons with snap, jump and tackles, so the
#   ball only listens while the local human's team (human_team) holds it and a
#   throw is allowed, and only marks input handled when it uses it.
# - One forward pass per play, and only from behind the line of scrimmage.
# - A catch or an interception keeps the play live; possession and downs are the
#   rules' job (#22), which listen to the signals below. An incomplete pass
#   makes the ball dead and asks for the whistle (Events.match_play_ended).
#
# The match sets team, line_of_scrimmage_z, attack_dir and receivers_by_slot
# before each snap, and gives the ball to the QB with give_to(). Throws are only
# taken while the match is LIVE (Events.match_phase_changed). Laterals and loose
# balls add a LOOSE state in #31.
class_name Ball
extends Node3D

## Thrown to a receiver. is_lob is false for a bullet.
signal thrown(receiver: BallCatcher, is_lob: bool)
## A pass was caught by the throwing team. The play stays live.
signal caught(catcher: BallCatcher)
## A pass fell incomplete (dropped, or nobody could reach it). The ball is dead.
signal incomplete
## A pass was caught by the other team. The play stays live. The ball's team
## is not changed here: the rules (#22) flip possession and set `team`.
signal intercepted(catcher: BallCatcher)

enum State { DEAD, HELD, IN_FLIGHT }

const EventsBus := preload("res://scripts/autoload/events.gd")

@export var tuning: BallTuning = preload("res://data/rules/ball_tuning.tres")
@export var pass_tuning: PassTuning = preload("res://data/rules/pass_tuning.tres")

## The bus to listen and emit on. Null means the Events autoload; tests pass
## their own. Set it before the ball enters the tree.
var events: EventsBus = null
## Random numbers for catch rolls. Seed it for repeatable sims and tests.
var rng := RandomNumberGenerator.new()
## The offense this play: passes caught by this team are completions.
var team: int = 0
## Z of the line of scrimmage, in meters (Field axes).
var line_of_scrimmage_z: float = 0.0
## Which way the offense attacks: +1 toward +Z, -1 toward -Z.
var attack_dir: int = 1
## Receivers by roster slot: index 0 is pass_1. Null entries are empty slots.
var receivers_by_slot: Array[BallCatcher] = []
## The team the local human plays; pass buttons only work while this team has
## the ball. -1 means no human (AI vs AI), so the ball ignores input.
var human_team: int = -1
## The InputService player slot whose device throws; -1 takes any device.
var input_player_slot: int = -1

var state: State = State.DEAD
## Who has the ball while HELD.
var holder: Node3D = null

var _live := false
var _forward_pass_thrown := false
var _from := Vector3.ZERO
var _velocity := Vector3.ZERO
var _gravity := 0.0
var _flight_time := 0.0
var _t := 0.0
var _press_slot := -1
var _press_started_ms := 0
var _connected_bus: EventsBus = null


func _enter_tree() -> void:
	_connected_bus = _bus()
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null


## Puts the ball in someone's hands (the QB at the snap, a catcher after a catch).
func give_to(new_holder: Node3D) -> void:
	_press_slot = -1
	holder = new_holder
	state = State.HELD
	_follow_holder()


## True while a forward pass can still be thrown this play.
func can_throw() -> bool:
	return _live and state == State.HELD and not _forward_pass_thrown \
		and tuning != null and pass_tuning != null \
		and holder != null and is_instance_valid(holder) and holder.is_inside_tree() \
		and is_behind_line(holder.global_position)


## True if a point is behind (or on) the line of scrimmage for the offense.
func is_behind_line(point: Vector3) -> bool:
	return (point.z - line_of_scrimmage_z) * attack_dir <= 0.0


## A button press of this many seconds throws a lob (true) or a bullet (false).
static func is_lob_press(duration_s: float, t: BallTuning) -> bool:
	return duration_s < t.hold_threshold_s


## Throws the forward pass to the receiver in this roster slot. Returns false,
## and changes nothing, if the throw isn't allowed or can't reach them.
func throw_to_slot(slot: int, is_lob: bool) -> bool:
	if not can_throw() or slot < 0 or slot >= receivers_by_slot.size():
		return false
	var receiver := receivers_by_slot[slot]
	if receiver == null or not is_instance_valid(receiver) or not receiver.is_inside_tree() \
			or receiver.team != team:
		return false
	var from := holder.global_position + Vector3.UP * tuning.release_height_m
	var aim := receiver.global_position + Vector3.UP * tuning.catch_height_m
	var solution := PassSolver.throw_to(from, aim, receiver.get_velocity(), pass_tuning, is_lob)
	if not solution.valid:
		return false
	# Every throw from here counts as the play's forward pass, even a backward
	# one. Laterals (#31) get their own path that doesn't use it up.
	_forward_pass_thrown = true
	_from = from
	_velocity = solution.velocity
	_gravity = pass_tuning.ball_gravity()
	_flight_time = solution.flight_time
	_t = 0.0
	holder = null
	state = State.IN_FLIGHT
	global_position = from
	thrown.emit(receiver, is_lob)
	return true


## Moves the ball on by delta seconds. Called every physics frame; tests call it
## directly to step a flight without waiting.
func advance(delta: float) -> void:
	match state:
		State.HELD:
			_follow_holder()
		State.IN_FLIGHT:
			_t = minf(_t + delta, _flight_time)
			global_position = PassSolver.position_at(_from, _velocity, _gravity, _t)
			if _t >= _flight_time:
				_arrive()


func _physics_process(delta: float) -> void:
	advance(delta)


func _process(_delta: float) -> void:
	if _press_slot < 0:
		return
	if not accepts_pass_input():
		_press_slot = -1
		return
	# A held button throws a bullet as soon as it counts as a hold.
	if _held_seconds() >= tuning.hold_threshold_s:
		var slot := _press_slot
		_press_slot = -1
		throw_to_slot(slot, false)


## True while the local human can throw with the pass buttons.
func accepts_pass_input() -> bool:
	return human_team >= 0 and team == human_team and can_throw()


func _unhandled_input(event: InputEvent) -> void:
	if not accepts_pass_input():
		_press_slot = -1
		return
	if input_player_slot >= 0 and not InputService.is_event_for_slot(event, input_player_slot):
		return
	# Slots map to pass_1, pass_2, ..; an 11v11 layout only needs more actions in data.
	for slot in receivers_by_slot.size():
		var action := StringName("pass_%d" % (slot + 1))
		if not InputMap.has_action(action):
			continue
		if event.is_action_pressed(action, false):
			var receiver := receivers_by_slot[slot]
			if receiver == null or not is_instance_valid(receiver) or not receiver.is_inside_tree() \
					or receiver.team != team:
				continue
			_press_slot = slot
			_press_started_ms = Time.get_ticks_msec()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_released(action) and _press_slot == slot:
			_press_slot = -1
			if throw_to_slot(slot, is_lob_press(_held_seconds(), tuning)):
				get_viewport().set_input_as_handled()
			return


func _arrive() -> void:
	var catchers := get_tree().get_nodes_in_group(BallCatcher.GROUP) if is_inside_tree() else []
	var outcome := CatchResolver.resolve(global_position, team, catchers, tuning, rng)
	var catcher: BallCatcher = outcome["catcher"]
	match outcome["result"]:
		CatchResolver.Result.CATCH:
			give_to(catcher)
			caught.emit(catcher)
		CatchResolver.Result.INTERCEPTION:
			give_to(catcher)
			intercepted.emit(catcher)
		_:
			state = State.DEAD
			incomplete.emit()
			_bus().match_play_ended.emit()


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE
	if not _live:
		_press_slot = -1
	if phase == MatchStateMachine.Phase.PRE_SNAP:
		_forward_pass_thrown = false
		_press_slot = -1
	elif not _live and state == State.IN_FLIGHT:
		# The play ended some other way while the ball was in the air.
		state = State.DEAD


func _follow_holder() -> void:
	if holder != null and is_instance_valid(holder) and holder.is_inside_tree() and is_inside_tree():
		global_position = holder.global_position + Vector3.UP * tuning.catch_height_m


func _held_seconds() -> float:
	return (Time.get_ticks_msec() - _press_started_ms) / 1000.0


func _bus() -> EventsBus:
	return events if events != null else Events
