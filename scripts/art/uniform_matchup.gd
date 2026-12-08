# Picks the two kits for a game (issue #153, approved by Tim 2026-12-08, art
# bible matchup rule): the home team always wears its dark home set and the
# visitor its light away set, so one side is always dark and one always light.
# Same-set pairings are never allowed. Node-free.
class_name UniformMatchup
extends RefCounted


## Returns [home_colors, visitor_colors]. When the same team is on both sides,
## the visitor wears another team's light set from `all_teams`, or `neutral_light`
## when there is no other team.
static func resolve(home_team: TeamUniforms, visitor_team: TeamUniforms,
		all_teams: Array[TeamUniforms], neutral_light: UniformColors) -> Array[UniformColors]:
	var visitor: UniformColors = visitor_team.away
	if visitor_team == home_team or visitor_team.team_name == home_team.team_name:
		visitor = neutral_light
		for team in all_teams:
			if team != null and team.team_name != home_team.team_name and team.away != null:
				visitor = team.away
				break
	return [home_team.home, visitor] as Array[UniformColors]
