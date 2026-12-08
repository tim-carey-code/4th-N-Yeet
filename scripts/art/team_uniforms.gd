# A team's two kits (issue #153, traces to #127): a dark home set and a light
# away set. Data files live in data/teams/ (team_*.tres).
class_name TeamUniforms
extends Resource

@export var team_name: String = ""
## Three-letter scoreboard tag, unique per team.
@export var abbreviation: String = ""
## Dark set, worn when the team is at home.
@export var home: UniformColors
## Light set, worn when the team is the visitor.
@export var away: UniformColors
