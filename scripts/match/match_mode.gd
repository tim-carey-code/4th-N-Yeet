# Configures how Match runs: standard game, Practice sandbox, or a Street Mini-Game
# (issue #482). Data resources live in data/rules/.
class_name MatchMode
extends Resource

enum Kind { STANDARD, PRACTICE, MINI_GAME }

@export var id: StringName = &""
@export var title_key: StringName = &""
@export var description_key: StringName = &""
@export var kind: Kind = Kind.STANDARD
## Disables the game clock and quarter/game end transitions.
@export var untimed: bool = false
## Keeps possession and resets to 1st down after turnovers or 4th down stops.
@export var infinite_downs: bool = false
## Default ball spot (yards from own goal line) for PRACTICE mode.
@export var practice_default_spot_yd: float = 0.0
## Yard step for spot-nudge controls in PRACTICE mode.
@export var practice_spot_step_yd: float = 0.0
## Rule resource when kind == MINI_GAME and the game is played inside Match.
@export var mini_game: MiniGameRule = null
## A mini-game with its own scene instead of Match (Crush the Carrier). When
## set, the Main Menu opens this scene and mini_game is not needed.
@export_file("*.tscn") var scene_path: String = ""


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("match mode id is empty")
	if not Kind.values().has(kind):
		errors.append("invalid match mode kind")
	if kind == Kind.PRACTICE:
		if practice_default_spot_yd <= 0.0:
			errors.append("PRACTICE mode requires positive practice_default_spot_yd")
		if practice_spot_step_yd <= 0.0:
			errors.append("PRACTICE mode requires positive practice_spot_step_yd")
	if kind == Kind.MINI_GAME:
		if mini_game == null and scene_path == "":
			errors.append("MINI_GAME mode requires a mini_game rule or a scene_path")
		elif mini_game != null:
			for e: String in mini_game.validate():
				errors.append("mini_game: %s" % e)
	return errors
