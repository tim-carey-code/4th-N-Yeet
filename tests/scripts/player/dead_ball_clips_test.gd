# The dead-ball and match-end clips wired into PlayerVisual (issue #758):
# the phase decides which loop plays at the WHISTLE hold and at GAME_END, the
# fatigue threshold gates the tired whistle clip, and every player enters a
# loop at a deterministic offset so a team never moves in sync and no test
# depends on a random clip pick (DeadBallClips.start_offset_s is a golden-
# ratio spread, not RNG). The helper is static, so its cases run without a
# body; the wiring cases run against a capsule whose Visual hears the Events
# bus.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const FRAME := 1.0 / 60.0

const WHISTLE := MatchStateMachine.Phase.WHISTLE
const GAME_END := MatchStateMachine.Phase.GAME_END
const PLAY_CALL := MatchStateMachine.Phase.PLAY_CALL


# ---------------------------------------------------------------- helper

func test_whistle_tired_only_below_the_tuning_threshold() -> void:
	var fatigue := preload("res://data/players/fatigue_tuning.tres") as FatigueTuning
	assert_bool(DeadBallClips.is_tired(fatigue.whistle_tired_energy_max, fatigue)).is_true()
	assert_bool(DeadBallClips.is_tired(fatigue.whistle_tired_energy_max + 0.001, fatigue)).is_false()
	# a body without a fatigue source (null tuning) is never tired
	assert_bool(DeadBallClips.is_tired(0.0, null)).is_false()


func test_whistle_phase_picks_the_tired_clip_only_when_tired() -> void:
	assert_str(DeadBallClips.dead_ball_clip(WHISTLE, true, 0, 0)) \
			.is_equal(String(PlayerVisual.WHISTLE_TIRED))
	assert_str(DeadBallClips.dead_ball_clip(WHISTLE, false, 0, 0)).is_empty()


func test_game_end_picks_win_and_loss_by_score_and_tie_cheers() -> void:
	assert_str(DeadBallClips.dead_ball_clip(GAME_END, false, 14, 7)) \
			.is_equal(String(PlayerVisual.GAME_WIN_CHEER))
	assert_str(DeadBallClips.dead_ball_clip(GAME_END, false, 7, 14)) \
			.is_equal(String(PlayerVisual.GAME_LOSS_DEJECTED))
	assert_str(DeadBallClips.dead_ball_clip(GAME_END, false, 10, 10)) \
			.is_equal(String(PlayerVisual.GAME_WIN_CHEER))


func test_other_phases_pick_nothing() -> void:
	for phase: int in [MatchStateMachine.Phase.NONE, PLAY_CALL,
			MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.LIVE,
			MatchStateMachine.Phase.QUARTER_END, MatchStateMachine.Phase.HALF_END]:
		assert_str(DeadBallClips.dead_ball_clip(phase, true, 0, 0)).is_empty()


func test_start_offsets_are_deterministic_distinct_and_inside_the_loop() -> void:
	var length := 2.0
	var seen: Array[float] = []
	for i in range(14):
		var offset := DeadBallClips.start_offset_s(i, length)
		assert_float(offset).is_between(0.0, length)
		for earlier: float in seen:
			assert_float(absf(offset - earlier)).is_greater(0.05)
		seen.append(offset)
	# the same slot always gets the same offset: no randomness to depend on
	assert_float(DeadBallClips.start_offset_s(7, length)).is_equal(DeadBallClips.start_offset_s(7, length))
	# a negative roster slot (a body without a roster) and an empty loop are safe
	assert_float(DeadBallClips.start_offset_s(-1, length)).is_equal(DeadBallClips.start_offset_s(0, length))
	assert_float(DeadBallClips.start_offset_s(3, 0.0)).is_equal(0.0)


# ---------------------------------------------------------------- wiring

var _bus: Node
var _body: PlayerController
var _v: PlayerVisual


func before_test() -> void:
	PlayerVisual._move_clip_cache.clear()
	_bus = auto_free(EventsScript.new())
	# the events bus must exist before the body enters the tree: PlayerVisual
	# connects its dead-ball handlers in _ready
	_body = PLAYER_SCENE.instantiate() as PlayerController
	_body.events = _bus
	_body.human_controlled = false
	add_child(_body)
	_body.set_physics_process(false)
	_v = _body.get_node("Visual") as PlayerVisual
	_v.set_physics_process(false)
	_v.set_fatigue_energy(0.0)


func after_test() -> void:
	PlayerVisual._move_clip_cache.clear()


func _step(seconds: float) -> void:
	for i in maxi(1, ceili(seconds / FRAME)):
		_v._physics_process(FRAME)
		_v.animation_tree.advance(FRAME)


func test_whistle_phase_plays_the_tired_clip_and_a_fresh_body_stays_idle() -> void:
	_bus.match_phase_changed.emit(WHISTLE, MatchStateMachine.Phase.LIVE, false)
	_step(FRAME)
	assert_str(String(_v._wanted_move_clip())).is_equal(String(PlayerVisual.WHISTLE_TIRED))
	# fresh (1.0 energy) keeps the coded Idle_A through the blend space
	_v.set_fatigue_energy(1.0)
	_step(FRAME)
	assert_str(String(_v._wanted_move_clip())).is_empty()


func test_game_end_plays_win_for_my_score_and_loss_for_the_other() -> void:
	# team 0 up 14-7: team 0 cheers
	_bus.match_scored.emit(0, 0, 6, 14, 7)
	_bus.match_phase_changed.emit(GAME_END, WHISTLE, false)
	_step(FRAME)
	assert_str(String(_v._wanted_move_clip())).is_equal(String(PlayerVisual.GAME_WIN_CHEER))
	# the same final score on the losing team slumps instead: the capsule scene
	# has no BallCatcher child (the match adds one), so the test adds its own
	var catcher := BallCatcher.new()
	_body.add_child(catcher)
	catcher.team = 1
	_bus.match_phase_changed.emit(GAME_END, GAME_END, false)
	_step(FRAME)
	assert_str(String(_v._wanted_move_clip())).is_equal(String(PlayerVisual.GAME_LOSS_DEJECTED))


func test_leaving_the_dead_ball_phase_returns_to_the_locomotion_blend() -> void:
	_bus.match_scored.emit(0, 0, 6, 14, 7)
	_bus.match_phase_changed.emit(GAME_END, WHISTLE, false)
	_step(FRAME)
	assert_str(String(_v._wanted_move_clip())).is_equal(String(PlayerVisual.GAME_WIN_CHEER))
	_bus.match_phase_changed.emit(PLAY_CALL, GAME_END, false)
	_step(FRAME)
	assert_str(String(_v._wanted_move_clip())).is_empty()


func test_each_body_enters_the_loop_at_its_own_deterministic_offset() -> void:
	# a body the match has not slotted yet (roster_index -1) enters at slot 0
	assert_int(_body.roster_index).is_equal(-1)
	_body.roster_index = 5
	_bus.match_phase_changed.emit(GAME_END, WHISTLE, false)
	_bus.match_scored.emit(0, 0, 6, 14, 7)
	var length := _v.animation_player.get_animation(PlayerVisual.GAME_WIN_CHEER).length
	assert_float(_v._entry_s(PlayerVisual.GAME_WIN_CHEER)) \
			.is_equal_approx(DeadBallClips.start_offset_s(_body.roster_index, length), 0.001)
	# a different roster slot gets a different offset: the team is out of sync
	assert_float(DeadBallClips.start_offset_s(_body.roster_index + 1, length)) \
			.is_not_equal(DeadBallClips.start_offset_s(_body.roster_index, length))
