# One team of the Franchise league (issue #195, docs/gdd/09): its save id, its
# kits and, for the hand-made teams, its roster. A team without a roster gets a
# generated one (FranchiseLeague.roster_for), seeded by the run so it is the
# same every time the save is loaded.
class_name FranchiseLeagueTeam
extends Resource

## Save id (lower case, never shown). FranchiseState stores these.
@export var id: String = ""
@export var uniforms: TeamUniforms
## Hand-made roster (starters first). Null: generated from the run's seed.
@export var roster: TeamRoster


func display_name() -> String:
	return uniforms.team_name if uniforms != null else id
