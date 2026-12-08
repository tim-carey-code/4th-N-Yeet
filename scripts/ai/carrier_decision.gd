# When an AI ball carrier pitches (issue #72, rule from #31). Ball only carries
# out laterals; deciding is the AI's job. A carrier pitches when a tackler
# closes in (Lateral.ai_wants_lateral), checked every
# LateralTuning.ai_decision_interval_s, and a new carrier waits one interval
# first. A QB who can still throw the forward pass doesn't pitch (the passing
# game, OffenseCoordinator, decides that), and the human's carrier never does.
class_name CarrierDecision
extends RefCounted

## Only decide for this team's carriers; -1 decides for any non-human carrier
## (AI vs AI).
var team: int = -1
var rng := RandomNumberGenerator.new()

var _cooldown := 0.0
var _last_holder: Node = null


## A new play: forget the last carrier.
func reset() -> void:
	_cooldown = 0.0
	_last_holder = null


## Call once per physics frame. Returns true if it pitched.
func step(delta: float, ball: Ball) -> bool:
	if ball == null or ball.lateral_tuning == null:
		return false
	if ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		_last_holder = null
		return false
	if ball.holder != _last_holder:
		_last_holder = ball.holder
		_cooldown = ball.lateral_tuning.ai_decision_interval_s
	_cooldown -= delta
	if _cooldown > 0.0:
		return false
	var carrier := _catcher_of(ball.holder)
	if carrier == null or carrier.team == ball.human_team or (team >= 0 and carrier.team != team):
		return false
	if ball.can_throw():
		return false
	_cooldown = ball.lateral_tuning.ai_decision_interval_s
	var catchers := ball.get_tree().get_nodes_in_group(BallCatcher.GROUP) if ball.is_inside_tree() else []
	if Lateral.ai_wants_lateral(carrier, catchers, ball.holding_dir(), ball.lateral_tuning, rng):
		return ball.lateral()
	return false


static func _catcher_of(node: Node) -> BallCatcher:
	if node is BallCatcher:
		return node
	for child in node.get_children():
		if child is BallCatcher:
			return child
	return null
