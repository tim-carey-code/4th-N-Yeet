# The real Ball as the offense AI's football (issue #72). Throws go through
# Ball.throw_to_slot() (receiver slot = the role's FormationSlot.receiver_button
# - 1), a handoff is Ball.give_to(), and what happens next comes from Ball's
# signals. Possession is read from Ball.holder. intercepted_by_index stays -1:
# the live Ball reports the intercepting catcher itself (Ball.intercepted).
#
# Field yards <-> world meters (scenes/match/field.gd): the world origin is the
# middle of the field, +Z runs from the home goal line (yard 0) to the away one,
# and facing +Z the home team's right sideline is at -X. Formation x is each
# team's own right, so a team attacking +Z puts yard +x at world -X.
class_name LiveBallPort
extends BallPort

const EventsBus := preload("res://scripts/autoload/events.gd")

var ball: Ball
var arena: ArenaData
## The offense's catcher by role.
var catchers: Dictionary[StringName, BallCatcher] = {}
## The offense's team number (Ball.team for the play).
var team: int = 0
## The bus to whistle on for a throw-away. Null means the Events autoload.
var events: EventsBus = null

var _role_of: Dictionary = {}
var _connected := false
var _whistle_pending := false


func _init(p_ball: Ball, p_arena: ArenaData, p_catchers: Dictionary[StringName, BallCatcher],
		p_team: int, p_events: EventsBus = null) -> void:
	ball = p_ball
	arena = p_arena
	catchers = p_catchers
	team = p_team
	events = p_events
	for role: StringName in catchers:
		_role_of[catchers[role]] = role


## World meters to field yards.
static func world_to_yd(p: Vector3, p_arena: ArenaData) -> Vector2:
	return Vector2(-p.x / ArenaData.YARDS_TO_METERS, p.z / ArenaData.YARDS_TO_METERS + p_arena.field_length_yd / 2.0)


## Field yards to world meters, on the turf.
static func yd_to_world(p: Vector2, p_arena: ArenaData) -> Vector3:
	return Vector3(-p.x * ArenaData.YARDS_TO_METERS, 0.0, (p.y - p_arena.field_length_yd / 2.0) * ArenaData.YARDS_TO_METERS)


## A direction in field yards as a world direction (same length).
static func yd_dir_to_world(d: Vector2) -> Vector3:
	return Vector3(-d.x, 0.0, d.y)


## Fills Ball.receivers_by_slot from the formation's receiver buttons.
func configure_receivers(formation: Formation) -> void:
	var slots: Array[BallCatcher] = []
	for slot: FormationSlot in formation.slots:
		if slot == null or slot.receiver_button <= 0 or not catchers.has(slot.role):
			continue
		while slots.size() < slot.receiver_button:
			slots.append(null)
		slots[slot.receiver_button - 1] = catchers[slot.role]
	ball.receivers_by_slot = slots


func reset(start_carrier: StringName) -> void:
	super.reset(start_carrier)
	_whistle_pending = false
	_connect()
	refresh()


## Stops listening to the Ball (the driver calls it when it's done).
func disconnect_ball() -> void:
	if not _connected or not is_instance_valid(ball):
		_connected = false
		return
	ball.thrown.disconnect(_on_thrown)
	ball.throw_cancelled.disconnect(_on_throw_cancelled)
	ball.caught.disconnect(_on_caught)
	ball.incomplete.disconnect(_on_incomplete)
	ball.intercepted.disconnect(_on_intercepted)
	ball.lateraled.disconnect(_on_lateraled)
	ball.lateral_caught.disconnect(_on_lateral_caught)
	ball.fumbled.disconnect(_on_fumbled)
	ball.recovered.disconnect(_on_recovered)
	_connected = false


func hand_to(role: StringName) -> void:
	# Only a held ball changes hands (never teleport a loose or flying ball).
	if not catchers.has(role) or ball.state != Ball.State.HELD:
		return
	if _role_of.get(_holder_catcher(), &"") != role:
		var catcher := catchers[role]
		var body := catcher.get_parent() as Node3D
		ball.hand_off(body if body != null else catcher)
	refresh()


func toss_to(role: StringName, _ctx: OffenseContext) -> bool:
	if not catchers.has(role) or ball.state != Ball.State.HELD:
		return false
	var ok := ball.pitch_designed_toss(catchers[role])
	refresh()
	return ok


func throw_to(role: StringName, is_lob: bool, _ctx: OffenseContext) -> bool:
	if not catchers.has(role) or not ball.can_throw():
		return false
	var slot := ball.receivers_by_slot.find(catchers[role])
	# The thrown signal refreshes the receiver and the real flight's landing.
	return slot >= 0 and ball.throw_to_slot(slot, is_lob, false)


func throw_power() -> int:
	return ball.holder_throw_power()


func has_crossed_los() -> bool:
	return ball.has_crossed_los()


## The AI grounds the pass. Delay the whistle until the coordinator's step ends.
func throw_away() -> bool:
	if not ball.can_throw():
		return false
	_whistle_pending = true
	refresh()
	return true


## Blows a whistle a throw-away asked for. AIOffenseDriver calls it after each step.
func flush_whistle() -> void:
	if not _whistle_pending:
		return
	_whistle_pending = false
	if is_instance_valid(ball) and ball.ground_throw_away():
		refresh()
		return
	var bus: EventsBus = events if events != null else Events
	bus.match_play_ended.emit()


func refresh() -> void:
	if not is_instance_valid(ball):
		return
	in_flight = ball.is_in_flight()
	if in_flight:
		# A human's throw (#28) lands where the real arc says; an AI throw already agrees.
		landing_yd = world_to_yd(ball.position_in(ball.flight_time_left()), arena)
	flight_left_s = ball.flight_time_left() if in_flight else 0.0
	carrier_role = &""
	if ball.state == Ball.State.HELD:
		carrier_role = _role_of.get(_holder_catcher(), &"")


func _holder_catcher() -> BallCatcher:
	if ball.holder == null or not is_instance_valid(ball.holder):
		return null
	if ball.holder is BallCatcher:
		return ball.holder
	for child in ball.holder.get_children():
		if child is BallCatcher:
			return child
	return null


func _connect() -> void:
	if _connected or not is_instance_valid(ball):
		return
	ball.thrown.connect(_on_thrown)
	ball.throw_cancelled.connect(_on_throw_cancelled)
	ball.caught.connect(_on_caught)
	ball.incomplete.connect(_on_incomplete)
	ball.intercepted.connect(_on_intercepted)
	ball.lateraled.connect(_on_lateraled)
	ball.lateral_caught.connect(_on_lateral_caught)
	ball.fumbled.connect(_on_fumbled)
	ball.recovered.connect(_on_recovered)
	_connected = true


## Any throw, the human's included, tells the receivers who it is for.
func _on_thrown(receiver: BallCatcher, _is_lob: bool) -> void:
	target_role = _role_of.get(receiver, &"")
	refresh()


func _on_lateraled(_from: BallCatcher, to: BallCatcher) -> void:
	target_role = _role_of.get(to, &"")
	refresh()


func _on_throw_cancelled(_thrower: Node3D) -> void:
	target_role = &""
	refresh()
	_push(Outcome.THROW_CANCELLED)


func _on_caught(_catcher: BallCatcher) -> void:
	target_role = &""
	refresh()
	_push(Outcome.CAUGHT)


func _on_incomplete() -> void:
	target_role = &""
	refresh()
	_push(Outcome.INCOMPLETE)


func _on_intercepted(_catcher: BallCatcher) -> void:
	target_role = &""
	refresh()
	_push(Outcome.INTERCEPTED)


func _on_lateral_caught(_catcher: BallCatcher) -> void:
	target_role = &""
	refresh()
	_push(Outcome.LATERALED)


func _on_fumbled() -> void:
	target_role = &""
	refresh()
	_push(Outcome.LOOSE)


func _on_recovered(_catcher: BallCatcher, by_defense: bool) -> void:
	target_role = &""
	refresh()
	_push(Outcome.TURNOVER if by_defense else Outcome.LATERALED)
