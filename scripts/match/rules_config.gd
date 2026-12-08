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
