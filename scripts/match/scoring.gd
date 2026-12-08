# The score of a match: points per team, from docs/gdd/03-rules-of-the-game.md.
# Point values come from RulesConfig (data/rules/default_rules.tres). Tries
# after a touchdown (1 or 2 points) come with the conversions issue, not here.
class_name MatchScore
extends RefCounted

## What a team scored. Conversions add their own kinds when they land.
enum Kind { TOUCHDOWN, SAFETY }

## Two teams, numbered 0 and 1, as in MatchClock.
const TEAM_COUNT := 2

var _rules: RulesConfig
var _points: Array[int] = [0, 0]


func _init(rules: RulesConfig) -> void:
	_rules = rules


## Points a score of this kind is worth. 0 for an unknown kind.
func points_for(kind: int) -> int:
	match kind:
		Kind.TOUCHDOWN:
			return _rules.touchdown_points
		Kind.SAFETY:
			return _rules.safety_points
	return 0


## Gives team (0 or 1) a score of this kind. Returns the points added: 0 for an
## unknown team or kind, which changes nothing.
func add(team: int, kind: int) -> int:
	if team < 0 or team >= TEAM_COUNT:
		return 0
	var points := points_for(kind)
	_points[team] += points
	return points


## A team's total. 0 for an unknown team.
func get_points(team: int) -> int:
	if team < 0 or team >= TEAM_COUNT:
		return 0
	return _points[team]


func reset() -> void:
	_points = [0, 0]
