# Blitz (issue #25, docs/gdd/07): runs the rush path, then closes on the QB at
# an intercept angle, leading him when he rolls out (#228). Once there's a
# runner, pursuit takes over like every defender.
class_name BlitzAI
extends DefenderAI

var waypoints_yd: PackedVector2Array = PackedVector2Array()
var current_waypoint: int = 0


func _goes_for_ball(_ctx: DefenseContext, _tuning: DefenseAITuning) -> bool:
	return false


func _assignment(delta: float, ctx: DefenseContext, tuning: DefenseAITuning) -> void:
	if current_waypoint < waypoints_yd.size():
		if _move_to(waypoints_yd[current_waypoint], delta, ctx, tuning.arrival_yd):
			current_waypoint += 1
		return
	var target := ctx.qb_role if ctx.carrier_role == &"" else ctx.carrier_role
	if ctx.offense_positions.has(target):
		_move_to(lead_target(target, ctx, tuning), delta, ctx)
	else:
		velocity_yd = Vector2.ZERO
