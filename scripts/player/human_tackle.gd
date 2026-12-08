# A human defender's tackle button (issue #28, docs/gdd/05). The AI defense
# driver never tackles for a human-controlled body, so the match calls this when
# the human presses tackle (wrap, or a big hit with turbo held) or dive tackle.
# It resolves through the live Tackle node exactly like an AI tackle: the same
# ranges and the same odds, from DefenseAITuning and TackleTuning. A miss
# costs missed_tackle_recover_s before the next try.
class_name HumanTackle
extends RefCounted

## Seconds until the human may try again after a miss.
var recover_s := 0.0


func advance(delta: float) -> void:
	recover_s = maxf(recover_s - delta, 0.0)


## One press. Returns the outcome, or Tackle.Outcome.NONE when nothing was
## tried (not ready, carrier out of reach, not a live play).
func attempt(tackler: PlayerController, carrier: PlayerController, tackle: Tackle,
		tuning: DefenseAITuning, dive: bool, big_hit: bool) -> Tackle.Outcome:
	if recover_s > 0.0 or tackler == null or carrier == null or tackle == null:
		return Tackle.Outcome.NONE
	var dist_yd := Vector2(tackler.global_position.x - carrier.global_position.x,
			tackler.global_position.z - carrier.global_position.z).length() / ArenaData.YARDS_TO_METERS
	var kind: int
	if dive:
		if dist_yd > tuning.dive_range_yd:
			return Tackle.Outcome.NONE
		kind = Tackle.Attempt.DIVE
	else:
		if dist_yd > tuning.wrap_range_yd:
			return Tackle.Outcome.NONE
		kind = Tackle.Attempt.BIG_HIT if big_hit else Tackle.Attempt.WRAP
	var c := TackleParticipant.new()
	c.mass_kg = tuning.carrier_mass_kg
	c.speed_mps = carrier.velocity.length()
	c.break_tackle = tuning.carrier_break_tackle
	c.strength = tuning.carrier_strength
	var t := TackleParticipant.new()
	t.mass_kg = tuning.default_mass_kg
	t.speed_mps = tackler.velocity.length()
	var outcome := tackle.attempt_tackle(carrier, c, tackler, t, kind)
	if outcome != Tackle.Outcome.NONE and not Tackle.is_down_outcome(outcome):
		recover_s = tuning.missed_tackle_recover_s
	return outcome
