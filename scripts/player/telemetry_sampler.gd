# Read-only snapshot of one body's live movement feel (issue #616).
#
# The F3 debug panel (#493) and the headless drill logger (#616) both need the
# same numbers: speed, top speed, turbo, the speed scales, the carrier-move,
# wall-move and tackle-pin states with their time left, the ball state, and
# the body's position, velocity and heading. This is the one place that reads
# them from the live nodes, so the panel and the logger cannot drift apart,
# and when #622 moves the move flags into the state machine only this file
# changes.
#
# It only reads. It never writes to a node, never connects a signal and never
# changes input. A sampler is reused: sample() rewrites the fields in place
# and allocates nothing, so the panel keeps its zero-allocation per-frame
# promise (#493) and a drill can sample 60 times a second.
class_name TelemetrySampler
extends RefCounted

## Which team holds the ball when nobody on a team does, or there is no ball.
const NO_TEAM := -1

## False when there was no live body to read. Every field below is then at
## its default.
var has_body := false

# Movement (PlayerMovement and its tuning).
var has_movement := false
var speed := 0.0
var top_speed := 0.0
## Speed as a fraction of top speed, 0.0 when top speed is 0.
var speed_fraction := 0.0
var turbo := 0.0
var turbo_active := false
var speed_scale := 1.0
## Turbo's own multiplier while turbo runs, 1.0 otherwise.
var turbo_scale := 1.0
var hold_scale := 1.0
## True during the foot-plant of a sharp cut.
var planting := false

# Carrier moves (CarrierMoves).
var has_moves := false
var move_state := CarrierMoves.State.NONE
var move_time_left_s := 0.0
var is_style_move := false
## True while juke or spin invincibility frames run.
var evading := false
## Seconds left of the recovery after a dive.
var dive_recover_s := 0.0
var combo_count := 0
var combo_time_left_s := 0.0

# Wall moves (WallMoves).
var has_wall := false
var wall_state := WallMoves.State.NONE
var wall_run_time_s := 0.0

# Tackle wall pin (Tackle is shared by every body).
var has_tackle := false
var pin_elapsed_s := 0.0

# Ball.
var has_ball := false
var ball_state := Ball.State.DEAD
## Team of the body holding the ball, NO_TEAM if nobody holds it.
var ball_holder_team := NO_TEAM

# Where the body is and which way it moves.
## True while the body stands on the turf.
var on_floor := false
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## Heading of the flat velocity in degrees about the up axis, 0 along +z,
## range (-180, 180]. 0 while standing.
var heading_deg := 0.0


## Reads `body`, `ball` and `tackle` into this snapshot. Any of the three may
## be null: its fields keep their defaults and its has_* flag is false.
func sample(body: PlayerController, ball: Ball, tackle: Tackle) -> void:
	_reset()
	if body != null and is_instance_valid(body):
		has_body = true
		_read_body(body)
	if tackle != null:
		has_tackle = true
		pin_elapsed_s = tackle.get_wall_pin_elapsed()
	if ball != null:
		has_ball = true
		ball_state = ball.state
		if ball.holder != null and is_instance_valid(ball.holder):
			var catcher := catcher_of(ball.holder)
			if catcher != null:
				ball_holder_team = catcher.team


## The body's BallCatcher child, found by the same child scan
## DebugVisualizer._catcher_of() uses; PlayerController keeps its own
## reference private.
static func catcher_of(body: Node3D) -> BallCatcher:
	for child in body.get_children():
		var catcher := child as BallCatcher
		if catcher != null:
			return catcher
	return null


func _read_body(body: PlayerController) -> void:
	position = body.global_position
	on_floor = body.is_on_floor()
	var m := body.movement
	if m != null and m.tuning != null:
		has_movement = true
		speed = m.get_speed()
		top_speed = m.tuning.top_speed_mps
		speed_fraction = speed / top_speed if top_speed > 0.0 else 0.0
		turbo = m.turbo
		turbo_active = m.is_turbo_active()
		speed_scale = m.speed_scale
		turbo_scale = m.tuning.turbo_multiplier if turbo_active else 1.0
		hold_scale = m.hold_scale
		planting = m.is_planting()
	if m != null:
		velocity = m.velocity
		var flat := Vector2(velocity.x, velocity.z)
		if flat.length() >= 0.0001:
			heading_deg = rad_to_deg(atan2(flat.x, flat.y))
	var mv := body.carrier_moves
	if mv != null:
		has_moves = true
		move_state = mv.state
		move_time_left_s = mv.move_time_left_s()
		is_style_move = mv.is_style_move
		evading = mv.is_evading()
		dive_recover_s = mv.dive_recover_left()
		combo_count = mv.combo_count
		combo_time_left_s = mv.combo_time_left()
	var wm := body.wall_moves
	if wm != null:
		has_wall = true
		wall_state = wm.state
		wall_run_time_s = wm.wall_run_time()


func _reset() -> void:
	has_body = false
	has_movement = false
	speed = 0.0
	top_speed = 0.0
	speed_fraction = 0.0
	turbo = 0.0
	turbo_active = false
	speed_scale = 1.0
	turbo_scale = 1.0
	hold_scale = 1.0
	planting = false
	has_moves = false
	move_state = CarrierMoves.State.NONE
	move_time_left_s = 0.0
	is_style_move = false
	evading = false
	dive_recover_s = 0.0
	combo_count = 0
	combo_time_left_s = 0.0
	has_wall = false
	wall_state = WallMoves.State.NONE
	wall_run_time_s = 0.0
	has_tackle = false
	pin_elapsed_s = 0.0
	has_ball = false
	ball_state = Ball.State.DEAD
	ball_holder_team = NO_TEAM
	on_floor = false
	position = Vector3.ZERO
	velocity = Vector3.ZERO
	heading_deg = 0.0
