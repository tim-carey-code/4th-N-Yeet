# Man coverage (issue #25, docs/gdd/07): trails one receiver with a reaction
# delay, keeping a cushion on the goal-line side.
class_name ManCoverageAI
extends DefenderAI

## The offensive role to cover. If this offense has no such role, the
## coordinator gives him the nearest receiver nobody else is covering.
var target_role: StringName = &""


func _goes_for_ball(ctx: DefenseContext, tuning: DefenseAITuning) -> bool:
	return ctx.ball_target_role == target_role or super._goes_for_ball(ctx, tuning) \
		or _breaks_on_far_ball(ctx, tuning)


func _assignment(delta: float, ctx: DefenseContext, tuning: DefenseAITuning) -> void:
	if not ctx.offense_positions.has(target_role):
		velocity_yd = Vector2.ZERO
		return
	var seen: Vector2 = ctx.delayed(target_role, tuning.reaction_delay_s)[0]
	_move_to(seen + Vector2(0.0, tuning.man_trail_yd * ctx.offense_attack_dir), delta, ctx)
