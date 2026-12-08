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

@export_group("Tries (docs/gdd/03)")
## Run try: from the opponent's 5.
@export var run_try_spot_yd: float = 0.0
## Pass try: from the opponent's 10.
@export var pass_try_spot_yd: float = 0.0

@export_group("Pacing (guesses, GDD silent)")
## Seconds the teams stand on the line in PRE_SNAP before the AI snaps.
@export var pre_snap_s: float = 0.0
## Seconds a quarter or half break lasts before play goes on.
@export var period_break_s: float = 0.0
## A live play that runs this long is whistled dead where the ball is (a safety
## net so no AI stand-off can stall a game).
@export var max_play_s: float = 0.0

@export_group("Capsule prototype look")
## Body colour per team (placeholder until jerseys; index = team).
@export var team_colors: PackedColorArray = PackedColorArray()

@export_group("Human control (guess, GDD silent)")
## A defender stays under the human's control until another teammate is this
## much closer to the ball (stops control flickering between two defenders).
@export var human_switch_margin_m: float = 0.0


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
	if arena != null and (run_try_spot_yd <= 0.0 or pass_try_spot_yd <= 0.0 \
			or run_try_spot_yd >= arena.field_length_yd or pass_try_spot_yd >= arena.field_length_yd):
		errors.append("try spots must be inside the field")
	if pre_snap_s < 0.0 or period_break_s < 0.0 or max_play_s <= 0.0:
		errors.append("bad pacing values")
	if team_colors.size() < 2:
		errors.append("need a colour for each team")
	if human_switch_margin_m < 0.0:
		errors.append("switch margin cannot be negative")
	return errors
