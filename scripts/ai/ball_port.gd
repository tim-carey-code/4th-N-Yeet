# What the offense AI needs from a football (issue #72). OffenseCoordinator talks
# to a port instead of keeping its own ball:
# - HarnessBall: headless bookkeeping for unit tests and the sim (#26).
# - LiveBallPort: the real Ball in a match.
# The coordinator asks the port to hand off, throw or throw away, and reads
# back who carries, whether a pass is in the air, and what happened (outcomes).
class_name BallPort
extends RefCounted

enum Outcome { NONE, CAUGHT, INCOMPLETE, INTERCEPTED, LATERALED, LOOSE, TURNOVER, TOUCHDOWN, THROW_CANCELLED }

## The coordinator this port serves (set by OffenseCoordinator.set_port()).
var coord: OffenseCoordinator = null
## Who has the ball, by role; empty while it's in the air, loose or dead.
var carrier_role: StringName = &""
var in_flight: bool = false
## Where a pass in the air comes down, in field yards.
var landing_yd: Vector2 = Vector2.ZERO
## Who the pass in the air is for.
var target_role: StringName = &""
## Seconds until the pass in the air lands; 0 when none is.
var flight_left_s: float = 0.0
## Which defender (index into the step's defender_positions) intercepted, or -1.
var intercepted_by_index: int = -1

var _outcomes: Array[Outcome] = []


## Starts a new play with the ball in start_carrier's hands.
func reset(start_carrier: StringName) -> void:
	carrier_role = start_carrier
	in_flight = false
	landing_yd = Vector2.ZERO
	target_role = &""
	flight_left_s = 0.0
	intercepted_by_index = -1
	_outcomes.clear()


## Gives the ball to a teammate (a handoff, or the QB keeping it to scramble).
func hand_to(role: StringName) -> void:
	carrier_role = role


## Pitches a designed toss lateral to a swinging teammate (Toss Sweep, #384).
func toss_to(role: StringName, _ctx: OffenseContext) -> bool:
	hand_to(role)
	return true


## Throws the forward pass. Returns false, and changes nothing, if the throw
## isn't allowed or can't reach.
func throw_to(_role: StringName, _is_lob: bool, _ctx: OffenseContext) -> bool:
	return false


## True once the ball has crossed the line of scrimmage this play.
func has_crossed_los() -> bool:
	return false


## Throw power for the offensive read, or the tuning default when missing.
func throw_power() -> int:
	return coord.qb_throw_power


## The QB throws it away: the pass falls incomplete. False if prohibited.
func throw_away() -> bool:
	if has_crossed_los():
		return false
	carrier_role = &""
	in_flight = false
	return true


## Called once per step after every player has moved.
func step(_delta: float, _defender_positions: Array[Vector2]) -> void:
	pass


## Brings carrier_role and in_flight up to date (live ports read the Ball).
func refresh() -> void:
	pass


## The next thing that happened, oldest first; NONE when there's nothing new.
func take_outcome() -> Outcome:
	return _outcomes.pop_front() if not _outcomes.is_empty() else Outcome.NONE


func _push(outcome: Outcome) -> void:
	_outcomes.append(outcome)
