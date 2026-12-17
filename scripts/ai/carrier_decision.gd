# When an AI ball carrier pitches (issue #72, rule from #31). Ball only carries
# out laterals; deciding is the AI's job. A carrier pitches when a tackler
# closes in (Lateral.ai_wants_lateral), checked every
# LateralTuning.ai_decision_interval_s, and a new carrier waits one interval
# first. A carrier held in a grab (Haymaker) rolls ai_grab_lateral_chance once
# per grab and, when a teammate can take it, pitches a beat into the grab.
# A QB who can still throw the forward pass doesn't pitch (the passing
# game, OffenseCoordinator, decides that), and the human's carrier never does.
class_name CarrierDecision
extends RefCounted

## Only decide for this team's carriers; -1 decides for any non-human carrier
## (AI vs AI).
var team: int = -1
var rng := RandomNumberGenerator.new()

var _cooldown := 0.0
var _last_holder: Node = null
## The grabbed carrier this decision has rolled for, and when it pitches (seconds
## left; INF when it rolled no).
var _grab_rolled_for: Node = null
var _grab_pitch_in_s := INF


## A new play: forget the last carrier.
func reset() -> void:
	_cooldown = 0.0
	_last_holder = null
	_grab_rolled_for = null
	_grab_pitch_in_s = INF


## Call once per physics frame. Returns true if it pitched. `tackle` (may be null)
## tells it when the carrier is held in a grab.
func step(delta: float, ball: Ball, tackle: Tackle = null) -> bool:
	if ball == null or ball.lateral_tuning == null:
		return false
	if ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		_last_holder = null
		return false
	if ball.holder != _last_holder:
		_last_holder = ball.holder
		_cooldown = ball.lateral_tuning.ai_decision_interval_s
	_cooldown -= delta
	var carrier := _catcher_of(ball.holder)
	if carrier == null or carrier.team == ball.human_team or (team >= 0 and carrier.team != team):
		return false
	if ball.can_throw():
		return false
	if is_instance_valid(tackle) and (tackle.is_grabbed(ball.holder) or tackle.is_grabbed(carrier.get_parent())):
		return _step_grabbed(delta, ball, carrier)
	_grab_rolled_for = null
	if _cooldown > 0.0:
		return false
	_cooldown = ball.lateral_tuning.ai_decision_interval_s
	var catchers := _catchers(ball)
	if Lateral.ai_wants_lateral(carrier, catchers, ball.holding_dir(), ball.lateral_tuning, rng):
		return ball.lateral()
	return false


## Held in a grab: one roll per grab; on a yes, pitch once the delay runs out, to
## a teammate who can take it (none: hold on and go down).
func _step_grabbed(delta: float, ball: Ball, carrier: BallCatcher) -> bool:
	var t := ball.lateral_tuning
	if ball.holder != _grab_rolled_for:
		_grab_rolled_for = ball.holder
		_grab_pitch_in_s = INF
		if t.ai_grab_lateral_chance > 0.0 and rng.randf() < t.ai_grab_lateral_chance:
			_grab_pitch_in_s = rng.randf_range(t.ai_grab_lateral_min_s, maxf(t.ai_grab_lateral_max_s,
					t.ai_grab_lateral_min_s))
		return false
	if _grab_pitch_in_s == INF:
		return false
	_grab_pitch_in_s -= delta
	if _grab_pitch_in_s > 0.0:
		return false
	_grab_pitch_in_s = INF
	if Lateral.pick_target(carrier, _catchers(ball), ball.holding_dir(), t) == null:
		return false
	return ball.lateral()


static func _catchers(ball: Ball) -> Array:
	return ball.get_tree().get_nodes_in_group(BallCatcher.GROUP) if ball.is_inside_tree() else []


static func _catcher_of(node: Node) -> BallCatcher:
	if node is BallCatcher:
		return node
	for child in node.get_children():
		if child is BallCatcher:
			return child
	return null
