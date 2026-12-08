# The player's choices on the Exhibition setup screen (issue #163): who is home,
# who is the visitor, which side the human plays, difficulty and game length.
# Node-free, so it is tested without a scene.
#
# Teams come from MatchSetup.all_teams (data), never a hard-coded list. Game
# length, first-to target, quarter length, mercy rule and difficulty are the
# player's saved options (GameSettings gameplay/*), shared with the Options
# screen; Match and MatchRules read them when the game starts. Teams and side
# are per game and live here.
class_name ExhibitionSetup
extends RefCounted

## Which side the human plays. CPU_VS_CPU: nobody (Watch).
enum Role { HOME, VISITOR, CPU_VS_CPU }

const SETTINGS_SECTION := &"gameplay"
## Settings the screen edits, in the order the rows show them.
const SETTING_KEYS: Array[StringName] = [
	&"difficulty", &"game_length", &"first_to_points", &"quarter_minutes", &"mercy_rule",
]

var base: MatchSetup
## The player's options store. Null means no settings rows.
var settings: Node = null
var home_index := 0
var visitor_index := 1
var side: Role = Role.HOME


func _init(p_base: MatchSetup, p_settings: Node = null) -> void:
	base = p_base
	settings = p_settings
	var teams := base.all_teams
	home_index = maxi(teams.find(base.home_team), 0)
	visitor_index = maxi(teams.find(base.visitor_team), 0)


func team_count() -> int:
	return base.all_teams.size()


## Moves a team choice by direction (-1 or +1), wrapping round the list. A mirror
## match (both sides the same team) is allowed: UniformMatchup gives the visitor
## another light set.
func step_team(is_home: bool, direction: int) -> void:
	var n := team_count()
	if n == 0:
		return
	if is_home:
		home_index = posmod(home_index + direction, n)
	else:
		visitor_index = posmod(visitor_index + direction, n)


func step_side(direction: int) -> void:
	side = posmod(int(side) + direction, Role.size()) as Role


func home_team() -> TeamUniforms:
	return base.all_teams[home_index] if team_count() > 0 else base.home_team


func visitor_team() -> TeamUniforms:
	return base.all_teams[visitor_index] if team_count() > 0 else base.visitor_team


## The team the human plays (0 home, 1 visitor), or -1 to watch.
func human_team() -> int:
	match side:
		Role.HOME:
			return 0
		Role.VISITOR:
			return 1
	return -1


## The Match setup for these choices: the base data with the chosen teams.
func build_match_setup() -> MatchSetup:
	var out := base.duplicate() as MatchSetup
	out.home_team = home_team()
	out.visitor_team = visitor_team()
	return out


## Kits [home, visitor] the game will use (dark home, light visitor).
func kits() -> Array[UniformColors]:
	return build_match_setup().uniforms()


## True when a setting row applies (first-to target only for a first-to game).
func setting_applies(key: StringName) -> bool:
	if key == &"first_to_points":
		return get_setting(&"game_length") == &"first_to"
	return true


func get_setting(key: StringName) -> Variant:
	if settings == null or not settings.has_setting(SETTINGS_SECTION, key):
		return null
	return settings.get_value(SETTINGS_SECTION, key)


## Steps a setting through its allowed values, as the Options screen does.
func step_setting(key: StringName, direction: int, wrap: bool) -> void:
	var choices := setting_choices(key)
	if choices.is_empty():
		return
	var i := maxi(choices.find(get_setting(key)), 0)
	var j := posmod(i + direction, choices.size()) if wrap \
			else clampi(i + direction, 0, choices.size() - 1)
	settings.set_value(SETTINGS_SECTION, key, choices[j])


func setting_choices(key: StringName) -> Array:
	if settings == null or not settings.has_setting(SETTINGS_SECTION, key):
		return []
	var limits: Dictionary = settings.get_limits(SETTINGS_SECTION, key)
	if limits.has("options"):
		return (limits["options"] as Array).duplicate()
	var current: Variant = settings.get_value(SETTINGS_SECTION, key)
	if typeof(current) == TYPE_BOOL:
		return [false, true]
	if limits.has("min") and limits.has("max") and typeof(current) == TYPE_INT:
		var out: Array = []
		for v in range(int(limits["min"]), int(limits["max"]) + 1):
			out.append(v)
		return out
	return []


## What the Match scene is launched with.
func launch_config() -> Dictionary:
	return {
		"setup": build_match_setup(),
		"human_team": human_team(),
		"difficulty": get_setting(&"difficulty"),
	}
