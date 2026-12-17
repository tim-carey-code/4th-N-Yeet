# The dogpile after a tackle (Haymaker, arcade feel).
#
# When the carrier goes down, the play is over, but in an over-the-top street
# game nobody stops: the defenders close by sprint in and dive onto the pile,
# and the carrier's teammates jog over to stand around it. This runs only during
# the WHISTLE hold, after the rules have already spotted the ball, so it never
# changes a play's result. It only steers CPU bodies (move and turbo commands)
# and starts a dive lunge with no carrier to hit, which lands in the dive
# landing clip. Human-controlled bodies are never touched.
#
# Defenders who were already on a grab's pile (Tackle.last_pile) are on the
# carrier already, so they stay put.
class_name Dogpile
extends Node

@export var tuning: DogpileTuning = preload("res://data/players/dogpile_tuning.tres")

## Bodies per team; index = team.
var rosters: Array = []
var tackle: Tackle = null
var events: Node = null

var _carrier: Node3D = null
var _tackler: Node3D = null
var _divers: Array = []
var _dived: Dictionary = {}
var _crowd: Array = []
var _active := false
## Per diver (instance id): his slot on the ring around the carrier (offset from
## the carrier), the beat he waits in range before he dives, and how long he has.
var _slot: Dictionary = {}
var _delay: Dictionary = {}
var _waited: Dictionary = {}
## Seeded by the match, so a seeded game piles the same way every time.
var rng := RandomNumberGenerator.new()
var _connected_bus: Node = null
var _connected_tackle: Tackle = null


func _ready() -> void:
	if tuning == null:
		push_error("Dogpile: no tuning")
	else:
		for e in tuning.validate():
			push_error("Dogpile: invalid tuning: %s" % e)


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null
	_unwatch()


## Watches `p_tackle` for downs and reads `p_rosters` (bodies per team).
func bind(p_tackle: Tackle, p_rosters: Array) -> void:
	_unwatch()
	tackle = p_tackle
	rosters = p_rosters
	if tackle != null:
		tackle.carrier_down.connect(_on_carrier_down)
		tackle.tackle_resolved.connect(_on_tackle_resolved)
		_connected_tackle = tackle


func _unwatch() -> void:
	if _connected_tackle != null and is_instance_valid(_connected_tackle):
		_connected_tackle.carrier_down.disconnect(_on_carrier_down)
		_connected_tackle.tackle_resolved.disconnect(_on_tackle_resolved)
	_connected_tackle = null


## True while a dogpile is running (it found someone to dive or crowd in).
func is_active() -> bool:
	return _active


## The defenders diving onto this pile.
func divers() -> Array:
	return _divers.duplicate()


## The carrier's teammates walking over to this pile.
func crowd() -> Array:
	return _crowd.duplicate()


## True once `body` has left his feet onto the pile.
func has_dived(body: Node3D) -> bool:
	return is_instance_valid(body) and _dived.has(body.get_instance_id())


func _on_tackle_resolved(_carrier_node: Node3D, tackler_node: Node3D, _outcome: int) -> void:
	_tackler = tackler_node


func _on_carrier_down(carrier_node: Node3D, _outcome: int) -> void:
	_carrier = carrier_node


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	if phase == MatchStateMachine.Phase.WHISTLE:
		start()
	else:
		stop()
		if phase == MatchStateMachine.Phase.LIVE:
			_carrier = null
			_tackler = null


## Picks the divers and the crowd around the downed carrier. False when there is
## no downed carrier or nobody close enough.
func start() -> bool:
	stop()
	if tuning == null or not tuning.enabled or not is_instance_valid(_carrier):
		return false
	var carrier_team := _team_of(_carrier)
	if carrier_team < 0:
		return false
	var pile: Array = tackle.last_pile() if tackle != null else []
	var defenders: Array = []
	var mates: Array = []
	for team in rosters.size():
		for body: Node3D in rosters[team]:
			if not _can_join(body) or pile.has(body):
				continue
			if _flat_dist(body) > tuning.radius_m:
				continue
			if team == carrier_team:
				mates.append(body)
			else:
				defenders.append(body)
	defenders.sort_custom(func(a, b): return _flat_dist(a) < _flat_dist(b))
	mates.sort_custom(func(a, b): return _flat_dist(a) < _flat_dist(b))
	_divers.append_array(defenders.slice(0, tuning.max_divers))
	_assign_slots()
	_crowd = mates.slice(0, tuning.max_crowd)
	_active = not _divers.is_empty() or not _crowd.is_empty()
	return _active


## Ends the dogpile and stops the bodies it steered.
func stop() -> void:
	for body in _divers + _crowd:
		if is_instance_valid(body) and not bool(body.get(&"human_controlled")):
			body.set(&"move_command", Vector3.ZERO)
			body.set(&"turbo_command", false)
	_divers.clear()
	_crowd.clear()
	_dived.clear()
	_slot.clear()
	_delay.clear()
	_waited.clear()
	_active = false


## Spreads the divers on a ring around the carrier so they land around the pile,
## not on one spot: each takes the free slot nearest the side he comes from
## (nearest diver first). Each also gets a random beat to wait before he dives.
func _assign_slots() -> void:
	var n := _divers.size()
	if n == 0:
		return
	var free: Array[float] = []
	var base := _angle_of(_divers[0])
	for i in n:
		free.append(base + TAU * float(i) / float(n))
	for body in _divers:
		var a := _angle_of(body)
		var best := 0
		for i in free.size():
			if absf(angle_difference(a, free[i])) < absf(angle_difference(a, free[best])):
				best = i
		var slot_angle: float = free[best]
		free.remove_at(best)
		var id: int = body.get_instance_id()
		_slot[id] = Vector3(cos(slot_angle), 0.0, sin(slot_angle)) * tuning.slot_radius_m
		_delay[id] = rng.randf_range(0.0, tuning.dive_stagger_s) if tuning.dive_stagger_s > 0.0 else 0.0
		_waited[id] = 0.0


func _angle_of(body: Node3D) -> float:
	var d := -_flat_to(body)
	return atan2(d.z, d.x)


## Where `body` aims on the pile: his ring slot (the carrier when he has none).
func slot_point(body: Node3D) -> Vector3:
	var at := _carrier.global_position
	if is_instance_valid(body) and _slot.has(body.get_instance_id()):
		at += _slot[body.get_instance_id()]
	return at


func _physics_process(delta: float) -> void:
	step(delta)


## One frame: divers run at the pile and leave their feet in range; the crowd
## walks in and stops over it. Public for tests.
func step(delta := 1.0 / 60.0) -> void:
	if not _active or not is_instance_valid(_carrier):
		return
	for body in _divers:
		if not is_instance_valid(body) or bool(body.get(&"human_controlled")) \
				or _dived.has(body.get_instance_id()):
			continue
		var id: int = body.get_instance_id()
		var at: Vector3 = slot_point(body) - (body as Node3D).global_position
		at.y = 0.0
		var dir: Vector3 = at.normalized() if at.length() > 0.05 else _flat_to(body).normalized()
		if _flat_dist(body) <= tuning.dive_from_m:
			# In range: wait out his beat (still closing in, off turbo), then dive.
			_waited[id] = float(_waited.get(id, 0.0)) + delta
			if float(_waited[id]) >= float(_delay.get(id, 0.0)):
				_dived[id] = true
				body.set(&"move_command", Vector3.ZERO)
				body.set(&"turbo_command", false)
				if body.has_method(&"start_tackle_lunge"):
					body.call(&"start_tackle_lunge", dir, null, tackle, null, Tackle.Attempt.DIVE)
			else:
				body.set(&"move_command", dir)
				body.set(&"turbo_command", false)
		else:
			body.set(&"move_command", dir)
			body.set(&"turbo_command", true)
	for body in _crowd:
		if not is_instance_valid(body) or bool(body.get(&"human_controlled")):
			continue
		var to := _flat_to(body)
		if to.length() > tuning.crowd_stop_m:
			body.set(&"move_command", to.normalized())
		else:
			body.set(&"move_command", Vector3.ZERO)


func _can_join(body: Variant) -> bool:
	if typeof(body) != TYPE_OBJECT or not is_instance_valid(body) or not (body is PlayerController):
		return false
	var pc := body as PlayerController
	if pc == _carrier or pc == _tackler or pc.human_controlled or not pc.is_inside_tree():
		return false
	return not pc.is_tackle_sliding() and not pc.is_in_tackle_lunge()


func _flat_to(body: Node3D) -> Vector3:
	var d := _carrier.global_position - body.global_position
	return Vector3(d.x, 0.0, d.z)


func _flat_dist(body: Node3D) -> float:
	return _flat_to(body).length()


func _team_of(body: Node3D) -> int:
	for team in rosters.size():
		if (rosters[team] as Array).has(body):
			return team
	return -1
