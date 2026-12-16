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
		tuning: DefenseAITuning, dive: bool, big_hit: bool, nearby_defenders: int = 0) -> Tackle.Outcome:
	# Haymaker: pressing tackle again while holding a grab throws the carrier.
	if tackle != null and tackler != null and tackle.is_grabbing(tackler) and not dive:
		return tackle.grab_throw()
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
	var outcome := tackle.attempt_tackle(carrier, c, tackler, t, kind, nearby_defenders)
	if outcome != Tackle.Outcome.NONE and outcome != Tackle.Outcome.FUMBLE \
			and not Tackle.is_down_outcome(outcome):
		var cd := tuning.missed_tackle_recover_s
		if kind == Tackle.Attempt.DIVE and tackle.tuning != null:
			cd = maxf(cd, tackle.tuning.dive_tackle_cooldown_s)
		recover_s = cd
	return outcome


## One strip press (issue #120, RB / U): a short-range swipe at the ball. Hit or
## miss, the swipe has a cooldown (strip_cooldown_s), and a miss also costs
## strip_miss_recover_s. Returns FUMBLE on a hit, BROKEN_TACKLE on a miss, NONE
## when nothing was tried (not ready, out of reach, not a live play).
func strip(stripper: PlayerController, carrier: PlayerController, tackle: Tackle,
		defense: DefenseAITuning) -> Tackle.Outcome:
	if recover_s > 0.0 or stripper == null or carrier == null or tackle == null \
			or tackle.tuning == null or defense == null:
		return Tackle.Outcome.NONE
	var dist_yd := Vector2(stripper.global_position.x - carrier.global_position.x,
			stripper.global_position.z - carrier.global_position.z).length() / ArenaData.YARDS_TO_METERS
	if dist_yd > tackle.tuning.strip_range_yd:
		return Tackle.Outcome.NONE
	var c := TackleParticipant.new()
	c.mass_kg = defense.carrier_mass_kg
	c.speed_mps = carrier.velocity.length()
	c.break_tackle = defense.carrier_break_tackle
	c.strength = defense.carrier_strength
	var t := TackleParticipant.new()
	t.mass_kg = defense.default_mass_kg
	t.speed_mps = stripper.velocity.length()
	var outcome := tackle.attempt_strip(carrier, c, stripper, t)
	if outcome == Tackle.Outcome.NONE:
		return outcome
	recover_s = tackle.tuning.strip_cooldown_s
	if outcome != Tackle.Outcome.FUMBLE:
		recover_s += tackle.tuning.strip_miss_recover_s
	return outcome


## Applies the miss/whiff recovery cooldown after an active tackle lunge ends
## without a down or fumble.
func apply_lunge_miss_cooldown(attempt: int, tackle: Tackle, tuning: DefenseAITuning) -> void:
	if tuning == null:
		return
	var cd := tuning.missed_tackle_recover_s
	if attempt == Tackle.Attempt.DIVE and tackle != null and tackle.tuning != null:
		cd = maxf(cd, tackle.tuning.dive_tackle_cooldown_s)
	recover_s = maxf(recover_s, cd)
