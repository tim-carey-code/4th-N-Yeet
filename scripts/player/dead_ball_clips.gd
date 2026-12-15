# Dead-ball and match-end clip picks (issue #758, batch 13).
#
# Keeps the clip decisions out of PlayerVisual so they carry their own tests:
# which dead-ball clip a body plays (if any) from the match phase, the fatigue
# threshold, and the per-player loop start offset that keeps a team from
# moving in sync. The offset is a golden-ratio spread, not a random pick: it
# is deterministic, so a test (or a replay) can never depend on a random clip
# choice.
#
# Visual only: nothing here changes gameplay, so the seeded sim output is the
# same with and without it.
class_name DeadBallClips
extends RefCounted

const WHISTLE_TIRED := &"whistle_tired"
const GAME_WIN_CHEER := &"game_win_cheer"
const GAME_LOSS_DEJECTED := &"game_loss_dejected"

## All three in play order for wiring and tests.
const CLIPS: Array[StringName] = [WHISTLE_TIRED, GAME_WIN_CHEER, GAME_LOSS_DEJECTED]

## Spread constant for the per-player loop start offsets (the golden ratio).
const GOLDEN_RATIO := 0.6180339887498949


## The dead-ball clip this body plays now, or &"" for none (Idle_A keeps
## playing). WHISTLE: tired players (energy at or below the fatigue tuning's
## whistle_tired_energy_max) hang on the tired loop. GAME_END: the winning
## team cheers, the losing team slumps; a tie cheers (nobody lost, and
## overtime means a recorded GAME_END almost always has a winner).
static func dead_ball_clip(phase: int, tired: bool, my_score: int, other_score: int) -> StringName:
	if phase == MatchStateMachine.Phase.WHISTLE:
		return WHISTLE_TIRED if tired else &""
	if phase == MatchStateMachine.Phase.GAME_END:
		return GAME_WIN_CHEER if my_score >= other_score else GAME_LOSS_DEJECTED
	return &""


## Whether a body with `energy` (0..1, FatigueTracker.get_energy()) plays the
## tired clip at the whistle. The threshold lives in FatigueTuning (a GUESS,
## issue #758: tune it after playtests).
static func is_tired(energy: float, fatigue: FatigueTuning) -> bool:
	return fatigue != null and energy <= fatigue.whistle_tired_energy_max


## Start offset into a 2 s loop for roster slot `index` (negative: 0), in
## seconds. Every player enters at a different share of the loop, so a team
## at the whistle or the final whistle does not move in lockstep; the same
## slot always gets the same offset.
static func start_offset_s(index: int, length_s: float) -> float:
	if length_s <= 0.0:
		return 0.0
	return fposmod(GOLDEN_RATIO * (float(maxi(index, 0)) + 1.0), 1.0) * length_s
