extends Node
## Global signal bus (autoload "Events").
##
## Systems emit and listen here instead of calling each other
## (docs/gdd/14-godot-technical-architecture.md). Rules for this file:
## - Signals are grouped under a header per emitter.
## - A signal is added in the PR that first emits it, with a comment saying
##   exactly when it fires. Match flow signals come with the match state machine.

# --- Settings (emitted by GameSettings) ---

## One setting changed through GameSettings.set_value(), including each key
## that reset_section() or reset_all() puts back to its default. Not emitted
## by load_settings(); listen to settings_reloaded for that.
signal setting_changed(section: StringName, key: StringName, value: Variant)

## load_settings() finished (at startup, or when called again). Every value
## may have changed, so read the ones you use again.
signal settings_reloaded

# --- Saves (emitted by SaveService) ---

## SaveService.save_slot() wrote the slot to disk.
signal save_completed(slot: int)

## SaveService.save_slot() could not write the slot; error is a Godot Error.
signal save_failed(slot: int, error: int)

# --- Input (emitted by InputService) ---

## The player used a different device than last time (keyboard and mouse, or a
## gamepad). device_type is "keyboard", "xbox", "playstation" or "steam_deck";
## device_id is -1 for the keyboard and mouse, else the gamepad's id. Prompts
## listen to this to switch glyphs.
signal input_device_changed(device_type: StringName, device_id: int)

## An action's bindings changed (rebind, reset, or settings reloaded). Emitted
## once per action, so prompts showing that action can redraw.
signal input_binding_changed(action: StringName)

## A gamepad assigned to a player slot was unplugged. The slot stays reserved
## with no active device until a pad reconnects or the slot is reassigned or
## unassigned. Pause menus and co-op lobbies listen to this.
signal input_slot_disconnected(slot: int, device_id: int)

## A reserved (disconnected) player slot received a device again, either from
## automatic reconnect or manual assignment, and its per-slot actions were
## rebuilt for device_id.
signal input_slot_reconnected(slot: int, device_id: int)

# --- Audio (emitted by AudioService) ---

## An announcer line started playing. line_id is the id given to
## AudioService.queue_announcer_line() (empty if none).
signal announcer_line_started(line_id: StringName)

## An announcer line ended or was skipped. Fires before the next queued line
## starts. The music fades back up once the queue is empty.
signal announcer_line_finished(line_id: StringName)

# --- Match flow (emitted by MatchStateMachine, scripts/match/) ---
# Phases and outcomes are MatchStateMachine.Phase and MatchStateMachine.Outcome
# values. Phase changes are announced in order: a request made by a listener
# while a phase change is being announced runs after every listener has heard it.

## The match moved to a new phase. is_try is true when the play being called,
## lined up, run or whistled is a try after a touchdown.
signal match_phase_changed(phase: int, previous_phase: int, is_try: bool)

## The whistle was resolved into an outcome (from match_play_outcome_decided).
## Fires just before the phase changes back to PLAY_CALL. was_try is true when
## the play that just ended was a try.
signal match_play_resolved(outcome: int, was_try: bool)

## A request did not fit the current phase (or carried an unknown outcome) and
## was ignored. request is the request signal's name without "match_" (for
## example &"ball_snapped"), or &"start_match" for a second start.
signal match_transition_rejected(request: StringName, phase: int)

# --- Match flow requests (emitted by other systems, heard by MatchStateMachine, MatchClock and MatchRules) ---

## Both sides have a play (picked by a human, by the AI, or by the play clock).
## Moves PLAY_CALL to PRE_SNAP.
signal match_play_calls_locked

## The ball was snapped (by the snap button or by the play clock). Moves
## PRE_SNAP to LIVE.
signal match_ball_snapped

## The ball is dead: tackle, wall pin, score, incomplete pass. Moves LIVE to
## WHISTLE.
signal match_play_ended

## The ball is dead and spotted, in WHISTLE, by whatever ended the play (tackle,
## wall pin, score, incomplete pass: the spot of the snap). spot_yd is yards
## from the goal line of the team that had the ball at the snap: 0 or less is
## its own end zone, the field length or more the end zone it attacks.
## defense_has_ball is true when the defense ended the play holding the ball
## (interception, recovered fumble). Heard by MatchRules, once per whistle.
signal match_ball_spotted(spot_yd: float, defense_has_ball: bool)

## The rules looked at the whistled play and picked its outcome
## (MatchStateMachine.Outcome). MatchRules emits it after match_ball_spotted.
## Moves WHISTLE back to PLAY_CALL.
signal match_play_outcome_decided(outcome: int)

## Both sides are done with the break after a quarter or half ended (the
## scoreboard, halftime screen and so on). Moves QUARTER_END or HALF_END to
## PLAY_CALL; the next quarter starts there.
signal match_period_continued

## A team (0 or 1) asks for a timeout. MatchClock decides if it is allowed.
signal match_timeout_requested(team: int)

# --- Match rules (emitted by MatchRules, scripts/match/) ---

## A team (0 or 1) scored, at the whistle after match_ball_spotted. kind is a
## MatchScore.Kind, points what it was worth, and score_0 and score_1 both
## teams' totals after it.
signal match_scored(team: int, kind: int, points: int, score_0: int, score_1: int)

## The down and distance for the next normal play (not a try), sent each time
## PLAY_CALL starts, right after match_phase_changed is heard by MatchRules.
## offense is the team (0 or 1) with the ball. spot_yd and line_to_gain_yd are
## yards from the offense's own goal line; line_to_gain_yd is the field length
## when the goal line is the target.
signal match_downs_changed(offense: int, down: int, spot_yd: float, line_to_gain_yd: float)

# --- Match clocks (emitted by MatchClock, scripts/match/) ---

## A team's timeout was accepted. timeouts_left is what that team has left in
## this half.
signal match_timeout_used(team: int, timeouts_left: int)

## The play clock reached 0 during play selection (phase is PLAY_CALL). Whoever
## owns the play-call screen picks the suggested play for the side that has not
## picked, then locks the play calls. At 0 on the line MatchClock snaps the ball
## itself, with match_ball_snapped.
signal match_play_clock_expired(phase: int)

# --- Yeet Meter (emitted by MatchYeetMeter, scripts/match/) ---

## A team's (0 or 1) Yeet Meter value or active state changed. value is 0.0 to
## 1.0 of a full meter; is_active is true while its cash-in is on.
signal yeet_meter_changed(team: int, value: float, is_active: bool)

## A team earned Yeet Meter points (#515). `amount` is meter points on the meter's
## own scale (a full meter is tuning.max_value), `kind` names the play (for example
## &"wall_slam") and `style` is true for a style play. The style ticker shows it.
signal yeet_meter_awarded(team: int, kind: StringName, amount: float, style: bool)

## A team cashed in a full Yeet Meter: its boost runs until the possession
## changes (or the tuning's play cap).
signal yeet_meter_activated(team: int)

## A team's cash-in ended.
signal yeet_meter_ended(team: int)

## A team cashed in while the other was in Yeet mode (#789, decision 0021): both
## modes are off and the cash-in is spent.
signal yeet_meter_clashed(team: int)
