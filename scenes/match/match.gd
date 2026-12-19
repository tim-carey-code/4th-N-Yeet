# The match scene (issue #96, Piece D of #28): every match system wired into one
# CPU-vs-CPU game that plays from the first drive to GAME_END.
#
# Built in code from a MatchSetup (data/match/capsule_match.tres) so team size,
# rules and playbooks all come from data: the Field, the Ball, the
# MatchStateMachine with its MatchClock, MatchRules, the live Tackle node,
# IncomingPassWiring (#83), Blocking (#231), one AIOffenseDriver and one AIDefenseDriver per team
# (#72, #91), the HUD (#27), a placeholder camera and players_on_field capsule
# players per team, each with a BallCatcher.
#
# Field frame: team 0 defends the home goal line (field yard 0, world -Z) and
# attacks +Z for the whole game; team 1 the other way. (Decision 0014: the teams
# do not change ends.)
#
# Each play:
# - PLAY_CALL: both Coach AIs call a play (and, after a touchdown, the try type).
#   The bodies line up on their formations at the line of scrimmage MatchRules
#   gives (a try: the GDD's run or pass try spot), the drivers of the team with
#   the ball and the team without are set up, and the play calls are locked.
# - PRE_SNAP: after setup.pre_snap_s, the ball is snapped. A human offense waits
#   that long, then snaps with the snap button (or the play clock does it, #112).
# - LIVE: the drivers play it out. A carrier who crosses the goal line his team
#   attacks is whistled down there (a score); a play longer than
#   setup.max_play_s is whistled where the ball is.
# - WHISTLE: the whistle frame captures the spot (where the carrier went down,
#   or the line of scrimmage after an incomplete pass, a throw-away or a pass
#   still in the air), then the match holds setup.post_play_hold_s on the play
#   before spotting it for MatchRules (Events.match_ball_spotted) and moving on
#   (#679). A scoring whistle and a hold of 0 resolve on the whistle frame, and
#   the game clock stays stopped through the hold.
# - QUARTER_END / HALF_END: after setup.period_break_s, play goes on.
#
# Human control (human_team >= 0, #28): that team's play calls come from the
# Play Picker (#92) instead of the Coach AI, the Ball listens to the human's
# pass buttons, and HumanControl picks the one body the human plays each live
# frame (the carrier, else the teammate nearest the ball; switch_defender jumps
# to the next). Everyone else on that team is still run by the AI drivers. The
# MatchCamera (#86) follows the ball and the carrier.
#
# Pre-snap (#165): while the human's team is lined up, flip_play mirrors the
# called play and audible opens a strip of up to 4 audibles (PreSnapAudibles,
# data/match/pre_snap_tuning.tres); either one re-lines that team up and
# re-prepares both AI drivers. The snap (or the play clock) closes the strip.
# Every defender is kept behind the line of scrimmage until the snap.
#
# Tries: the rules own the spot and points (MatchRules, #109). The coach's pick
# goes to rules.choose_try(); a run try turns forward passes off on the Ball and
# a caught pass is reported to the rules for the pass try.
#
# Tests set auto_run = false before adding the scene and call step(delta),
# which advances every system in a fixed order instead of the engine's frames.
class_name Match
extends Node3D

## The game is over (GAME_END). Final points for each team.
signal finished(score_0: int, score_1: int)
## Game momentum moved (#378): -1 (away) to +1 (home) and its MomentumTracker.Hype tier.
signal momentum_changed(value: float, tier: int)

const EventsBus := preload("res://scripts/autoload/events.gd")
const DEFAULT_SETUP := preload("res://data/match/capsule_match.tres")
const DEFAULT_CATCH_UP := preload("res://data/rules/catch_up_tuning.tres")
## The in-match soundtrack (Tim's Suno songs, shuffled).
const MATCH_PLAYLIST := preload("res://data/audio/match_playlist.tres")
## Teammates this close to a touchdown scorer join his celebration (issue #394).
const TD_CHEER_RADIUS_M := 12.0
const DEFAULT_PRE_SNAP := preload("res://data/match/pre_snap_tuning.tres")
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const MAIN_MENU_PATH := "res://scenes/menus/main_menu.tscn"
const HUD_SCENE := preload("res://scenes/match/hud/hud.tscn")
const PICKER_SCENE := preload("res://scenes/match/hud/play_picker.tscn")
const END_SCREEN_SCENE := preload("res://scenes/match/hud/end_of_game_screen.tscn")
const PAUSE_SCENE := preload("res://scenes/match/hud/pause_menu.tscn")
const OPTIONS_SCENE := preload("res://scenes/menus/options_menu.tscn")
const CAMERA_SCENE := preload("res://scenes/match/match_camera.tscn")
const TEAM_COUNT := 2
## Margin inside the arena walls/floor when lining up formations (capsule radius 0.35 m + clearance).
const LINEUP_WALL_MARGIN_M := 0.5
const Phase := MatchStateMachine.Phase
const DEFENSIVE_ACTIONS: Array[StringName] = [&"strip", &"dive_tackle", &"tackle", &"swat"]
const CARRIER_BUTTONS: Array[StringName] = [&"dive", &"stiff_arm", &"spin", &"juke_left", &"juke_right", &"jump"]
const GAMEPLAY_BUTTONS: Array[StringName] = [&"snap", &"turbo", &"style", &"strip", &"dive_tackle", &"tackle", &"swat",
	&"dive", &"stiff_arm", &"spin", &"juke_left", &"juke_right", &"jump"]

@export var setup: MatchSetup = DEFAULT_SETUP
## Start the game as soon as the scene is ready.
@export var auto_start := true
## False: nothing moves on engine frames; call step(delta) (tests).
@export var auto_run := true
## Set above 0 to use this quarter length (the game length option, and tests).
@export var quarter_length_override_sec := 0.0
## Seed for the Coach AIs, the ball and tackles (repeatable games).
@export var seed_value := 1
## Build the HUD and the play picker (tests leave them out).
@export var with_hud := true
## The team a human plays (0 or 1), or -1 for a CPU-vs-CPU game.
@export var human_team := -1
## The InputService player slot of that human (0 is the first pad or keyboard).
## The snap and throw-away read this slot's actions (decision 0013).
@export var human_slot := 0
## Difficulty level id for the CPU team (issue #169), e.g. &"legend". Empty: the
## player's gameplay/difficulty option when auto_run, else the default level.
## The human's team always plays the setup's own tunings.
@export var difficulty: StringName = &""
## Franchise Heat (issue #195, docs/gdd/09): when 0 or more, the CPU team plays
## the difficulty blend at this d instead of a level. -1: use `difficulty`.
@export var heat_d := -1.0
## False hides Rematch on the end-of-game screen (a Franchise game is played once).
@export var allow_rematch := true
## Audibles, flip and the pre-snap line of scrimmage clamp (#165).
@export var pre_snap_tuning: PreSnapTuning = DEFAULT_PRE_SNAP
## Mode configuration: standard match, Practice sandbox, or Street Mini-Game (#482).
@export var match_mode: MatchMode = null

## The bus to use. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## Optional hook called instead of get_tree().quit() (used by tests).
var quit_handler: Callable = Callable()
## Optional hook called instead of switching to the main menu scene (used by tests).
var main_menu_handler: Callable = Callable()
## Optional hook called at GAME_END with (score_0, score_1, stats: MatchStats),
## before the end-of-game screen shows; kept across a restart (Franchise, #195).
var finished_handler: Callable = Callable()

var field: Field
var ball: Ball
var state_machine: MatchStateMachine
var clock: MatchClock
var rules: MatchRules
var tackle: Tackle
## Block engagement between the offense's blockers and the defense (#231).
var blocking: Blocking
## Keeps bodies from standing inside each other (Haymaker).
var body_spacing: BodySpacing
## Defenders dive on the pile after a tackle (Haymaker).
var dogpile: Dogpile
## Hits squash and stretch the bodies (Haymaker).
var contact_pop: ContactPop
## The Yeet Meter (#164).
var yeet_meter: MatchYeetMeter
var pass_wiring: IncomingPassWiring
## Box score and Player of the Game stats (#170); listens only.
var stats_feed: MatchStatsFeed
var drive_log := DriveLog.new()
## Calls QB sacks for the stats, announcer, banner and Yeet Meter (#226).
var sack_detector: SackDetector
## Weather (#378): clear unless MatchSetup.weather says otherwise.
var weather: MatchWeather
## Live game momentum (#378): drives the crowd's swells and the HUD meter.
var momentum := MomentumTracker.new()
var _match_crowd: MatchCrowd
var _decided_outcome := -1
var camera: MatchCamera
var hud: Hud
## Big-play hit-stop, shake, slow-mo and banner (#171). Only on engine frames.
var juice: MatchJuice
## Turf ring where the pass in the air will land (#198).
var landing_ring: PassLandingRing
var flight_fx: BallFlightFx
## Floating 3D callout popups above big plays (#339).
var world_popups: WorldPopupFeed
var picker: PlayPicker
## The human's pre-snap audible strip, hint and callout (#165).
var audible_strip: AudibleStrip
var end_screen: EndOfGameScreen
var _match_music: PlaylistPlayer = null
var pause_menu: PauseMenu
## The settings screen the pause menu opens (#140).
var options_menu: OptionsMenu
## Photo Mode, opened from the pause menu (#184).
var photo_mode: PhotoMode
## Records every live play, read-only, for Instant Replay (#261).
var replay_recorder: ReplayRecorder
## Instant Replay, opened from the pause menu (#261).
var instant_replay: InstantReplay
## The debug overlay (#197): F4 draws capsule hitboxes and the catch / strip /
## wall-move radii. Off until pressed; while off it draws nothing.
var debug_visualizer: DebugVisualizer
## The debug telemetry panel (#493): F3 shows the human body's live speed,
## state windows and style feed. Off until pressed; while off it builds
## nothing.
var debug_telemetry: DebugTelemetryOverlay
var human_control: HumanControl
var human_tackle := HumanTackle.new()
var mini_game_session: MiniGameSession = null
var practice_hud: PracticeHud = null
var mini_game_hud: MiniGameHud = null
var offense_drivers: Array[AIOffenseDriver] = []
var defense_drivers: Array[AIDefenseDriver] = []
var coaches: Array[CoachAI] = []
## The AI tunings each team plays (DifficultyRamp.Tunings), by team.
var team_ai: Array[DifficultyRamp.Tunings] = []
## Each team's bodies, in formation slot order.
var rosters: Array = []
## The sound effects listener, when the match has a HUD (#131).
var _match_sfx: MatchSfx = null
## Who the bodies are, by team (issue #179). Set before the scene is added.
## Starters default to roster order unless a side has depth chart assignments.
## Empty: bodies keep their default ratings.
var team_rosters: Array[TeamRoster] = []
## Franchise opponent rating bonus (issue #195, docs/gdd/09: +1 overall every
## few games), added to the difficulty's bonus on the CPU team.
var franchise_opponent_bonus := 0
## Comeback assist rating points on the human team now.
var _comeback_nudge := 0
## The plays called for the play now running.
var offense_play: Play
var defense_play: Play
## What the offense's coach saw when calling the play now running.
var offense_situation: CoachSituation
## Team with the ball at the snap, and where the line of scrimmage is (field yards).
var offense_team := 0
var los_field_yd := 0.0
## Plays run so far (snaps).
var plays_run := 0
## The human's called play is flipped (mirrored) now (#165).
var human_flipped := false
## The human audibled out of the play he called on this down (#165).
var human_audibled := false

var _rng := RandomNumberGenerator.new()
## The catcher of a wall catch that `caught` is about to report (#232).
var _wall_catcher: BallCatcher = null
var _mini_game_wall_catch := false
var _practice_spot_yd := 0.0
var _phase: int = Phase.NONE
var _is_try := false
var _phase_time := 0.0
var _calls_pending := false
## Seconds the next play call waits while a touchdown celebration plays (#394).
var _celebration_left_s := 0.0
## Seconds left in the post-play WHISTLE hold before the play resolves (#679).
## Replaces #421's post-tackle PLAY_CALL hold, which ate play clock instead.
var _post_play_hold_left_s := 0.0
var _spot_pending := false
## Why the whistle blew, derived from the spot captured on the whistle frame
## (#679). Only SCORE changes flow (it skips the hold).
enum WhistleReason { SCORE, DOWN, INCOMPLETE, OTHER }
var _whistle_reason := WhistleReason.OTHER
## The spot captured on the whistle frame (#679), in yards from the offense's
## own goal line, and whether the defense ended up holding the ball.
var _spot_team_yd := 0.0
var _spot_defense_has_ball := false
## Where the ball was on the whistle frame; the camera's whistle shot aims here
## when there is no one to follow (#679).
var _whistle_point := Vector3.ZERO
var _incomplete := false
var _fumbled_out_of_bounds := false
var _drive_play_pending := false
var _drive_start_yd := 0.0
var _drive_down := 0
var _drive_to_go := 0.0
var _drive_play_name := ""
var _drive_snap_clock := 0.0
var _drive_live_seconds := 0.0
var _drive_flags: Array[StringName] = []
var _drive_takeaway := false
var _drive_score_kind := -1
## A forward pass was still in the air when the play was whistled.
var _whistled_in_flight := false
## Where the carrier went down (#277): a big hit throws him back, but the ball is
## spotted where he was hit. Valid while _has_down_spot.
var _down_spot := Vector3.ZERO
var _has_down_spot := false
var _down_carrier: Node3D = null
var _spot_captured := false
var _scored_in_live := false
var _connected_bus: EventsBus = null
var _los_marker: Marker3D
## The called play's route arrows, shown to the human's offense before the snap (#276).
var _route_preview: RoutePreview
var _human_calling := false
var _gameplay_input := GameplayInputBuffer.new()
var _switch_was_down := false
var _flip_was_down := false
var _audible_was_down := false
## Active pre-snap shift targets (body -> target world pos) when flipping a play (#293).
var _pre_snap_shifts: Dictionary = {}
var _replay_from_picker := false
## Facing direction (+1 / -1 along the field) each shifting body ends up in.
var _pre_snap_dirs: Dictionary = {}
## The bodies each driver was given for the play now called, by role.
var _off_bodies: Dictionary[StringName, PlayerController] = {}
var _def_bodies: Dictionary[StringName, PlayerController] = {}
## The pause menu is up and the match is frozen (#122).
var _game_paused := false
var _focus_before_pause: Control = null


## Quarter length to play: the export if set, else the player's game length
## option (gameplay/quarter_minutes, 2 to 5 minutes; issue #60). A match stepped
## by hand (auto_run off, tests) always uses the rules' length.
func _quarter_length_sec() -> float:
	if quarter_length_override_sec > 0.0 or not auto_run:
		return quarter_length_override_sec
	var settings := get_node_or_null(^"/root/GameSettings")
	if settings == null or not settings.has_setting(&"gameplay", &"quarter_minutes"):
		return 0.0
	return float(settings.get_value(&"gameplay", &"quarter_minutes")) * 60.0


## The tunings a team's AI plays: the setup's own for the human's team (and
## when the setup has no difficulty levels), else the chosen difficulty level.
func _tunings_for(team: int) -> DifficultyRamp.Tunings:
	if setup.difficulty_levels == null or team == human_team:
		var base := DifficultyRamp.Tunings.new()
		base.offense = setup.offense_ai
		base.defense = setup.defense_ai
		base.coach = setup.coach_ai
		return base
	if heat_d >= 0.0:
		return DifficultyRamp.blend(setup.difficulty_levels, heat_d)
	return DifficultyRamp.for_id(setup.difficulty_levels, _difficulty_id())


## Gives a team's bodies their players' ratings, every one shifted by `points`.
func _apply_ratings(team: int, points: int) -> void:
	if team >= team_rosters.size() or team_rosters[team] == null or team >= rosters.size():
		return
	var bodies: Array = rosters[team]
	var players := team_rosters[team].players
	for body: PlayerController in bodies:
		var index := body.roster_index
		if index >= 0 and index < players.size():
			body.set_player_data(RatingAdjust.shifted(players[index], points))


func _rating_points_for(team: int) -> int:
	if team == human_team:
		return _comeback_nudge
	return team_ai[team].opponent_rating_bonus + franchise_opponent_bonus


## Comeback assist (#179): before each play the trailing human team gets the
## level's rating nudge. The player's gameplay/comeback_assist option beats the
## level's own setting.
func _update_comeback() -> void:
	if human_team < 0 or setup.difficulty_levels == null or rules == null:
		return
	var level := DifficultyRamp.for_id(setup.difficulty_levels, _difficulty_id())
	var option := ComebackNudge.FROM_LEVEL
	var settings := get_node_or_null(^"/root/GameSettings") if auto_run else null
	if settings != null and settings.has_setting(&"gameplay", &"comeback_assist"):
		option = StringName(settings.get_value(&"gameplay", &"comeback_assist"))
	var setting := ComebackNudge.resolve(option, level.comeback_assist)
	var nudge := ComebackNudge.nudge(setting, rules.get_score(human_team) - rules.get_score(1 - human_team), level)
	if nudge != _comeback_nudge:
		_comeback_nudge = nudge
		_apply_ratings(human_team, nudge)


## Arcade Catch-Up (#480): optional comeback pacing rule, off by default.
## Updates Tackle and Ball catch-up scales from current score deficit before each play.
func _update_catch_up() -> void:
	if ball == null or tackle == null or rules == null:
		return
	var enabled := _is_arcade_catch_up_enabled()
	var cu_tuning: CatchUpTuning = setup.catch_up_tuning if setup.catch_up_tuning != null else DEFAULT_CATCH_UP
	if not enabled or cu_tuning == null:
		ball.catch_up_catch_scales = [1.0, 1.0]
		tackle.catch_up_break_tackle_scales = [1.0, 1.0]
		tackle.catch_up_offense_fumble_scales = [1.0, 1.0]
		tackle.catch_up_defense_fumble_scales = [1.0, 1.0]
		return
	for t: int in [0, 1]:
		var mods := cu_tuning.modifiers_for(true, rules.get_score(t), rules.get_score(1 - t))
		var opp_mods := cu_tuning.modifiers_for(true, rules.get_score(1 - t), rules.get_score(t))
		tackle.catch_up_break_tackle_scales[t] = float(mods["break_tackle_scale"])
		tackle.catch_up_offense_fumble_scales[t] = float(mods["offense_fumble_scale"])
		tackle.catch_up_defense_fumble_scales[t] = float(mods["defense_fumble_scale"])
		ball.catch_up_catch_scales[t] = float(mods["offense_catch_scale"]) * float(opp_mods["defense_breakup_scale"])


## Returns whether Arcade Catch-Up is active for this match.
## When auto_run is true (live player match), GameSettings gameplay/arcade_catch_up
## overrides setup.arcade_catch_up; when auto_run is false (tests/harness), setup wins.
func _is_arcade_catch_up_enabled() -> bool:
	var enabled := setup != null and setup.arcade_catch_up
	if auto_run:
		var settings := get_node_or_null(^"/root/GameSettings")
		if settings != null and settings.has_setting(&"gameplay", &"arcade_catch_up"):
			enabled = bool(settings.get_value(&"gameplay", &"arcade_catch_up"))
	return enabled


## The difficulty export if set, else the player's option when auto_run, else
## the levels' default.
func _difficulty_id() -> StringName:
	if difficulty != &"":
		return difficulty
	if auto_run:
		var settings := get_node_or_null(^"/root/GameSettings")
		if settings != null and settings.has_setting(&"gameplay", &"difficulty"):
			return StringName(settings.get_value(&"gameplay", &"difficulty"))
	return setup.difficulty_levels.default_id


func _ready() -> void:
	for e in setup.validate():
		push_error("Match: invalid match setup: %s" % e)
	for e in pre_snap_tuning.validate():
		push_error("Match: invalid pre-snap tuning: %s" % e)
	if match_mode != null:
		for e in match_mode.validate():
			push_error("Match: invalid match mode: %s" % e)
	_rng.seed = seed_value
	_build()
	AdvancedVideoApplier.apply(get_node_or_null(^"/root/GameSettings"), self)
	if auto_start:
		start.call_deferred()


func _exit_tree() -> void:
	if photo_mode != null and is_instance_valid(photo_mode):
		photo_mode.close()
	if instant_replay != null and is_instance_valid(instant_replay):
		instant_replay.close()
	_set_tree_paused(false)
	if juice != null:
		juice.cancel_effects()
	if weather != null:
		weather.restore_environment()
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus.match_play_resolved.disconnect(_on_drive_play_resolved)
		_connected_bus.match_scored.disconnect(_on_drive_score)
		_connected_bus.match_scored.disconnect(_on_momentum_scored)
		_connected_bus.match_play_resolved.disconnect(_on_momentum_play_resolved)
		_connected_bus.match_play_outcome_decided.disconnect(_on_outcome_decided)
		if mini_game_session != null:
			_connected_bus.match_scored.disconnect(_on_mini_game_scored)
			_connected_bus.match_play_resolved.disconnect(_on_mini_game_play_resolved)
		_connected_bus = null


## Starts the game: the first play call.
func start() -> bool:
	return state_machine.start_match()


func _physics_process(delta: float) -> void:
	if auto_run:
		_sample_gameplay_input(delta)
		_tick(delta)


func _practice_action(action: StringName) -> StringName:
	var slot := human_slot if human_slot >= 0 else 0
	var slotted := InputService.action_name(slot, action)
	return slotted if InputMap.has_action(slotted) else action


func _practice_spot_step_yd() -> float:
	if match_mode != null and match_mode.practice_spot_step_yd > 0.0:
		return match_mode.practice_spot_step_yd
	return 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not is_practice_mode() or _game_paused or _phase == Phase.NONE or _phase == Phase.GAME_END:
		return
	if event.is_action_pressed(_practice_action(&"practice_reset")):
		practice_reset_play(true)
	elif event.is_action_pressed(_practice_action(&"practice_new_play")):
		practice_reset_play(false)
	elif event.is_action_pressed(_practice_action(&"practice_swap_sides")):
		practice_swap_sides()
	elif event.is_action_pressed(_practice_action(&"practice_spot_back")):
		var step_yd := _practice_spot_step_yd()
		if step_yd > 0.0:
			practice_nudge_spot(-step_yd)
	elif event.is_action_pressed(_practice_action(&"practice_spot_forward")):
		var step_yd := _practice_spot_step_yd()
		if step_yd > 0.0:
			practice_nudge_spot(step_yd)


## Route arrows (#276): only the human's own offense sees them, only before the
## snap. Never shows the CPU's routes to a human on defense.
func _sync_route_preview() -> void:
	if _route_preview == null:
		return
	var show := human_team >= 0 and human_team == offense_team and _phase == Phase.PRE_SNAP
	_route_preview.sync(offense_play, los_field_yd, attack_dir_of(offense_team), setup.arena, show)


## One fixed step of the whole match, for tests (auto_run = false): AI, bodies,
## ball, clock, then the match flow.
func step(delta: float) -> void:
	if _game_paused:
		return
	_sample_gameplay_input(delta)
	for d in offense_drivers:
		d.step(delta)
	for d in defense_drivers:
		d.step(delta)
	dogpile.step(delta)
	blocking.step_match(delta)
	for roster: Array in rosters:
		for body: PlayerController in roster:
			body.physics_step(delta)
	body_spacing.step_match()
	tackle.step_grab(delta)
	tackle.step_throw(delta)
	ball.advance(delta)
	clock.advance(delta)
	camera.step_camera(delta)
	_tick(delta)


func get_phase() -> int:
	return _phase


## True while the pause menu is up (#122).
func is_game_paused() -> bool:
	return _game_paused


## Freezes the match (clock, play clock, AI, bodies, ball, picker) and opens the
## pause menu. Refused with no menu, before the game starts and once it ends.
func pause_game() -> bool:
	if _game_paused or pause_menu == null or _phase == Phase.NONE or _phase == Phase.GAME_END:
		return false
	_game_paused = true
	if juice != null:
		juice.menu_paused = true
		juice.cancel_effects()
	if audible_strip != null:
		audible_strip.close()
	_focus_before_pause = get_viewport().gui_get_focus_owner()
	_set_tree_paused(true)
	var can_timeout := human_team >= 0 and clock.can_call_timeout(human_team)
	pause_menu.show_stats(stats_feed.stats if stats_feed != null else null,
			rules.get_score(0), rules.get_score(1))
	pause_menu.open(can_timeout, replay_recorder != null and replay_recorder.has_clip()
			and instant_replay != null)
	return true


## Closes the menu and carries on exactly where the match stopped.
func resume_game() -> void:
	if not _game_paused:
		return
	_replay_from_picker = false
	_game_paused = false
	if photo_mode != null:
		photo_mode.close()
	if instant_replay != null:
		instant_replay.close()
	pause_menu.close()
	options_menu.close_advanced_video()
	options_menu.visible = false
	_set_tree_paused(false)
	if juice != null:
		juice.menu_paused = false
		juice.tick()
	# The menu's confirm button is often the snap button: a press that began in
	# the menu, still held on resume, must not snap the ball (#112).
	_gameplay_input.clear()
	_gameplay_input.sample(human_slot, GAMEPLAY_BUTTONS)
	_read_switch_edge()
	_read_pre_snap_edges()
	if _focus_before_pause != null and is_instance_valid(_focus_before_pause) \
			and _focus_before_pause.is_visible_in_tree():
		_focus_before_pause.grab_focus()
	_focus_before_pause = null


func toggle_pause() -> void:
	if _game_paused:
		resume_game()
	else:
		pause_game()


## The human calls a timeout from the pause menu, then play resumes. The
## clock effects (runoff refund, timeout count) apply as the timeout is called;
## the game clock only starts moving again once resume_game() unpauses.
func _on_pause_settings() -> void:
	pause_menu.close()
	options_menu.open()


## Pause menu -> Photo Mode: the menu steps aside, the free camera takes over.
func _on_pause_photo_mode() -> void:
	if photo_mode == null:
		return
	var hud_nodes: Array[Node] = []
	for n: Node in [hud, picker.get_parent() if picker != null else null]:
		if n != null:
			hud_nodes.append(n)
	var world := get_node_or_null(^"WorldEnvironment") as WorldEnvironment
	photo_mode.setup(setup.arena, camera, world.environment if world != null else null, hud_nodes)
	pause_menu.close()
	if not photo_mode.enter():
		pause_menu.show_again(true)


func _on_photo_mode_exited() -> void:
	if _game_paused:
		pause_menu.show_again(true)


## Pause menu -> Instant Replay (#261): the menu steps aside, the viewer plays
## this play back; Back restores every transform and the menu returns.
func _on_pause_replay() -> void:
	if instant_replay == null:
		return
	var hud_nodes: Array[Node] = []
	for n: Node in [hud, picker.get_parent() if picker != null else null]:
		if n != null:
			hud_nodes.append(n)
	instant_replay.setup(replay_recorder, ball, rosters, camera, hud_nodes)
	pause_menu.close()
	if not instant_replay.enter():
		pause_menu.show_again(false, true)


## One-button replay from Play Call (#791): pauses the match clock/play clock
## while InstantReplay shows the last play, then returns to Play Call on exit.
func _on_picker_replay() -> void:
	if _game_paused or _phase != Phase.PLAY_CALL or instant_replay == null or replay_recorder == null or not replay_recorder.has_clip():
		return
	var hud_nodes: Array[Node] = []
	for n: Node in [hud, picker.get_parent() if picker != null else null]:
		if n != null:
			hud_nodes.append(n)
	_focus_before_pause = get_viewport().gui_get_focus_owner()
	_replay_from_picker = true
	_game_paused = true
	_set_tree_paused(true)
	instant_replay.setup(replay_recorder, ball, rosters, camera, hud_nodes)
	if not instant_replay.enter():
		_focus_before_pause = null
		_replay_from_picker = false
		_game_paused = false
		_set_tree_paused(false)


func _on_replay_exited() -> void:
	if _replay_from_picker:
		_replay_from_picker = false
		_focus_before_pause = null
		_game_paused = false
		_set_tree_paused(false)
		if picker != null and picker.visible and not picker.get_play_buttons().is_empty():
			picker.get_play_buttons()[0].grab_focus()
	elif _game_paused:
		pause_menu.show_again(false, true)


func _on_options_closed() -> void:
	if _game_paused:
		pause_menu.show_again()


func _on_pause_timeout() -> void:
	if human_team >= 0:
		_bus().match_timeout_requested.emit(human_team)
	resume_game()


## The tree is only really paused when the match runs on engine frames: a match
## stepped by hand (tests) is frozen by the flag alone.
func _set_tree_paused(value: bool) -> void:
	if auto_run and is_inside_tree():
		get_tree().paused = value


## Reloads the match scene with the same setup, teams and settings (#121).
## Returns the replacement Match node, or null if this node is not in a tree.
func rematch() -> Match:
	if not is_inside_tree():
		return null
	_game_paused = false
	if juice != null:
		juice.cancel_effects()
	if pause_menu != null:
		pause_menu.close()
		options_menu.visible = false
	_set_tree_paused(false)
	var parent := get_parent()
	var tree := get_tree()
	var packed: PackedScene = load(scene_file_path) as PackedScene if scene_file_path != "" else null
	var next := packed.instantiate() as Match if packed != null else Match.new()
	next.setup = setup
	next.human_team = human_team
	next.human_slot = human_slot
	next.difficulty = difficulty
	next.heat_d = heat_d
	next.team_rosters = team_rosters
	next.franchise_opponent_bonus = franchise_opponent_bonus
	next.allow_rematch = allow_rematch
	next.finished_handler = finished_handler
	next.quarter_length_override_sec = quarter_length_override_sec
	next.seed_value = seed_value + 1
	next.with_hud = with_hud
	next.auto_start = auto_start
	next.auto_run = auto_run
	next.match_mode = match_mode
	next.events = events
	next.quit_handler = quit_handler
	next.main_menu_handler = main_menu_handler
	var was_current := tree.current_scene == self
	parent.remove_child(self)
	parent.add_child(next)
	if was_current:
		tree.current_scene = next
	queue_free()
	return next


## Leaves the match for the Main Menu (#183), from Pause or the end-of-game
## screen: unpauses the tree, drops the juice effects and frees this Match
## (its exit hooks stop the crowd bed). The menu scene comes up deferred.
func return_to_main_menu() -> void:
	_game_paused = false
	_set_tree_paused(false)
	if juice != null:
		juice.cancel_effects()
	if main_menu_handler.is_valid():
		main_menu_handler.call()
		return
	if is_inside_tree():
		get_tree().change_scene_to_file.call_deferred(MAIN_MENU_PATH)


## Closes the game to the desktop (no screen offers this now; the Main Menu does).
func quit_game() -> void:
	_set_tree_paused(false)
	if quit_handler.is_valid():
		quit_handler.call()
		return
	if is_inside_tree():
		get_tree().quit()


## A team's attack direction along the field (+1 toward the away goal line).
static func attack_dir_of(team: int) -> int:
	return 1 if team == 0 else -1


## Field yards (from the home goal line) to yards from team's own goal line.
func to_team_yd(field_y: float, team: int) -> float:
	return field_y if attack_dir_of(team) == 1 else setup.arena.field_length_yd - field_y


## Yards from team's own goal line to field yards.
func to_field_yd(team_y: float, team: int) -> float:
	return team_y if attack_dir_of(team) == 1 else setup.arena.field_length_yd - team_y


# --- Building ---

func _build() -> void:
	var bus := _bus()
	weather = MatchWeather.new(setup.weather)
	_apply_weather_environment()
	bus.match_scored.connect(_on_momentum_scored)
	bus.match_play_resolved.connect(_on_momentum_play_resolved)
	bus.match_play_outcome_decided.connect(_on_outcome_decided)
	field = Field.new()
	field.name = "Field"
	field.arena = setup.arena
	add_child(field)

	ball = BALL_SCENE.instantiate() as Ball
	ball.name = "Ball"
	ball.events = events
	ball.rng.seed = seed_value
	ball.human_team = human_team
	ball.arena = setup.arena
	ball.input_player_slot = human_slot if human_team >= 0 else -1
	ball.weather = weather
	ball.catch_chance_scale = weather.preset.catch_scale
	add_child(ball)

	clock = MatchClock.new()
	clock.name = "Clock"
	clock.events = events
	clock.rules = setup.rules
	clock.quarter_length_override_sec = _quarter_length_sec()
	clock.auto_advance = auto_run
	if match_mode != null:
		clock.untimed = match_mode.untimed
		clock.play_clock_enabled = match_mode.kind != MatchMode.Kind.PRACTICE
	add_child(clock)

	state_machine = MatchStateMachine.new()
	state_machine.name = "StateMachine"
	state_machine.events = events
	state_machine.clock = clock
	if match_mode != null:
		state_machine.never_end_game = match_mode.untimed
	add_child(state_machine)

	rules = MatchRules.new()
	rules.name = "Rules"
	rules.events = events
	rules.rules = setup.rules
	rules.arena = setup.arena
	if match_mode != null:
		rules.infinite_downs = match_mode.infinite_downs
		if match_mode.kind == MatchMode.Kind.PRACTICE:
			_practice_spot_yd = match_mode.practice_default_spot_yd \
					if match_mode.practice_default_spot_yd > 0.0 else setup.rules.drive_start_yd
			rules.first_offense = human_team if human_team >= 0 else 0
			rules.fixed_spot_yd = _practice_spot_yd
		elif match_mode.kind == MatchMode.Kind.MINI_GAME and match_mode.mini_game != null:
			var mg := match_mode.mini_game
			var human := human_team if human_team >= 0 else 0
			rules.first_offense = human if mg.human_on_offense else (1 - human)
			rules.fixed_spot_yd = mg.start_spot_yd
			mini_game_session = MiniGameSession.new(mg)
	add_child(rules)
	state_machine.rules = rules
	if auto_run and (match_mode == null or match_mode.kind == MatchMode.Kind.STANDARD):
		rules.apply_settings(get_node_or_null(^"/root/GameSettings"))
	# A caught forward pass counts toward a pass try.
	ball.caught.connect(func(_catcher: BallCatcher) -> void: rules.report_forward_pass_completed())
	# Catch in stride (#232): the wall catch signal comes just before `caught`.
	ball.wall_caught.connect(func(c: BallCatcher) -> void: _wall_catcher = c)
	ball.caught.connect(_on_pass_caught)
	ball.fumbled_out_of_bounds.connect(func(_spot_pos: Vector3, _team: int) -> void:
		_fumbled_out_of_bounds = true)

	tackle = Tackle.new()
	tackle.name = "Tackle"
	tackle.events = events
	tackle.rng.seed = seed_value * 31 + 7
	tackle.fumble_rng.seed = seed_value * 17 + 3
	# The fumble launch's scatter (issue #680): each seeded match scatters
	# differently but repeatably.
	tackle.fumble_scatter_rng.seed = seed_value * 13 + 11
	tackle.fumble_scale = weather.preset.fumble_scale
	tackle.arena = setup.arena
	tackle.manual_grab_step = not auto_run
	# A tackle or a strip that knocks the ball loose (issue #120).
	tackle.forced_fumble.connect(func(_carrier: Node3D, _tackler: Node3D, velocity: Vector3) -> void:
		ball.fumble(velocity))
	tackle.knockout_drop.connect(func(_carrier: Node3D, _tackler: Node3D) -> void:
		_incomplete = true
		if ball != null:
			ball.knockout_drop())
	tackle.carrier_down.connect(func(carrier: Node3D, outcome: int) -> void:
		if outcome == Tackle.Outcome.BIG_HIT:
			_mark_drive_play(DriveLog.FLAG_BIG_HIT)
		if _carrier_scored():
			_scored_in_live = true
		_down_carrier = carrier
		_down_spot = carrier.global_position
		_has_down_spot = true)
	add_child(tackle)

	# Blockers hold defenders up (issue #231).
	blocking = Blocking.new()
	blocking.name = "Blocking"
	blocking.seed_rng(seed_value * 13 + 5)
	blocking.events = events
	add_child(blocking)
	blocking.set_physics_process(auto_run)
	tackle.blocking = blocking
	blocking.tackle = tackle

	# Bodies shove each other apart instead of walking through (Haymaker).
	body_spacing = BodySpacing.new()
	body_spacing.name = "BodySpacing"
	body_spacing.events = events
	body_spacing.blocking = blocking
	body_spacing.tackle = tackle
	add_child(body_spacing)
	body_spacing.set_physics_process(auto_run)

	# After the whistle, defenders close by dive on the pile (Haymaker).
	dogpile = Dogpile.new()
	dogpile.name = "Dogpile"
	dogpile.events = events
	dogpile.rng.seed = seed_value * 19 + 5
	add_child(dogpile)
	dogpile.set_physics_process(auto_run)

	# Bodies squash and stretch on a hit and a burst flies off it (Haymaker). Looks only.
	contact_pop = ContactPop.new()
	contact_pop.name = "ContactPop"
	add_child(contact_pop)
	contact_pop.bind(tackle, blocking)

	# One place decides what is a sack (#226); everything below listens to it.
	sack_detector = SackDetector.new()
	sack_detector.name = "SackDetector"
	sack_detector.events = events
	sack_detector.play_is_pass = func() -> bool:
		return offense_play != null and offense_play.category != Play.Category.RUN
	add_child(sack_detector)
	sack_detector.bind(ball, tackle, setup.arena)

	pass_wiring = IncomingPassWiring.new()
	pass_wiring.name = "IncomingPassWiring"
	pass_wiring.events = events
	pass_wiring.ball = ball
	add_child(pass_wiring)

	yeet_meter = MatchYeetMeter.new()
	yeet_meter.name = "YeetMeter"
	yeet_meter.events = events
	yeet_meter.human_team = human_team
	yeet_meter.human_slot = human_slot
	add_child(yeet_meter)
	yeet_meter.bind_ball(ball)
	blocking.yeet = yeet_meter.meter
	yeet_meter.bind_tackle(tackle)
	yeet_meter.bind_sacks(sack_detector)
	sack_detector.sacked.connect(_on_momentum_sacked)
	tackle.carrier_down.connect(_on_momentum_carrier_down)

	# Sound effects (#131) and announcer callouts (#167): listen only, never
	# change play. Tests leave them out.
	if with_hud:
		var sfx := MatchSfx.new()
		sfx.name = "MatchSfx"
		sfx.events = events
		sfx.clock = clock
		add_child(sfx)
		sfx.bind_ball(ball)
		sfx.bind_tackle(tackle)
		sfx.bind_blocking(blocking)
		_match_sfx = sfx
		var announcer := MatchAnnouncer.new()
		announcer.name = "MatchAnnouncer"
		announcer.events = events
		add_child(announcer)
		announcer.bind_ball(ball)
		announcer.bind_tackle(tackle)
		announcer.bind_sacks(sack_detector)
		var music := PlaylistPlayer.new()
		music.name = "MatchMusic"
		music.playlist = MATCH_PLAYLIST
		add_child(music)
		_match_music = music
		var crowd := MatchCrowd.new()
		crowd.name = "MatchCrowd"
		crowd.events = events
		crowd.human_team = human_team
		add_child(crowd)
		crowd.bind_ball(ball)
		crowd.bind_tackle(tackle)
		crowd.bind_sacks(sack_detector)
		_match_crowd = crowd

	var kits := setup.uniforms()
	rosters.clear()
	team_ai.clear()
	for team in TEAM_COUNT:
		var roster: Array[PlayerController] = []
		for i in setup.team_config.players_on_field:
			var body := PLAYER_SCENE.instantiate() as PlayerController
			body.name = "Team%dPlayer%d" % [team, i + 1]
			body.jersey_slot_number = i + 1
			body.roster_index = i
			body.events = events
			body.tackle = tackle
			# Every body knows the ball, CPU or human: carrier moves and the QB's
			# pocket need it (#732).
			body.ball = ball
			body.human_controlled = false
			if team == human_team:
				body.gameplay_input = _gameplay_input
			var catcher := BallCatcher.new()
			catcher.team = team
			body.add_child(catcher)
			# Wet turf (#378): the weathered tuning is the base, so rating refreshes keep it.
			if setup.weather != null:
				body.tuning = weather.adjusted_movement_tuning(body.tuning)
			add_child(body)
			_paint(body, kits[team] if team < kits.size() else null)
			ControlRing.attach(body)
			roster.append(body)
		rosters.append(roster)

		var od := AIOffenseDriver.new()
		od.name = "Team%dOffenseAI" % team
		od.events = events
		add_child(od)
		offense_drivers.append(od)
		var dd := AIDefenseDriver.new()
		dd.name = "Team%dDefenseAI" % team
		dd.events = events
		add_child(dd)
		defense_drivers.append(dd)
		team_ai.append(_tunings_for(team))
		coaches.append(CoachAI.new(team_ai[team].coach))
		# The CPU team's difficulty rating bonus; never the human's (#179).
		_apply_ratings(team, _rating_points_for(team))

	yeet_meter.bind_rosters(rosters)
	blocking.bind(ball, rosters, offense_drivers)
	body_spacing.bind(ball, rosters)
	dogpile.bind(tackle, rosters)
	# Records every live play for Instant Replay (#261); it only reads transforms.
	replay_recorder = ReplayRecorder.new()
	replay_recorder.bind(ball, rosters)
	if _match_sfx != null:
		# The players exist only now: their moves get sounds too (#247).
		for roster: Array in rosters:
			for body: PlayerController in roster:
				_match_sfx.bind_player(body)
	stats_feed = MatchStatsFeed.new()
	stats_feed.name = "StatsFeed"
	stats_feed.events = events
	add_child(stats_feed)
	stats_feed.bind(ball, tackle, rosters, setup.arena, sack_detector)

	# The debug overlay (#197) reads these refs only and draws nothing until
	# F4, so matches without a playtester pressing it run as before.
	debug_visualizer = DebugVisualizer.new()
	debug_visualizer.name = "DebugVisualizer"
	debug_visualizer.bind(ball, tackle, rosters)
	add_child(debug_visualizer)

	# The telemetry panel (#493) is the same deal: it builds nothing until F3,
	# so matches without a playtester pressing it run as before. The body
	# comes through a callable because HumanControl may not exist yet at this
	# point in setup, and the body it plays changes on a turnover.
	debug_telemetry = DebugTelemetryOverlay.new()
	debug_telemetry.name = "DebugTelemetry"
	debug_telemetry.bind(_debug_telemetry_body, ball, tackle, yeet_meter.meter)
	add_child(debug_telemetry)

	_los_marker = Marker3D.new()
	_los_marker.name = "LineOfScrimmage"
	add_child(_los_marker)
	camera = CAMERA_SCENE.instantiate() as MatchCamera
	camera.name = "Camera"
	camera.setup(ball, setup.arena, 1, _los_marker)
	camera.tackle = tackle
	add_child(camera)
	camera.current = true
	camera.set_physics_process(auto_run)
	if auto_run:
		# Bodies move in their own _physics_process, after this node's: clamp the
		# line of scrimmage again once they have, so nobody is drawn across it.
		var late := LatePhysicsHook.new()
		late.name = "LateLosClamp"
		late.callback = _clamp_to_los
		add_child(late)
	# Stick up is away from the camera, whichever way the offense is facing.
	for roster: Array in rosters:
		for body: PlayerController in roster:
			body.input_camera = camera

	if with_hud:
		hud = HUD_SCENE.instantiate() as Hud
		hud.setup(events, clock, ball, camera, setup.arena, rules, [setup.home_team, setup.visitor_team])
		hud.set_style_team(maxi(human_team, 0))
		hud.set_tackle(tackle)
		hud.set_press_drivers(defense_drivers)
		hud.get_offscreen_arrow().target_provider = _debug_telemetry_body
		add_child(hud)
		momentum_changed.connect(hud.get_momentum_meter().set_momentum)
		_route_preview = RoutePreview.new()
		_route_preview.name = "RoutePreview"
		add_child(_route_preview)
		if auto_run:
			var banner_layer := CanvasLayer.new()
			banner_layer.name = "BigPlayBannerLayer"
			add_child(banner_layer)
			var banner := BigPlayBanner.new()
			banner.name = "BigPlayBanner"
			banner_layer.add_child(banner)
			# The hit flash (#785) sits under the banner, so the banner stays readable.
			var flash := ColorRect.new()
			flash.name = "HitFlash"
			flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			flash.visible = false
			banner_layer.add_child(flash)
			banner_layer.move_child(flash, 0)
			# The Yeet mode tint (#789) sits under the flash.
			var tint := ColorRect.new()
			tint.name = "YeetTint"
			tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tint.visible = false
			banner_layer.add_child(tint)
			banner_layer.move_child(tint, 0)
			juice = MatchJuice.new()
			juice.name = "MatchJuice"
			juice.events = events
			juice.camera = camera
			juice.banner = banner
			juice.flash = flash
			juice.tint = tint
			add_child(juice)
			juice.bind_ball(ball)
			juice.bind_tackle(tackle)
			juice.bind_sacks(sack_detector)
			# Wall hotspot hits (#516): the HOTSPOT banner on the hit, the bigger
			# HOTSPOT <MOVE>! banner when the combo move lands.
			juice.bind_rosters(rosters)
			juice.bind_yeet_meter(yeet_meter)
		landing_ring = PassLandingRing.new()
		landing_ring.name = "PassLandingRing"
		for kit: UniformColors in kits:
			landing_ring.team_colors.append(PassLandingRing.ring_color(kit))
		add_child(landing_ring)
		landing_ring.bind_ball(ball)
		flight_fx = BallFlightFx.new()
		flight_fx.name = "BallFlightFx"
		add_child(flight_fx)
		flight_fx.bind_ball(ball)
		world_popups = WorldPopupFeed.new()
		world_popups.name = "WorldPopupFeed"
		add_child(world_popups)
		world_popups.bind(tackle, ball, sack_detector)
		# Big on-screen style callouts on the HUD instead of the small 3D popups (#790).
		world_popups.screen_callouts = hud.get_style_callouts()
		# The callouts already shout sacks, big hits, picks, wall catches and hotspots:
		# the big centre banner skips those so one moment gets one word (Haymaker).
		if juice != null and world_popups.screen_callouts != null:
			juice.callouts_on_screen = true
		# Wall hotspot hits (#516): the popup burst over the runner.
		world_popups.bind_rosters(rosters)
		if human_team >= 0:
			var layer := CanvasLayer.new()
			layer.name = "PlayPickerLayer"
			add_child(layer)
			picker = PICKER_SCENE.instantiate() as PlayPicker
			picker.events = events
			picker.rng.seed = seed_value * 31 + 7
			layer.add_child(picker)
			picker.play_selected.connect(_on_play_selected)
			picker.play_focused.connect(_on_play_focused)
			picker.replay_requested.connect(_on_picker_replay)
			audible_strip = AudibleStrip.new()
			audible_strip.name = "AudibleStrip"
			audible_strip.callout_s = pre_snap_tuning.callout_s
			layer.add_child(audible_strip)
			audible_strip.audible_chosen.connect(_on_audible_chosen)
		var end_layer := CanvasLayer.new()
		end_layer.name = "EndOfGameLayer"
		end_layer.layer = 2
		add_child(end_layer)
		end_screen = END_SCREEN_SCENE.instantiate() as EndOfGameScreen
		end_layer.add_child(end_screen)
		end_screen.rematch_requested.connect(rematch)
		end_screen.set_rematch_allowed(allow_rematch)
		end_screen.human_team = human_team
		end_screen.quit_requested.connect(return_to_main_menu)
		var pause_layer := CanvasLayer.new()
		pause_layer.name = "PauseLayer"
		pause_layer.layer = 3
		pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(pause_layer)
		pause_menu = PAUSE_SCENE.instantiate() as PauseMenu
		pause_layer.add_child(pause_menu)
		pause_menu.toggle_requested.connect(toggle_pause)
		pause_menu.resume_requested.connect(resume_game)
		pause_menu.timeout_requested.connect(_on_pause_timeout)
		pause_menu.restart_requested.connect(rematch, CONNECT_DEFERRED)
		pause_menu.quit_requested.connect(return_to_main_menu)
		pause_menu.settings_requested.connect(_on_pause_settings)
		options_menu = OPTIONS_SCENE.instantiate() as OptionsMenu
		pause_layer.add_child(options_menu)
		options_menu.closed.connect(_on_options_closed)
		# Last child of the layer, so it hears input before the pause menu does.
		photo_mode = PhotoMode.new()
		photo_mode.name = "PhotoMode"
		pause_layer.add_child(photo_mode)
		photo_mode.exited.connect(_on_photo_mode_exited)
		pause_menu.photo_mode_requested.connect(_on_pause_photo_mode)
		instant_replay = InstantReplay.new()
		instant_replay.name = "InstantReplay"
		pause_layer.add_child(instant_replay)
		instant_replay.exited.connect(_on_replay_exited)
		pause_menu.replay_requested.connect(_on_pause_replay)
		if is_practice_mode():
			var mode_layer := CanvasLayer.new()
			mode_layer.name = "PracticeHudLayer"
			mode_layer.layer = 1
			add_child(mode_layer)
			practice_hud = PracticeHud.new()
			practice_hud.name = "PracticeHud"
			practice_hud.events = events
			practice_hud.spot_step_yd = _practice_spot_step_yd()
			mode_layer.add_child(practice_hud)
			practice_hud.reset_play_requested.connect(practice_reset_play)
			practice_hud.nudge_spot_requested.connect(practice_nudge_spot)
			practice_hud.swap_sides_requested.connect(practice_swap_sides)
			_sync_practice_hud()
		elif is_mini_game_mode() and mini_game_session != null:
			var mode_layer := CanvasLayer.new()
			mode_layer.name = "MiniGameHudLayer"
			mode_layer.layer = 2
			add_child(mode_layer)
			mini_game_hud = MiniGameHud.new()
			mini_game_hud.name = "MiniGameHud"
			mode_layer.add_child(mini_game_hud)
			mini_game_hud.bind(mini_game_session)
			mini_game_hud.play_again_requested.connect(rematch)
			mini_game_hud.quit_requested.connect(return_to_main_menu)

	if human_team >= 0:
		human_control = HumanControl.new(human_team, setup.human_switch_margin_m)
		human_control.switch_lock_m = setup.human_switch_lock_m

	if not auto_run:
		for n: Node in [ball, clock] + offense_drivers + defense_drivers:
			n.set_physics_process(false)
			n.set_process(false)
		for roster: Array in rosters:
			for body: PlayerController in roster:
				body.set_physics_process(false)

	_connected_bus = bus
	bus.match_phase_changed.connect(_on_phase_changed)
	bus.match_play_resolved.connect(_on_drive_play_resolved)
	bus.match_scored.connect(_on_drive_score)
	ball.intercepted.connect(func(_c: BallCatcher) -> void: _mark_drive_play(DriveLog.FLAG_INTERCEPTION))
	ball.fumbled.connect(_mark_drive_play.bind(DriveLog.FLAG_FUMBLE))
	ball.wall_caught.connect(func(_c: BallCatcher) -> void: _mark_drive_play(DriveLog.FLAG_WALL_CATCH))
	sack_detector.sacked.connect(func(_a: Node3D, _b: Node3D, _loss: float) -> void: _mark_drive_play(DriveLog.FLAG_SACK))
	ball.incomplete.connect(func() -> void: _incomplete = true)
	if mini_game_session != null:
		ball.wall_caught.connect(func(_c: BallCatcher) -> void: _mini_game_wall_catch = true)
		ball.caught.connect(_on_mini_game_caught)
		tackle.carrier_down.connect(_on_mini_game_carrier_down)
		tackle.forced_fumble.connect(func(_c: Node3D, _t: Node3D, _v: Vector3) -> void:
			if mini_game_session != null:
				mini_game_session.record_fumble())
		sack_detector.sacked.connect(func(_p: Node3D, _t: Node3D, _l: float) -> void:
			if mini_game_session != null:
				mini_game_session.record_sack())
		bus.match_scored.connect(_on_mini_game_scored)
		bus.match_play_resolved.connect(_on_mini_game_play_resolved)


## The body the telemetry panel samples: the one body HumanControl is playing
## right now (it changes on a turnover), or none in a CPU-vs-CPU match.
func _debug_telemetry_body() -> PlayerController:
	return human_control.current if human_control != null else null


## Dresses the character model in the team's uniform (issues #124, #196): the
## body colours, helmet, jersey and cleats.
func _paint(body: PlayerController, colors: UniformColors) -> void:
	if colors != null:
		Gear.dress(body, colors, body.jersey_number())


# --- Match flow ---

## Everyone on the field takes their pre-snap stance in PRE_SNAP and breaks out of it
## on the snap (#525). Each body's role was set when the formation lined up.
func _set_pre_snap_stances(on: bool) -> void:
	for bodies: Dictionary in [_off_bodies, _def_bodies]:
		for role: StringName in bodies:
			var visual := (bodies[role] as PlayerController).get_node_or_null("Visual") as PlayerVisual
			if visual != null:
				visual.set_pre_snap(on, role)


func _on_phase_changed(phase: int, _previous: int, is_try: bool) -> void:
	if phase == Phase.WHISTLE:
		_drive_live_seconds = _phase_time
	_phase = phase
	_set_pre_snap_stances(phase == Phase.PRE_SNAP)
	if phase != Phase.PRE_SNAP:
		# The play clock can snap mid-shift: put everyone on the spot first.
		_finish_pre_snap_shifts()
	if replay_recorder != null:
		replay_recorder.on_phase(phase)
	_gameplay_input.clear()
	if human_team >= 0:
		_gameplay_input.sample(human_slot, GAMEPLAY_BUTTONS)
	_is_try = is_try
	_phase_time = 0.0
	if audible_strip != null:
		if phase == Phase.PRE_SNAP and human_team >= 0:
			audible_strip.set_hint(_pre_snap_hint())
		else:
			# The snap (the button or the play clock), a pause-menu restart or the
			# end of the game: the strip never stays open past PRE_SNAP.
			audible_strip.close()
			audible_strip.set_hint("")
	match phase:
		Phase.PLAY_CALL:
			_calls_pending = true
			_update_comeback()
			_update_catch_up()
			human_flipped = false
			human_audibled = false
		Phase.PRE_SNAP:
			_clear_post_play()
		Phase.LIVE:
			plays_run += 1
			_incomplete = false
			_fumbled_out_of_bounds = false
			_whistled_in_flight = false
			_has_down_spot = false
			_down_carrier = null
			_spot_captured = false
			_scored_in_live = false
			_clear_post_play()
			if not is_try:
				_begin_drive_play()
		Phase.WHISTLE:
			if _carrier_scored():
				_scored_in_live = true
			_spot_pending = true
			_capture_spot()
			_spot_captured = true
		Phase.QUARTER_END:
			_clear_post_play()
			# A tie at the end of regulation enters overtime via QUARTER_END.
			if rules.is_untimed():
				drive_log.finish_drive(DriveLog.Result.GAME_END, clock.get_game_clock_sec())
		Phase.HALF_END:
			_clear_post_play()
			drive_log.finish_drive(DriveLog.Result.END_OF_HALF, clock.get_game_clock_sec())
		Phase.GAME_END:
			_clear_post_play()
			drive_log.finish_drive(DriveLog.Result.GAME_END, clock.get_game_clock_sec())
			for d in offense_drivers:
				d.deactivate()
			for d in defense_drivers:
				d.deactivate()
			if picker != null:
				picker.close()
			if finished_handler.is_valid():
				finished_handler.call(rules.get_score(0), rules.get_score(1), stats_feed.stats)
			if mini_game_hud != null and mini_game_session != null:
				mini_game_hud.show_summary(mini_game_session.summary())
			elif end_screen != null:
				if _match_music != null and is_instance_valid(_match_music):
					_match_music.fade_out(1.0)
				end_screen.show_result(rules.get_score(0), rules.get_score(1), "", "",
						stats_feed.stats, drive_log.drives_snapshot())
			finished.emit(rules.get_score(0), rules.get_score(1))


func _tick(delta: float) -> void:
	if replay_recorder != null:
		replay_recorder.capture(delta)
	stats_feed.poll()
	sack_detector.poll()
	_phase_time += delta
	human_tackle.advance(delta)
	var pre_snap_edges := _read_pre_snap_edges()
	if audible_strip != null:
		audible_strip.tick(delta if not auto_run else 0.0)
	if _phase == Phase.PRE_SNAP:
		_human_pre_snap_input(pre_snap_edges[0], pre_snap_edges[1])
		_step_pre_snap_shifts(delta)
	_clamp_to_los()
	_update_human_control()
	_sync_route_preview()
	if mini_game_session != null and not mini_game_session.is_finished:
		if mini_game_session.advance(delta, _phase == Phase.LIVE):
			_whistled_in_flight = ball.state == Ball.State.IN_FLIGHT
			state_machine.reset_to_phase(Phase.GAME_END)
			return
	match _phase:
		Phase.PLAY_CALL:
			if _celebration_left_s > 0.0:
				_celebration_left_s -= delta
			elif _calls_pending:
				_calls_pending = false
				_call_plays()
		Phase.PRE_SNAP:
			if is_audible_open() or is_pre_snap_shifting():
				_gameplay_input.clear()
			if _phase_time < setup.pre_snap_s or is_pre_snap_shifting():
				pass
			elif human_team >= 0 and human_team == offense_team:
				# A human offense snaps with the snap button; if the play clock
				# runs out, MatchClock snaps it (no penalty). Not while the
				# audible strip is up: its confirm is often the snap button.
				if _gameplay_input.action == &"snap":
					state_machine.snap_ball()
			else:
				state_machine.snap_ball()
		Phase.LIVE:
			if _carrier_scored() or _phase_time >= setup.max_play_s:
				# The Ball drops a flying pass as soon as the match leaves LIVE,
				# so note it before the whistle.
				_whistled_in_flight = ball.state == Ball.State.IN_FLIGHT
				_bus().match_play_ended.emit()
		Phase.WHISTLE:
			if _spot_pending:
				_spot_pending = false
				if not _spot_captured:
					_capture_spot()
					_spot_captured = true
				_start_post_play_hold()
			if _post_play_hold_left_s > 0.0:
				_post_play_hold_left_s -= delta
			else:
				_spot()
		Phase.QUARTER_END, Phase.HALF_END:
			if _phase_time >= setup.period_break_s:
				state_machine.continue_match()


## Both teams call, the teams line up and the drivers get the play. The human's
## call comes from the Play Picker (when there is one): this waits for it.
func _call_plays() -> void:
	offense_team = rules.get_offense()
	_update_first_down_marker()
	var human_calls := human_team >= 0 and picker != null
	if not human_calls:
		_finish_calls(null, -1)
		return
	var human_offense := human_team == offense_team
	# On a try the rules' spot is the run try spot until a try is chosen.
	var sit := _situation(offense_team, rules.get_spot_yd(), not human_offense)
	_human_calling = true
	var book: Array[Play] = setup.offense_playbook if human_offense else setup.defense_playbook
	# Wide, high shot of both formations, left of the picker (GDD 11, issue #114).
	los_field_yd = to_field_yd(rules.get_spot_yd(), offense_team)
	_los_marker.global_position = LiveBallPort.yd_to_world(Vector2(0.0, los_field_yd), setup.arena)
	_update_scrimmage_marker()
	_preview_formations(null)
	camera.setup(ball, setup.arena, attack_dir_of(offense_team), _los_marker)
	camera.set_play_call_shot(true)
	var has_replay := replay_recorder != null and replay_recorder.has_clip() and instant_replay != null
	picker.open(book, sit, _is_try and human_offense, has_replay)


## The play highlighted in the picker: show its formation on the field.
func _on_play_focused(play: Play, _flipped: bool) -> void:
	if _human_calling and _phase == Phase.PLAY_CALL:
		_preview_formations(play)


## Lines both teams up at the line of scrimmage while the human is choosing: the
## human's side in the highlighted play's formation, the other side in the first
## play of its playbook (a placeholder: the real call is made after the pick and
## is not shown, so the preview gives nothing away).
func _preview_formations(human_play: Play) -> void:
	var defense_team := 1 - offense_team
	var off_play: Play = setup.offense_playbook[0] if not setup.offense_playbook.is_empty() else null
	var def_play: Play = setup.defense_playbook[0] if not setup.defense_playbook.is_empty() else null
	if human_play != null:
		if human_team == offense_team:
			off_play = human_play
		else:
			def_play = human_play
	if off_play != null and off_play.formation != null:
		_line_up(offense_team, off_play, attack_dir_of(offense_team))
	if def_play != null and def_play.formation != null:
		_line_up(defense_team, def_play, -attack_dir_of(offense_team))


## The human picked (or the play clock picked for him).
func _on_play_selected(play: Play, _flipped: bool, try_choice: int) -> void:
	if not _human_calling or _phase != Phase.PLAY_CALL:
		return
	_human_calling = false
	# The picker opens itself on PLAY_CALL when it has a playbook: leave it empty.
	picker.playbook = []
	_finish_calls(play, try_choice)


## human_play: the human's pick (null: the Coach AI picks for him too).
## try_choice: a CoachAI.TryChoice for a human offense's try, else -1.
func _finish_calls(human_play: Play, try_choice: int) -> void:
	var defense_team := 1 - offense_team
	var off_coach: CoachAI = coaches[offense_team]
	var def_coach: CoachAI = coaches[defense_team]
	var human_offense := human_play != null and human_team == offense_team
	var human_defense := human_play != null and human_team == defense_team
	if _is_try:
		# The try is chosen from the run try spot, where the rules put the ball
		# until a try is chosen: the human's pick, else the coach's. Run tries
		# disable the forward pass.
		var choice: int = try_choice
		if not human_offense or choice < 0:
			choice = off_coach.pick_try_type(_situation(offense_team, rules.get_spot_yd()), _rng)
		rules.choose_try(MatchRules.TryKind.PASS if choice == CoachAI.TryChoice.PASS else MatchRules.TryKind.RUN)
	var run_try := _is_try and rules.get_try_kind() == MatchRules.TryKind.RUN
	var los_team_yd := rules.get_spot_yd()
	offense_situation = _situation(offense_team, los_team_yd)
	offense_situation.run_try = run_try
	offense_play = human_play if human_offense \
			else off_coach.pick_play(setup.offense_playbook, offense_situation, _rng)
	_sync_forward_pass_rule()
	defense_play = human_play if human_defense \
			else def_coach.pick_play(setup.defense_playbook, _situation(offense_team, los_team_yd, true), _rng)
	def_coach.record_opponent_call(offense_play)
	off_coach.record_opponent_call(defense_play)
	los_field_yd = to_field_yd(los_team_yd, offense_team)
	var dir := attack_dir_of(offense_team)

	_off_bodies = _line_up(offense_team, offense_play, dir)
	_def_bodies = _line_up(defense_team, defense_play, -dir)
	offense_drivers[defense_team].deactivate(ball, defense_team)
	defense_drivers[offense_team].deactivate()
	_setup_drivers()
	_los_marker.global_position = LiveBallPort.yd_to_world(Vector2(0.0, los_field_yd), setup.arena)
	_update_scrimmage_marker()
	camera.set_play_call_shot(false)
	camera.setup(ball, setup.arena, dir, _los_marker)
	state_machine.lock_play_calls()


## Forward passing is off on a run try and on every run play (#230): the ball
## cannot be thrown, and the receiver icons stay hidden. Call it whenever
## offense_play changes (the call, an audible, a flip).
func _sync_forward_pass_rule() -> void:
	var run_try := _is_try and rules.get_try_kind() == MatchRules.TryKind.RUN
	ball.forward_passes_disabled = run_try \
			or (offense_play != null and offense_play.category == Play.Category.RUN)


## A pass was caught (#232): a clean catch on the move keeps the receiver's
## momentum, a contested, cross-body or wall-leap catch slows him.
func _on_pass_caught(catcher: BallCatcher) -> void:
	var was_wall := catcher == _wall_catcher
	_wall_catcher = null
	var body := catcher.get_parent() as PlayerController
	if body == null:
		return
	var t := body.catch_stride_tuning
	var others := get_tree().get_nodes_in_group(BallCatcher.GROUP)
	var contested := CatchStride.is_contested(catcher, others, t)
	body.on_catch(CatchStride.is_in_stride(Vector3(body.velocity.x, 0.0, body.velocity.z),
		ball.arrival_velocity(), contested, was_wall, t), true)


## Gives both active drivers the plays now called and the bodies lined up.
func _setup_drivers() -> void:
	var defense_team := 1 - offense_team
	var dir := attack_dir_of(offense_team)
	var od := offense_drivers[offense_team]
	var dd := defense_drivers[defense_team]
	var seed_now := seed_value * 1000 + plays_run
	od.setup(offense_play, setup.arena, team_ai[offense_team].offense, ball, _off_bodies, offense_team,
			los_field_yd, dir, 0.0, seed_now)
	od.must_complete = _is_try or rules.get_down() >= setup.rules.downs_per_series
	od.defense_tuning = team_ai[defense_team].defense
	od.tackle = tackle
	dd.setup(defense_play, setup.arena, team_ai[defense_team].defense, ball, _def_bodies, _off_bodies,
			offense_play, defense_team, los_field_yd, dir, tackle, 0.0, seed_now + 1, od)


# --- Pre-snap: flip, audibles, line of scrimmage (#165) ---

## The play the human's team has called now (offense or defense), or null.
func human_play() -> Play:
	if human_team < 0:
		return null
	return offense_play if human_team == offense_team else defense_play


func is_audible_open() -> bool:
	return audible_strip != null and audible_strip.is_open()


## True while the human may flip or audible: his team is lined up, the game is
## not paused, and a play has been called.
func can_change_play() -> bool:
	return human_team >= 0 and _phase == Phase.PRE_SNAP and not _game_paused and human_play() != null


## Mirrors the human's called play (Play.flipped()) and re-lines his team up.
## Flipping again puts it back. Returns false when not allowed now.
func flip_human_play() -> bool:
	if not can_change_play() or is_audible_open():
		return false
	human_flipped = not human_flipped
	_swap_human_play(human_play().flipped(), true)
	_callout(&"HUD_FLIP_CALLOUT_FMT", human_play())
	return true


## The plays the audible strip offers the human now.
func audible_choices() -> Array[Play]:
	if human_team < 0:
		return []
	var human_offense := human_team == offense_team
	var book: Array[Play] = setup.offense_playbook if human_offense else setup.defense_playbook
	var presets: Array[Play] = pre_snap_tuning.offense_audibles if human_offense \
			else pre_snap_tuning.defense_audibles
	var try_choice := PreSnapAudibles.NO_TRY
	if _is_try and human_offense:
		try_choice = CoachAI.TryChoice.RUN if ball.forward_passes_disabled else CoachAI.TryChoice.PASS
	return PreSnapAudibles.choose(book, presets, human_play(), pre_snap_tuning.audible_count, try_choice)


## Opens the audible strip. Returns false when not allowed or nothing to offer.
func open_audibles() -> bool:
	if audible_strip == null or not can_change_play() or is_audible_open():
		return false
	return audible_strip.open(audible_choices())


## Switches the human's call to play (an audible) and re-lines his team up.
## The new play starts unflipped.
func audible_to(play: Play) -> bool:
	if play == null or not can_change_play():
		return false
	var human_offense := human_team == offense_team
	if play.is_offense() != human_offense:
		return false
	human_flipped = false
	human_audibled = true
	_swap_human_play(play)
	_callout(&"HUD_AUDIBLE_CALLOUT_FMT", play)
	return true


func _on_audible_chosen(play: Play) -> void:
	# The strip's confirm is often the snap button: a press that picked the
	# audible must not snap the ball too.
	_gameplay_input.clear()
	_gameplay_input.sample(human_slot, GAMEPLAY_BUTTONS)
	audible_to(play)


## The human's flip and audible buttons, one step each. Ignored while the
## audible strip is up, except audible again, which closes it.
func _human_pre_snap_input(flip_edge: bool, audible_edge: bool) -> void:
	if not can_change_play():
		return
	if is_audible_open():
		if audible_edge:
			audible_strip.cancel()
		return
	if flip_edge:
		flip_human_play()
	elif audible_edge:
		open_audibles()


## [flip_play went down this step, audible went down this step] for the
## human's slot. Watched every step, like the snap, so a held button does not
## repeat and a press carried over a pause does nothing.
func _read_pre_snap_edges() -> Array[bool]:
	var flip_action := InputService.action_name(human_slot, &"flip_play")
	var audible_action := InputService.action_name(human_slot, &"audible")
	var flip_down := human_team >= 0 and InputMap.has_action(flip_action) and Input.is_action_pressed(flip_action)
	var audible_down := human_team >= 0 and InputMap.has_action(audible_action) \
			and Input.is_action_pressed(audible_action)
	var out: Array[bool] = [flip_down and not _flip_was_down, audible_down and not _audible_was_down]
	_flip_was_down = flip_down
	_audible_was_down = audible_down
	return out


func is_pre_snap_shifting() -> bool:
	return not _pre_snap_shifts.is_empty()


## Puts play in place of the human's call, lines his team up on it and
## re-prepares both drivers (the defense reads the offense's play too).
func _swap_human_play(play: Play, animate_shift := false) -> void:
	var dir := attack_dir_of(offense_team)
	if human_team == offense_team:
		offense_play = play
		_sync_forward_pass_rule()
		_off_bodies = _line_up(offense_team, offense_play, dir, animate_shift)
	else:
		defense_play = play
		_def_bodies = _line_up(1 - offense_team, defense_play, -dir, animate_shift)
	_setup_drivers()
	offense_drivers[offense_team].prepare()
	defense_drivers[1 - offense_team].prepare()


## Snaps every body still shifting onto its target and facing.
func _finish_pre_snap_shifts() -> void:
	for body: PlayerController in _pre_snap_shifts.keys():
		if is_instance_valid(body):
			_settle_shift_body(body, _pre_snap_shifts[body], _pre_snap_dirs.get(body, 1))
	_pre_snap_shifts.clear()
	_pre_snap_dirs.clear()


func _settle_shift_body(body: PlayerController, target: Vector3, dir: int) -> void:
	body.global_position = target
	body.reset_physics_interpolation()
	body.velocity = Vector3.ZERO
	if body.movement != null:
		body.movement.velocity = Vector3.ZERO
	body.rotation.y = 0.0 if dir == 1 else PI


func _step_pre_snap_shifts(delta: float) -> void:
	if _pre_snap_shifts.is_empty() or delta <= 0.0:
		return
	var done: Array[PlayerController] = []
	for body: PlayerController in _pre_snap_shifts:
		if not is_instance_valid(body):
			done.append(body)
			continue
		var target: Vector3 = _pre_snap_shifts[body]
		var diff := Vector3(target.x - body.global_position.x, 0.0, target.z - body.global_position.z)
		var dist := diff.length()
		var speed: float = body.movement.tuning.top_speed_mps \
				if body.movement != null and body.movement.tuning != null else 6.5
		var step_dist: float = speed * delta
		if dist <= 0.15 or dist <= step_dist:
			_settle_shift_body(body, target, _pre_snap_dirs.get(body, 1))
			done.append(body)
		else:
			var vel: Vector3 = (diff / dist) * speed
			body.global_position += vel * delta
			body.velocity = vel
			if body.movement != null:
				body.movement.velocity = vel
			body.rotation.y = atan2(vel.x, vel.z)
	for body in done:
		_pre_snap_shifts.erase(body)
		_pre_snap_dirs.erase(body)


## Before the snap (PLAY_CALL once lined up, and PRE_SNAP), keeps every defender
## at least pre_snap_tuning.los_gap_yd on his side of the line of scrimmage and
## every offensive player at most offense_los_gap_yd short of it, so nobody can
## cross the line (a human defender onto the QB, a human receiver past the ball).
## Only the downfield position changes; speed toward the line is dropped.
## Never clamps while `_calls_pending` is true (TD celebration): teams have not
## lined up for the next play yet and must stay at the play's end spot. It is
## already off in WHISTLE, so the post-play hold (#679) never clamps either.
func _clamp_to_los() -> void:
	if _phase != Phase.PRE_SNAP and (_phase != Phase.PLAY_CALL or _calls_pending):
		return
	var dir := attack_dir_of(offense_team)
	for body: PlayerController in rosters[1 - offense_team]:
		_clamp_body(body, dir, true)
	for body: PlayerController in rosters[offense_team]:
		_clamp_body(body, dir, false)


func _clamp_body(body: PlayerController, dir: int, is_defense: bool) -> void:
	if body.is_tackle_sliding():
		return
	var at := LiveBallPort.world_to_yd(body.global_position, setup.arena)
	var kept := PreSnapAudibles.clamp_to_defense_side(at, los_field_yd, dir, pre_snap_tuning.los_gap_yd) \
			if is_defense \
			else PreSnapAudibles.clamp_to_offense_side(at, los_field_yd, dir, pre_snap_tuning.offense_los_gap_yd)
	if kept == at:
		return
	var world := LiveBallPort.yd_to_world(kept, setup.arena)
	body.global_position = Vector3(world.x, body.global_position.y, world.z)
	# World +Z is downfield for a +1 offense. Drop the speed that pushes across
	# the line: toward the offense for a defender, toward the defense otherwise.
	var across := -dir if is_defense else dir
	if body.velocity.z * across > 0.0:
		body.velocity.z = 0.0
	if body.movement.velocity.z * across > 0.0:
		body.movement.velocity.z = 0.0


func _callout(key: StringName, play: Play) -> void:
	if audible_strip != null and play != null:
		audible_strip.show_callout(tr(key).format({"play": play.display_name}))


## "Y AUDIBLE   RB FLIP" with the buttons of the device in use.
func _pre_snap_hint() -> String:
	return tr(&"HUD_PRE_SNAP_HINT_FMT").format({
		"audible": _prompt(&"audible", "Y"), "flip": _prompt(&"flip_play", "RB")})


func _prompt(action: StringName, fallback: String) -> String:
	var service := get_node_or_null(^"/root/InputService")
	if service != null and service.has_method(&"get_prompt_label"):
		var label: String = service.get_prompt_label(action)
		if label != "":
			return label
	return fallback


## Sample the slot even when a handoff leaves no body under human control.
## Shared controller buttons keep their meaning in the current play context.
func _sample_gameplay_input(delta: float) -> void:
	if human_team < 0:
		return
	_gameplay_input.advance(delta)
	_gameplay_input.sample(human_slot, GAMEPLAY_BUTTONS)
	var window := PlayerController.DEFAULT_CARRIER_TUNING.input_buffer_s
	if _phase == Phase.PRE_SNAP and human_team == offense_team and not is_audible_open():
		if _gameplay_input.pressed(&"snap"):
			_gameplay_input.remember(&"snap", window)
	elif _phase == Phase.LIVE:
		# A forward pass belongs to the throwing team even without a holder.
		# Pitches can follow a takeaway, so keep their last holder's team.
		var input_team := ball.team if ball.state == Ball.State.IN_FLIGHT else ball.holding_team()
		if input_team < 0:
			input_team = offense_team
		var on_offense := input_team == human_team
		var actions := CARRIER_BUTTONS if on_offense else DEFENSIVE_ACTIONS
		if _gameplay_input.action != &"" and not _gameplay_input.action in actions:
			_gameplay_input.clear()
		for action in actions:
			if not _gameplay_input.pressed(action):
				continue
			if action in [&"juke_left", &"juke_right"]:
				if _gameplay_input.held(&"juke_left") and _gameplay_input.held(&"juke_right"):
					continue
			elif on_offense and ball.accepts_pass_input():
				continue
			_gameplay_input.remember(action, window, _gameplay_input.held(&"turbo"), _gameplay_input.held(&"style"))
			break


func _read_switch_edge() -> bool:
	var action := InputService.action_name(human_slot, &"switch_defender")
	var down := human_team >= 0 and InputMap.has_action(action) and Input.is_action_pressed(action)
	var edge := down and not _switch_was_down
	_switch_was_down = down
	return edge


## Human control: exactly one body of the human's team takes the stick while the
## play is live; nobody does in between (so a picker or menu can't walk him off).
func _update_human_control() -> void:
	if human_control == null:
		return
	var roster: Array = rosters[human_team]
	var switch := _read_switch_edge()
	if _phase == Phase.PRE_SNAP and human_team != offense_team:
		# Pre-snap on defense: switch_defender cycles through the defenders.
		# Nobody moves while the audible strip has the stick.
		if is_audible_open():
			human_control.apply(null, roster)
			return
		var before_cycle := human_control.current
		if switch or human_control.current == null:
			human_control.cycle(roster)
		if switch and human_control.current != before_cycle:
			_gameplay_input.consume(&"jump")
		human_control.apply(human_control.current, roster)
		return
	if _phase != Phase.LIVE:
		human_control.reset()
		human_control.apply(null, roster)
		return
	human_control.auto_switch = _auto_switch_option()
	# On a run play the QB and RB meet and trade the ball by themselves (#230).
	human_control.handoff_pending = human_team == offense_team \
			and offense_drivers[offense_team].handoff_pending()
	var before := human_control.current
	var chosen := human_control.choose(ball, roster, switch)
	# Space is jump and switch_defender both: the press that switches must not also
	# jump the new body (#438).
	if switch and chosen != before:
		_gameplay_input.consume(&"jump")
	human_control.apply(chosen, roster)
	_human_tackles(chosen)


## The player's auto-switch option (gameplay/auto_switch); on when unknown.
func _auto_switch_option() -> bool:
	var settings := get_node_or_null(^"/root/GameSettings")
	if settings == null or not settings.has_setting(&"gameplay", &"auto_switch"):
		return true
	return bool(settings.get_value(&"gameplay", &"auto_switch"))


## The human's tackle, dive tackle and strip buttons, with turbo for a big hit.
func _human_tackles(chosen: PlayerController) -> void:
	if chosen == null or ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		return
	if ball.holding_team() == human_team:
		return
	var action := _gameplay_input.action
	if action not in [&"tackle", &"dive_tackle", &"strip"]:
		return
	if chosen.is_in_tackle_lunge():
		_gameplay_input.clear()
		return
	var carrier := ball.holder as PlayerController
	if carrier == null:
		carrier = ball.holder.get_parent() as PlayerController
	var nearby := 0
	if action != &"strip" and tackle != null and tackle.tuning != null and human_team >= 0 and human_team < rosters.size():
		nearby = Tackle.count_nearby_defenders(carrier, chosen, rosters[human_team],
				tackle.tuning.gang_tackle_radius_m)
	if action != &"strip" and carrier != null and tackle != null and tackle.tuning != null \
			and tackle.tuning.lunge_active_s > 0.0 and human_tackle.recover_s <= 0.0:
		var dist_yd := Vector2(chosen.global_position.x - carrier.global_position.x,
				chosen.global_position.z - carrier.global_position.z).length() / ArenaData.YARDS_TO_METERS
		if action == &"dive_tackle" or dist_yd > setup.defense_ai.wrap_range_yd:
			var attempt := Tackle.Attempt.DIVE if action == &"dive_tackle" \
					else (Tackle.Attempt.BIG_HIT if _gameplay_input.turbo else Tackle.Attempt.WRAP)
			if not chosen.tackle_lunge_missed.is_connected(_on_human_tackle_lunge_missed):
				chosen.tackle_lunge_missed.connect(_on_human_tackle_lunge_missed)
			var aim := PlayerController.lunge_aim_dir(chosen.global_position, carrier.global_position,
					carrier.velocity, tackle.tuning.lunge_speed_mps, tackle.tuning.human_lunge_lead_max_s)
			if chosen.start_tackle_lunge(aim if aim != Vector3.ZERO else carrier.global_position - chosen.global_position,
					carrier, tackle, setup.defense_ai, attempt, nearby):
				_gameplay_input.clear()
			return
	var outcome := human_tackle.strip(chosen, carrier, tackle, setup.defense_ai) if action == &"strip" \
			else human_tackle.attempt(chosen, carrier, tackle, setup.defense_ai,
					action == &"dive_tackle", _gameplay_input.turbo, nearby)
	if outcome != Tackle.Outcome.NONE:
		_gameplay_input.clear()


func _on_human_tackle_lunge_missed(attempt: int, tackle_node: Tackle, defense_tuning: DefenseAITuning) -> void:
	human_tackle.apply_lunge_miss_cooldown(attempt, tackle_node, defense_tuning)


## Clamps a world lineup spot inside the arena walls and floor slab at ground level.
static func clamp_to_arena(world: Vector3, arena: ArenaData, margin_m: float = LINEUP_WALL_MARGIN_M) -> Vector3:
	if arena == null:
		return Vector3(world.x, 0.0, world.z)
	var max_x := maxf(arena.total_width_m() * 0.5 - margin_m, 0.0)
	var max_z := maxf(arena.total_length_m() * 0.5 - margin_m, 0.0)
	return Vector3(clampf(world.x, -max_x, max_x), 0.0, clampf(world.z, -max_z, max_z))


## Puts a team's bodies on the play's formation spots and returns them by role.
func _line_up(team: int, play: Play, dir: int, animate_shift := false) -> Dictionary[StringName, PlayerController]:
	var out: Dictionary[StringName, PlayerController] = {}
	if not animate_shift:
		_pre_snap_shifts.clear()
		_pre_snap_dirs.clear()
	var roster: Array = rosters[team]
	var data := team_rosters[team] if team < team_rosters.size() else null
	if data != null and (not data.offense_depth.is_empty() or not data.defense_depth.is_empty()):
		var order := data.depth_order(play.formation)
		var points := _rating_points_for(team)
		for i in mini(roster.size(), play.formation.slot_count()):
			var body: PlayerController = roster[i]
			var index := order[i]
			if index != body.roster_index:
				body.roster_index = index
				body.set_player_data(RatingAdjust.shifted(data.players[index], points) if index >= 0 else null)
	var i := 0
	for slot: FormationSlot in play.formation.slots:
		if i >= roster.size():
			break
		var body: PlayerController = roster[i]
		i += 1
		var target := clamp_to_arena(LiveBallPort.yd_to_world(
				Formation.to_field(slot.offset_yd, los_field_yd, dir, 0.0), setup.arena), setup.arena)
		if animate_shift and Vector2(target.x - body.global_position.x, target.z - body.global_position.z).length() > 0.15:
			_pre_snap_shifts[body] = target
			_pre_snap_dirs[body] = dir
		else:
			_pre_snap_shifts.erase(body)
			_pre_snap_dirs.erase(body)
			body.global_position = target
			body.reset_physics_interpolation()
			body.velocity = Vector3.ZERO
			body.movement.velocity = Vector3.ZERO
			body.move_command = Vector3.ZERO
			body.rotation.y = 0.0 if dir == 1 else PI
			var visual := body.get_node_or_null("Visual") as PlayerVisual
			if visual != null:
				visual.reset_tackle_motion()
		var stance_visual := body.get_node_or_null("Visual") as PlayerVisual
		if stance_visual != null:
			stance_visual.stance_role = slot.role
		out[slot.role] = body
	return out


## What the coach sees, with the ball at los_team_yd (from the offense's own
## goal line). for_defense: from the defending team's side. On a try it is
## 1st and goal from the try spot.
func _situation(team_with_ball: int, los_team_yd: float, for_defense := false) -> CoachSituation:
	var sit := CoachSituation.new()
	var to_goal := setup.arena.field_length_yd - los_team_yd
	sit.down = 1 if _is_try else rules.get_down()
	sit.yards_to_go = to_goal if _is_try else rules.get_yards_to_go()
	sit.yards_from_own_goal = los_team_yd
	sit.yards_to_goal = to_goal
	var us := 1 - team_with_ball if for_defense else team_with_ball
	sit.score_diff = rules.get_score(us) - rules.get_score(1 - us)
	sit.time_remaining_s = clock.get_game_clock_sec()
	sit.quarter = clock.get_quarter()
	sit.is_try = _is_try
	sit.yeet_mode_active = yeet_meter != null and yeet_meter.meter != null and yeet_meter.meter.is_active(us)
	return sit


## True when the ball carrier is in the end zone his team attacks.
func _carrier_scored() -> bool:
	if ball.state != Ball.State.HELD or ball.holder == null:
		return false
	var y := LiveBallPort.world_to_yd(ball.holder.global_position, setup.arena).y
	var team := ball.holding_team()
	return to_team_yd(y, team) >= setup.arena.field_length_yd


## Moves the one yellow first-down line to the line to gain, or hides it when
## the offense is at goal to go (or on a try).
func _update_first_down_marker() -> void:
	if field == null:
		return
	var gain := rules.get_line_to_gain_yd()
	if _is_try or gain >= setup.arena.field_length_yd - 0.001:
		field.set_active_first_down_yd(-1.0)
	else:
		field.set_active_first_down_yd(to_field_yd(gain, offense_team))


## Paints the blue line of scrimmage at the spot of the ball, or hides it on a try (#538).
func _update_scrimmage_marker() -> void:
	if field == null:
		return
	field.set_line_of_scrimmage_yd(-1.0 if _is_try else los_field_yd)


## Captures the spot on the whistle frame (#679): everything `_spot()` reads
## today, stored so a post-play hold later resolves the play where it ended,
## not where sliding bodies coasted to. Also derives why the whistle blew.
func _capture_spot() -> void:
	var los_team_yd := to_team_yd(los_field_yd, offense_team)
	var spot := los_team_yd
	var defense_has_ball := false
	var oc := offense_drivers[offense_team].coordinator
	var thrown_away := oc != null and oc.status == OffenseCoordinator.PlayStatus.THROW_AWAY
	var ended_in_flight := _whistled_in_flight or (ball != null
			and (ball.state == Ball.State.IN_FLIGHT or ball.ended_live_state == Ball.State.IN_FLIGHT))
	var ended_loose := ball != null and (ball.state in [Ball.State.LOOSE, Ball.State.LATERAL]
			or ball.ended_live_state in [Ball.State.LOOSE, Ball.State.LATERAL])
	if _incomplete or thrown_away or ended_in_flight:
		_whistle_reason = WhistleReason.INCOMPLETE
	else:
		var at: Vector3 = ball.holder.global_position if ball.holder != null and is_instance_valid(ball.holder) \
				else ball.global_position
		if _has_down_spot and not ended_loose:
			if is_instance_valid(_down_carrier) and _down_carrier is PlayerController \
					and (_down_carrier as PlayerController).is_tackle_sliding():
				_down_spot = _down_carrier.global_position
			at = _down_spot
			_whistle_reason = WhistleReason.DOWN
		else:
			_whistle_reason = WhistleReason.OTHER
		spot = to_team_yd(LiveBallPort.world_to_yd(at, setup.arena).y, offense_team)
		defense_has_ball = (ball.holder != null or _fumbled_out_of_bounds or ended_loose) \
				and ball.holding_team() != offense_team
		if _scored_in_live:
			spot = minf(spot, 0.0) if defense_has_ball else maxf(spot, setup.arena.field_length_yd)
	# A score, decided the same way _record_drive_play() decides a touchdown.
	if (defense_has_ball and spot <= 0.0) or (not defense_has_ball and spot >= setup.arena.field_length_yd):
		_whistle_reason = WhistleReason.SCORE
	_spot_team_yd = spot
	_spot_defense_has_ball = defense_has_ball
	_whistle_point = ball.global_position if is_instance_valid(ball) else Vector3.ZERO


## Spots the ball for MatchRules from the spot captured on the whistle frame
## (#679), in yards from the offense's own goal line. An incomplete pass, a
## throw-away, or a pass still in the air at the whistle (max_play_s) went back
## to the line of scrimmage; _capture_spot() already decided that.
func _spot() -> void:
	var spot := _spot_team_yd
	var defense_has_ball := _spot_defense_has_ball
	var yards_gained := spot - to_team_yd(los_field_yd, offense_team)
	var def_team := 1 - offense_team
	if defense_has_ball:
		_record_momentum(def_team, MomentumTracker.Event.TURNOVER)
	elif yards_gained >= momentum.tuning.explosive_play_yd:
		_record_momentum(offense_team, MomentumTracker.Event.EXPLOSIVE_PLAY)
	if coaches.size() == 2:
		if coaches[offense_team] != null:
			coaches[offense_team].record_own_result(offense_play, yards_gained, defense_has_ball)
		if coaches[def_team] != null:
			coaches[def_team].record_own_result(defense_play, -yards_gained, defense_has_ball)
	_record_drive_play(spot, defense_has_ball)
	_decided_outcome = -1
	_bus().match_ball_spotted.emit(spot, defense_has_ball)
	# The rules decided the play inside that emit: a turnover with the offense still
	# holding the ball is a stop on downs.
	if not defense_has_ball and _decided_outcome == MatchStateMachine.Outcome.TURNOVER:
		_record_momentum(def_team, MomentumTracker.Event.FOURTH_DOWN_STOP)


## Weather's light and fog on the scene's Environment (#378). Clear leaves it alone.
func _apply_weather_environment() -> void:
	var world := get_node_or_null(^"WorldEnvironment") as WorldEnvironment
	if world != null and world.environment != null:
		# Give each match its own Environment copy so weather/settings never leak across matches.
		world.environment = world.environment.duplicate() as Environment
	if setup.weather == null:
		return
	if world != null:
		weather.apply_environment(world.environment)


## Records a momentum event for a team, then tells the crowd and the HUD.
func _record_momentum(team: int, event: MomentumTracker.Event) -> void:
	momentum.record_event(team, event)
	_publish_momentum()


func _publish_momentum() -> void:
	var tier := momentum.hype_tier()
	if _match_crowd != null:
		_match_crowd.set_hype_db(momentum.tuning.hype_swell_db[tier] if tier < momentum.tuning.hype_swell_db.size() else 0.0)
	momentum_changed.emit(momentum.value, tier)


func _on_momentum_scored(team: int, kind: int, _points: int, _s0: int, _s1: int) -> void:
	if kind == MatchScore.Kind.TOUCHDOWN:
		_record_momentum(team, MomentumTracker.Event.TOUCHDOWN)


func _on_momentum_play_resolved(_outcome: int, _was_try: bool) -> void:
	momentum.decay_play()
	_publish_momentum()


func _on_outcome_decided(outcome: int) -> void:
	_decided_outcome = outcome


func _on_momentum_sacked(_passer: Node3D, tackler: Node3D, _loss_yd: float) -> void:
	var team := _roster_team_of(tackler)
	if team >= 0:
		_record_momentum(team, MomentumTracker.Event.SACK)


func _on_momentum_carrier_down(carrier: Node3D, outcome: int) -> void:
	# A sack that was also a big hit is the sack's swing only.
	if outcome != Tackle.Outcome.BIG_HIT or sack_detector.is_sack(carrier):
		return
	var carrier_team := _roster_team_of(carrier)
	if carrier_team >= 0:
		_record_momentum(1 - carrier_team, MomentumTracker.Event.BIG_HIT)


func _roster_team_of(node: Node3D) -> int:
	for team in rosters.size():
		if (rosters[team] as Array).has(node):
			return team
	return -1


func _begin_drive_play() -> void:
	_drive_play_pending = true
	_drive_start_yd = rules.get_spot_yd()
	_drive_down = rules.get_down()
	_drive_to_go = rules.get_yards_to_go()
	_drive_play_name = offense_play.display_name if offense_play != null else ""
	_drive_snap_clock = clock.get_game_clock_sec()
	_drive_flags.clear()
	_drive_takeaway = false
	_drive_score_kind = -1
	if drive_log.active_drive().is_empty():
		drive_log.start_drive(offense_team, _drive_start_yd, clock.get_quarter(), _drive_snap_clock)
	if _drive_down == setup.rules.downs_per_series:
		_mark_drive_play(DriveLog.FLAG_FOURTH_DOWN)


func _mark_drive_play(flag: StringName) -> void:
	if _drive_play_pending and not _drive_flags.has(flag):
		_drive_flags.append(flag)


func _record_drive_play(spot: float, defense_has_ball: bool) -> void:
	if not _drive_play_pending:
		return
	_drive_takeaway = defense_has_ball
	var goal := setup.arena.field_length_yd
	if (defense_has_ball and spot <= 0.0) or (not defense_has_ball and spot >= goal):
		_mark_drive_play(DriveLog.FLAG_TOUCHDOWN)
	elif not defense_has_ball and spot >= rules.get_line_to_gain_yd():
		_mark_drive_play(DriveLog.FLAG_FIRST_DOWN)
	# Use live game-clock time in regulation. Untimed modes still accumulate live seconds.
	var elapsed := _drive_live_seconds if clock.untimed else _drive_snap_clock - clock.get_game_clock_sec()
	# The opponent's return yardage does not count as progress on this drive.
	var yards := 0.0 if defense_has_ball else clampf(spot, 0.0, goal) - _drive_start_yd
	drive_log.record_play(_drive_down, _drive_to_go, _drive_play_name, yards, elapsed, _drive_flags)
	_drive_play_pending = false


func _on_drive_score(team: int, kind: int, _points: int, _home: int, _away: int) -> void:
	_drive_score_kind = kind
	if kind == MatchScore.Kind.TOUCHDOWN:
		_start_celebration(team)


## A touchdown: the scorer and his nearby teammates celebrate and the next play call
## waits for it (issue #394). touchdown_celebration_s of 0 keeps the old pace.
func _start_celebration(team: int) -> void:
	if setup.touchdown_celebration_s <= 0.0 or team < 0 or team >= rosters.size():
		return
	var holder: Node = ball.holder if ball != null and is_instance_valid(ball.holder) else null
	var scorer := holder as PlayerController
	if scorer == null and holder != null:
		scorer = holder.get_parent() as PlayerController
	if scorer == null:
		return
	_post_play_hold_left_s = 0.0
	_celebration_left_s = setup.touchdown_celebration_s
	scorer.celebrate()
	camera.set_celebration_shot(scorer)
	for body: PlayerController in rosters[team]:
		if body != scorer and body.global_position.distance_to(scorer.global_position) <= TD_CHEER_RADIUS_M:
			body.celebrate()


## Starts the post-play WHISTLE hold (#679): the camera takes the whistle shot,
## then the play resolves after setup.post_play_hold_s. A scoring whistle and a
## setup of 0 keep the old single-tick pace.
func _start_post_play_hold() -> void:
	if camera != null and _whistle_reason != WhistleReason.SCORE:
		camera.set_whistle_shot(_whistle_target(), _whistle_point)
	_post_play_hold_left_s = 0.0 if _whistle_reason == WhistleReason.SCORE \
			else setup.post_play_hold_s
	# A dogpile gets a beat longer so its dives land on camera.
	if _post_play_hold_left_s > 0.0 and dogpile != null and dogpile.is_active() \
			and dogpile.tuning != null:
		_post_play_hold_left_s += dogpile.tuning.extra_hold_s


## The node the whistle shot follows (#679): the downed carrier, else the ball
## holder, else none (the camera then holds the whistle-frame ball point).
func _whistle_target() -> Node3D:
	if _has_down_spot and is_instance_valid(_down_carrier):
		return _down_carrier
	if ball.holder != null and is_instance_valid(ball.holder):
		return ball.holder
	return null


## Ends the post-play hold and forgets its snapshot: on every phase exit and
## reset, so a stale spot can never resolve a later play (#679).
func _clear_post_play() -> void:
	_post_play_hold_left_s = 0.0
	_spot_team_yd = 0.0
	_spot_defense_has_ball = false
	_whistle_reason = WhistleReason.OTHER


func _on_drive_play_resolved(outcome: int, was_try: bool) -> void:
	if was_try or outcome == MatchStateMachine.Outcome.NORMAL:
		return
	var result := DriveLog.Result.TURNOVER_ON_DOWNS
	if _drive_takeaway:
		# A defensive TD still ends the offense's drive by giveaway.
		result = DriveLog.Result.INTERCEPTION if _drive_flags.has(DriveLog.FLAG_INTERCEPTION) \
				else DriveLog.Result.FUMBLE
	elif _drive_score_kind == MatchScore.Kind.SAFETY:
		result = DriveLog.Result.SAFETY
	elif outcome == MatchStateMachine.Outcome.TOUCHDOWN:
		result = DriveLog.Result.TOUCHDOWN
	drive_log.finish_drive(result, clock.get_game_clock_sec())


func _bus() -> EventsBus:
	return events if events != null else Events


# --- Practice Sandbox & Street Mini-Games (#482) ---

func is_practice_mode() -> bool:
	return match_mode != null and match_mode.kind == MatchMode.Kind.PRACTICE


func is_mini_game_mode() -> bool:
	return match_mode != null and match_mode.kind == MatchMode.Kind.MINI_GAME


## Instant play-reset in Practice mode. If keep_plays is true and both plays
## are already chosen, re-lines up in PRE_SNAP; otherwise returns to PLAY_CALL.
func practice_reset_play(keep_plays: bool = true) -> void:
	if not is_practice_mode():
		return
	_celebration_left_s = 0.0
	_calls_pending = false
	_spot_pending = false
	_clear_post_play()
	_human_calling = false
	if picker != null:
		picker.close()
	if audible_strip != null:
		audible_strip.close()
	if offense_team >= 0 and offense_team < offense_drivers.size():
		offense_drivers[offense_team].deactivate(ball, offense_team)
	var def_team := 1 - offense_team
	if def_team >= 0 and def_team < defense_drivers.size():
		defense_drivers[def_team].deactivate()
	rules.set_practice_spot(offense_team, _practice_spot_yd)
	los_field_yd = to_field_yd(_practice_spot_yd, offense_team)
	_los_marker.global_position = LiveBallPort.yd_to_world(Vector2(0.0, los_field_yd), setup.arena)
	_update_first_down_marker()
	_update_scrimmage_marker()
	_sync_practice_hud()
	if keep_plays and offense_play != null and defense_play != null:
		var dir := attack_dir_of(offense_team)
		_off_bodies = _line_up(offense_team, offense_play, dir)
		_def_bodies = _line_up(def_team, defense_play, -dir)
		_setup_drivers()
		camera.set_play_call_shot(false)
		camera.setup(ball, setup.arena, dir, _los_marker)
		state_machine.reset_to_phase(Phase.PRE_SNAP)
	else:
		state_machine.reset_to_phase(Phase.PLAY_CALL)


## Spots the ball at yard_line (yards from offense's own goal line) in Practice mode.
func practice_spot_ball(yard_line: float) -> void:
	if not is_practice_mode():
		return
	_practice_spot_yd = clampf(yard_line, 1.0, setup.arena.field_length_yd - 1.0)
	practice_reset_play(offense_play != null and defense_play != null)


## Nudges the ball spot by delta_yd in Practice mode.
func practice_nudge_spot(delta_yd: float) -> void:
	practice_spot_ball(_practice_spot_yd + delta_yd)


## Swaps offense and defense in Practice mode and opens PLAY_CALL for the new side.
func practice_swap_sides() -> void:
	if not is_practice_mode():
		return
	offense_team = 1 - offense_team
	offense_play = null
	defense_play = null
	practice_reset_play(false)


func _sync_practice_hud() -> void:
	if practice_hud != null:
		var human := human_team if human_team >= 0 else 0
		practice_hud.set_state(_practice_spot_yd, offense_team == human)


func _on_mini_game_caught(_catcher: BallCatcher) -> void:
	var was_wall := _mini_game_wall_catch
	_mini_game_wall_catch = false
	if mini_game_session != null:
		mini_game_session.record_completion(was_wall)


func _on_mini_game_carrier_down(_carrier: Node3D, outcome: int) -> void:
	if mini_game_session != null:
		mini_game_session.record_tackle(outcome == Tackle.Outcome.BIG_HIT)


func _on_mini_game_scored(_team: int, kind: int, _pts: int, _s0: int, _s1: int) -> void:
	if mini_game_session != null and kind == MatchScore.Kind.TOUCHDOWN:
		mini_game_session.record_touchdown()


func _on_mini_game_play_resolved(_outcome: int, _was_try: bool) -> void:
	if mini_game_session == null or mini_game_session.is_finished:
		return
	if mini_game_session.complete_rep():
		state_machine.reset_to_phase(Phase.GAME_END)
