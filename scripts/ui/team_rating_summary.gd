# A team's strengths at a glance for the Exhibition matchup preview (issue #296).
# Averages the starters' Overall (position weights from data/players/
# overall_weights.tres) and speed rating. Node-free.
#
# Guess for the game designer (GDD 08 has no team rating): Overall is the mean of
# the Offense and Defense numbers, and each is the mean of the starters' Overall
# at their offense or defense position.
class_name TeamRatingSummary
extends RefCounted

var overall := 0
var offense := 0
var defense := 0
var speed := 0


## Summary of the first `starters` players of a roster (all zeros when empty).
static func of(roster: TeamRoster, starters: int, weights: OverallWeights) -> TeamRatingSummary:
	var out := TeamRatingSummary.new()
	if roster == null or weights == null:
		return out
	var players := roster.starters(starters)
	if players.is_empty():
		return out
	var off := 0.0
	var def := 0.0
	var spd := 0.0
	for p in players:
		off += p.overall_offense(weights)
		def += p.overall_defense(weights)
		spd += p.speed
	var n := float(players.size())
	out.offense = roundi(off / n)
	out.defense = roundi(def / n)
	out.speed = roundi(spd / n)
	out.overall = roundi((off + def) / (2.0 * n))
	return out


## The four numbers in display order: [stat key, value].
func entries() -> Array:
	return [[&"overall", overall], [&"offense", offense], [&"defense", defense], [&"speed", speed]]
