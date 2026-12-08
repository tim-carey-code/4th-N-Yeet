# What a headless AI-vs-AI sim plays (issue #26, docs/gdd/07). One file per
# format; data/sim/sim_7v7.tres is the starter capsule match.
class_name SimConfig
extends Resource

@export var display_name: String = ""
## Games to play, and the seed that makes them repeat.
@export var games: int = 0
@export var seed_value: int = 1
@export var arena: ArenaData
@export var rules: RulesConfig
## Folders of .tres Play files the coaches pick from.
@export_dir var offense_playbook_dir: String = ""
@export_dir var defense_playbook_dir: String = ""
## Plays to use instead of the folders (tests, custom formats). Empty means
## load the folder.
@export var offense_plays: Array[Play] = []
@export var defense_plays: Array[Play] = []
@export var offense_tuning: OffenseAITuning
@export var defense_tuning: DefenseAITuning
@export var coach_tuning: CoachAITuning

@export_group("Simulation")
## Fixed step for the play harness (seconds).
@export var step_s: float = 0.0
## A play still going after this long ends as a TIMEOUT (seconds).
@export var max_play_s: float = 0.0
## A game with more plays than this is stopped and reported as stuck.
@export var max_plays_per_game: int = 0
## Yards from the goal line a try is snapped from, by the coach's run or pass
## choice (GDD 03: run try from the 5, pass try from the 10). The sim's own
## spot until the conversions issue gives the rules one.
@export var try_run_distance_yd: float = 0.0
@export var try_pass_distance_yd: float = 0.0
## A play "wins" for the offense when it gains at least this many yards, makes
## a first down or scores.
@export var success_yards: float = 0.0


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if games <= 0:
		errors.append("games must be positive")
	for key: String in ["arena", "rules", "offense_tuning", "defense_tuning", "coach_tuning"]:
		if get(key) == null:
			errors.append("%s is missing" % key)
	for key: String in ["step_s", "max_play_s", "try_run_distance_yd", "try_pass_distance_yd"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	if max_plays_per_game <= 0:
		errors.append("max_plays_per_game must be positive")
	if success_yards < 0.0:
		errors.append("success_yards must be 0 or more")
	if arena != null and maxf(try_run_distance_yd, try_pass_distance_yd) >= arena.field_length_yd:
		errors.append("try distances must be inside the field")
	var off := get_offense_plays()
	var def := get_defense_plays()
	if off.is_empty():
		errors.append("no offense plays (offense_plays or offense_playbook_dir)")
	if def.is_empty():
		errors.append("no defense plays (defense_plays or defense_playbook_dir)")
	for p in off:
		if not p.is_offense():
			errors.append("%s is not an offensive play" % p.display_name)
	for p in def:
		if p.is_offense():
			errors.append("%s is not a defensive play" % p.display_name)
	return errors


func get_offense_plays() -> Array[Play]:
	return _valid(offense_plays) if not offense_plays.is_empty() else load_plays(offense_playbook_dir)


func get_defense_plays() -> Array[Play]:
	return _valid(defense_plays) if not defense_plays.is_empty() else load_plays(defense_playbook_dir)


static func _valid(plays: Array[Play]) -> Array[Play]:
	var out: Array[Play] = []
	for p in plays:
		if p != null and p.validate().is_empty():
			out.append(p)
	return out


## Every valid Play in a folder, sorted by file name so runs repeat.
static func load_plays(dir_path: String) -> Array[Play]:
	var plays: Array[Play] = []
	if dir_path.is_empty() or not DirAccess.dir_exists_absolute(dir_path):
		return plays
	var files := Array(DirAccess.get_files_at(dir_path))
	files.sort()
	for f: String in files:
		# Exported builds list .tres files as .tres.remap.
		var name := f.trim_suffix(".remap")
		if not name.ends_with(".tres"):
			continue
		var play := load(dir_path.path_join(name)) as Play
		if play != null and play.validate().is_empty():
			plays.append(play)
	return plays
