# Snapshot of the game situation passed to CoachAI for play calling, try
# selection, and audibles (issue #78, docs/gdd/07). Field-size agnostic:
# yards_to_goal and yards_from_own_goal work for both 7v7 (80 yd) and 11v11 (100 yd).
class_name CoachSituation
extends RefCounted

## Current down (1..4).
var down: int = 1
## Yards needed to reach the next first-down line (or goal line).
var yards_to_go: float = 10.0
## Distance in yards from the ball to the offense's target goal line.
var yards_to_goal: float = 50.0
## Distance in yards from the offense's own goal line to the ball.
var yards_from_own_goal: float = 30.0
## Score differential from the calling coach's perspective (my_score - opponent_score).
var score_diff: int = 0
## Seconds remaining in the current quarter.
var time_remaining_s: float = 180.0
## Current quarter (1..4, or 5+ for overtime).
var quarter: int = 1
## True when selecting a post-touchdown conversion play (run 1-pt or pass 2-pt).
var is_try: bool = false
## True when the try being called is a run try: forward passes are off, so only run plays fit.
var run_try: bool = false
## Defenders aligned near the line of scrimmage (used by Legend audibles).
var defenders_in_box: int = 0
## Deep safeties aligned off the line (used by Legend audibles).
var deep_safeties: int = 0
## True when the calling coach's team has Yeet Mode active (boosts aggressive / 2-pt calls).
var yeet_mode_active: bool = false
