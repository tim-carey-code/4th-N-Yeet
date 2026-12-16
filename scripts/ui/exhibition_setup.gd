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
## Where the last matchup is kept (#795): PLAY NOW and the Exhibition screen
## start from it. Teams are stored by name; "" means the data default.
const PICKS_SECTION := &"exhibition"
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
## Kit choice per side (issue #296). AUTO: the matchup rule (dark home, light visitor).
enum Kit { AUTO, HOME, AWAY }
var home_kit_choice: Kit = Kit.AUTO
var visitor_kit_choice: Kit = Kit.AUTO
## Team name -> TeamRoster for the rating preview. Null or a missing team: no ratings.
var roster_provider: Callable = Callable()
var weights: OverallWeights = null


func _init(p_base: MatchSetup, p_settings: Node = null) -> void:
	base = p_base
	settings = p_settings
	var teams := base.all_teams
	home_index = maxi(teams.find(base.home_team), 0)
	visitor_index = maxi(teams.find(base.visitor_team), 0)


## Restores the last saved matchup (teams, kits, side). Unknown or missing
## teams keep the data defaults. Does nothing without a settings store.
func load_picks() -> void:
	if not _has_picks():
		return
	var home := _team_index(str(settings.get_value(PICKS_SECTION, &"home_team")))
	var visitor := _team_index(str(settings.get_value(PICKS_SECTION, &"visitor_team")))
	home_index = home if home >= 0 else maxi(base.all_teams.find(base.home_team), 0)
	visitor_index = visitor if visitor >= 0 else maxi(base.all_teams.find(base.visitor_team), 0)
	home_kit_choice = clampi(int(settings.get_value(PICKS_SECTION, &"home_kit")), 0, Kit.size() - 1) as Kit
	visitor_kit_choice = clampi(int(settings.get_value(PICKS_SECTION, &"visitor_kit")), 0, Kit.size() - 1) as Kit
	side = clampi(int(settings.get_value(PICKS_SECTION, &"side")), 0, Role.size() - 1) as Role


## Saves this matchup as the last picks.
func save_picks() -> void:
	if not _has_picks():
		return
	settings.set_value(PICKS_SECTION, &"home_team", home_team().team_name if home_team() != null else "")
	settings.set_value(PICKS_SECTION, &"visitor_team", visitor_team().team_name if visitor_team() != null else "")
	settings.set_value(PICKS_SECTION, &"home_kit", int(home_kit_choice))
	settings.set_value(PICKS_SECTION, &"visitor_kit", int(visitor_kit_choice))
	settings.set_value(PICKS_SECTION, &"side", int(side))


func _has_picks() -> bool:
	return settings != null and settings.has_method(&"has_setting") and settings.has_setting(PICKS_SECTION, &"home_team")


func _team_index(team_name: String) -> int:
	if team_name.is_empty():
		return -1
	for i in team_count():
		if base.all_teams[i] != null and base.all_teams[i].team_name == team_name:
			return i
	return -1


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


## Randomize (#351): picks the home and visitor teams, both kit choices and the
## side the human plays (home or visitor, never Watch) from `rng`. With two or
## more teams the two are never the same team. Settings are left alone.
func randomize_matchup(rng: RandomNumberGenerator) -> void:
	var n := team_count()
	if n > 0:
		home_index = rng.randi_range(0, n - 1)
		if n > 1:
			# Draw from the other n - 1 teams so the visitor is never the home team.
			visitor_index = (home_index + rng.randi_range(1, n - 1)) % n
		else:
			visitor_index = home_index
	home_kit_choice = rng.randi_range(0, Kit.size() - 1) as Kit
	visitor_kit_choice = rng.randi_range(0, Kit.size() - 1) as Kit
	side = (Role.HOME if rng.randi_range(0, 1) == 0 else Role.VISITOR) as Role


func step_kit(is_home: bool, direction: int) -> void:
	if is_home:
		home_kit_choice = posmod(int(home_kit_choice) + direction, Kit.size()) as Kit
	else:
		visitor_kit_choice = posmod(int(visitor_kit_choice) + direction, Kit.size()) as Kit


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
	out.home_kit = _picked_kit(out.home_team, home_kit_choice)
	out.visitor_kit = _picked_kit(out.visitor_team, visitor_kit_choice)
	return out


func _picked_kit(team: TeamUniforms, choice: Kit) -> UniformColors:
	match choice:
		Kit.HOME:
			return team.home
		Kit.AWAY:
			return team.away
	return null


## Summary for a team (true: home), or null when no roster is known for it.
func rating_summary(is_home: bool) -> TeamRatingSummary:
	if not roster_provider.is_valid() or weights == null:
		return null
	var team := home_team() if is_home else visitor_team()
	var roster: TeamRoster = roster_provider.call(team.team_name)
	if roster == null:
		return null
	return TeamRatingSummary.of(roster, base.team_config.players_on_field, weights)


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
		"rosters": _launch_rosters(),
	}


## [home roster, visitor roster] for the match, or empty when none are known.
func _launch_rosters() -> Array[TeamRoster]:
	var out: Array[TeamRoster] = []
	if not roster_provider.is_valid():
		return out
	out.append(roster_provider.call(home_team().team_name))
	out.append(roster_provider.call(visitor_team().team_name))
	if out[0] == null or out[1] == null:
		out.clear()
	return out
