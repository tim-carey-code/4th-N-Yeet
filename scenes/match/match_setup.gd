# Everything the match scene (scenes/match/match.tscn, issue #96) needs that is
# not code: the field, team size, rules, both playbooks, AI tunings and the
# scene's own timings. Data file: data/match/capsule_match.tres.
class_name MatchSetup
extends Resource

@export var arena: ArenaData
## Team size (7v7 now, 11v11 later). No code assumes a number.
@export var team_config: TeamConfig
@export var rules: RulesConfig
## Plays the Coach AI picks from. Every team uses the same starter playbook.
@export var offense_playbook: Array[Play] = []
@export var defense_playbook: Array[Play] = []
@export var offense_ai: OffenseAITuning
@export var defense_ai: DefenseAITuning
@export var coach_ai: CoachAITuning
## Difficulty levels for the CPU team (issue #169). Null: every team plays the
## tunings above.
@export var difficulty_levels: DifficultyLevels
## Weather for the match (#378): footing, fumbles, catches, wind and light. Null is
## clear weather, which changes nothing.
@export var weather: WeatherPreset
## Optional Arcade Catch-Up / comeback pacing rule (#480). Off by default in
## competitive/sim settings.
@export var arcade_catch_up: bool = false
## Tuning for Arcade Catch-Up (#480). Null falls back to data/rules/catch_up_tuning.tres.
@export var catch_up_tuning: CatchUpTuning

@export_group("Pacing (guesses, GDD silent)")
## Seconds the teams stand on the line in PRE_SNAP before the AI snaps.
@export var pre_snap_s: float = 0.0
## Seconds the next play call waits after a touchdown while the scorer and his
## teammates celebrate (issue #394). 0 skips the celebration. A guess.
@export var touchdown_celebration_s: float = 0.0
## Seconds WHISTLE holds the post-play camera before the play resolves (issue
## #679). Replaces #421's post-tackle PLAY_CALL hold: the hold runs in WHISTLE
## for every ending except a score, and 0 resolves on the whistle frame.
@export var post_play_hold_s: float = 0.0
## Seconds a quarter or half break lasts before play goes on.
@export var period_break_s: float = 0.0
## A live play that runs this long is whistled dead where the ball is (a safety
## net so no AI stand-off can stall a game).
@export var max_play_s: float = 0.0

@export_group("Uniforms (issue #153)")
## Team 0 (home) and team 1 (visitor). Home always wears its dark set, the
## visitor its light set; see UniformMatchup.
@export var home_team: TeamUniforms
@export var visitor_team: TeamUniforms
## Every team in the game, used to find a light alternate for a mirror match.
@export var all_teams: Array[TeamUniforms] = []
## Light set for a mirror match when no other team exists.
@export var neutral_light: UniformColors


## Kit the player picked for each side (issue #296). Null: the matchup rule picks.
@export var home_kit: UniformColors
@export var visitor_kit: UniformColors
## Two kits whose main colours are closer than this (RGB distance, 0 to 1.73)
## clash. Guess for the game designer.
@export var kit_clash_distance: float = 0.25


## Kits for [home, visitor], per the matchup rule. A picked kit is kept unless it
## clashes with the other side: then the visitor, and failing that the home
## side, goes back to the matchup rule's kit.
func uniforms() -> Array[UniformColors]:
	var auto := UniformMatchup.resolve(home_team, visitor_team, all_teams, neutral_light)
	var home: UniformColors = home_kit if home_kit != null else auto[0]
	var visitor: UniformColors = visitor_kit if visitor_kit != null else auto[1]
	if kits_clash(home, visitor, kit_clash_distance):
		visitor = auto[1]
		if kits_clash(home, visitor, kit_clash_distance):
			home = auto[0]
	return [home, visitor] as Array[UniformColors]


## True when two kits are the same set or have near-identical main colours.
static func kits_clash(a: UniformColors, b: UniformColors, distance: float) -> bool:
	if a == null or b == null:
		return false
	if a == b:
		return true
	var d := Vector3(a.primary.r - b.primary.r, a.primary.g - b.primary.g, a.primary.b - b.primary.b)
	return d.length() < distance

@export_group("Human control (guess, GDD silent)")
## A defender stays under the human's control until another teammate is this
## much closer to the ball (stops control flickering between two defenders).
@export var human_switch_margin_m: float = 0.0
## Auto-switch keeps the human's defender while he is this close to the carrier
## or in a tackle lunge (0 = no lock), so the stick never jumps mid-tackle.
@export var human_switch_lock_m: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if arena == null:
		errors.append("no arena")
	if team_config == null or team_config.players_on_field <= 0:
		errors.append("no team size")
	if rules == null:
		errors.append("no rules")
	if offense_ai == null or defense_ai == null or coach_ai == null:
		errors.append("missing AI tuning")
	if difficulty_levels != null:
		for e in difficulty_levels.validate():
			errors.append("difficulty: %s" % e)
	if catch_up_tuning != null:
		for e in catch_up_tuning.validate():
			errors.append("catch_up: %s" % e)
	if offense_playbook.is_empty() or defense_playbook.is_empty():
		errors.append("empty playbook")
	for p in offense_playbook:
		if p == null or not p.is_offense():
			errors.append("offense playbook holds a non-offense play")
		elif team_config != null and p.formation.slots.size() != team_config.players_on_field:
			errors.append("play '%s' has %d players, the team has %d" % [p.display_name,
					p.formation.slots.size(), team_config.players_on_field])
	for p in defense_playbook:
		if p == null or p.is_offense():
			errors.append("defense playbook holds a non-defense play")
		elif team_config != null and p.formation.slots.size() != team_config.players_on_field:
			errors.append("play '%s' has %d players, the team has %d" % [p.display_name,
					p.formation.slots.size(), team_config.players_on_field])
	if touchdown_celebration_s < 0.0:
		errors.append("touchdown_celebration_s cannot be negative")
	if post_play_hold_s < 0.0:
		errors.append("post_play_hold_s cannot be negative")
	if pre_snap_s < 0.0 or period_break_s < 0.0 or max_play_s <= 0.0:
		errors.append("bad pacing values")
	if home_team == null or visitor_team == null or home_team.home == null \
			or visitor_team.away == null:
		errors.append("need a home and a visitor team with kits")
	elif neutral_light == null:
		errors.append("need a neutral light set")
	if human_switch_margin_m < 0.0:
		errors.append("switch margin cannot be negative")
	return errors
