# Core rule numbers from docs/gdd/03-rules-of-the-game.md.
class_name RulesConfig
extends Resource

## Downs to reach the next first-down line.
@export var downs_per_series: int = 0
## Every drive starts this many yards from the receiving team's own goal line.
@export var drive_start_yd: float = 0.0
## Points for a touchdown.
@export var touchdown_points: int = 0
## Points for a safety, scored by the defense.
@export var safety_points: int = 0
## After a safety, the scoring team starts at this many yards from its own goal line.
@export var safety_restart_yd: float = 0.0

# --- Tries after a touchdown (docs/gdd/03-rules-of-the-game.md, "Conversions") ---

## Run try: the ball is this many yards from the goal line it attacks.
@export var run_try_spot_yd: float = 0.0
## Pass try: the ball is this many yards from the goal line it attacks.
@export var pass_try_spot_yd: float = 0.0
## Points for a run try that crosses the goal line.
@export var run_try_points: int = 0
## Points for a pass try (a completed forward pass that crosses the goal line).
@export var pass_try_points: int = 0
## Points to the defense for returning an interception or fumble to the other end zone.
@export var defensive_return_points: int = 0

# --- Clocks (docs/gdd/03-rules-of-the-game.md, "Clocks") ---

## Quarters in a game. Must be even: the first half is the first half of them.
@export var quarters_per_game: int = 0
## Length of one quarter, in seconds. The GDD option allows 2 to 5 minutes.
@export var quarter_length_sec: float = 0.0
## After a play ends, this many seconds come off the game clock (the "runoff").
@export var runoff_sec: float = 0.0
## No runoff when a play ends with this many seconds or fewer left in a half.
@export var runoff_exempt_final_sec: float = 0.0
## Timeouts each team gets per half. A timeout cancels the runoff.
@export var timeouts_per_half: int = 0
## Play clock, in seconds, from the whistle. Covers play selection and the line.
@export var play_clock_sec: float = 0.0
## PLACEHOLDER (not in the GDD): when the play clock runs out during play
## selection and the suggested play is picked, the line gets this many seconds
## before the ball is snapped automatically.
@export var play_clock_after_auto_pick_sec: float = 0.0

# --- Game length modes (docs/gdd/03-rules-of-the-game.md, "Overtime", "Mercy rule") ---

## How the game ends: by the game clock (with overtime on a tie) or at a score.
enum GameLength { TIMED, FIRST_TO }

## The default game length mode. The player's option (GameSettings
## gameplay/game_length) overrides it.
@export var game_length: GameLength = GameLength.TIMED
## "First to X": the game ends when a team reaches this many points. The game
## clock is off. The default; the player's option picks one of first_to_options.
@export var first_to_points: int = 0
## The targets the player can pick for "First to X".
@export var first_to_options: PackedInt32Array = PackedInt32Array()
## The mercy rule: the game ends early when a team leads by mercy_lead_points
## once the quarter mercy_after_quarter has been played. The default; the
## player's option (gameplay/mercy_rule) overrides it.
@export var mercy_rule_enabled: bool = false
## Lead, in points, that ends the game under the mercy rule.
@export var mercy_lead_points: int = 0
## The mercy rule applies from the end of this quarter on.
@export var mercy_after_quarter: int = 0
## Overtime: each possession starts this many yards from the goal line the team
## attacks (the opponent's 30). In data because 7v7 and 11v11 may differ.
@export var overtime_spot_yd: float = 0.0
