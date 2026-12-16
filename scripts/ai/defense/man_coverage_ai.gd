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
	_move_to(cover_spot(target_role, ctx, tuning), delta, ctx)


## Where a cover defender runs to stay on a receiver: where he saw him
## reaction_delay_s ago, man_trail_yd on the goal-line side. With defender IQ he
## also plays the route: the sighting is moved on along the receiver's run by
## the delay plus coverage_lead_s (times iq_level), so he sits on the break
## instead of trailing it.
static func cover_spot(role: StringName, ctx: DefenseContext, tuning: DefenseAITuning) -> Vector2:
	var seen := ctx.delayed(role, tuning.reaction_delay_s)
	var at: Vector2 = seen[0]
	var lead_s := tuning.coverage_lead_s * tuning.iq_level
	if lead_s > 0.0:
		at = ctx.clamp_to_field(at + (seen[1] as Vector2) * (tuning.reaction_delay_s + lead_s))
	return at + Vector2(0.0, tuning.man_trail_yd * ctx.offense_attack_dir)
