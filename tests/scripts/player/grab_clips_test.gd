# Tests for the grab, break-free and throw clips (Haymaker): the grabbed pair loops
# grab_struggle_carrier / grab_hold_defender, an escape plays the break-free pair, a
# throw plays the paired throw clips through TackleMotion, and a grabbed carrier's
# lateral flicks the grabbed pitch to the catcher's side.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const FRAME := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _tackle: Tackle
var _carrier: PlayerController
var _tackler: PlayerController
var _carrier_vis: PlayerVisual
var _tackler_vis: PlayerVisual


func before_test() -> void:
	_bus = auto_free(EventsScript.new())
	_tackle = auto_free(Tackle.new()) as Tackle
	_tackle.events = _bus
	_tackle.grab_requires_floor = false
	_tackle.tuning = (load("res://data/rules/tackle_tuning.tres") as TackleTuning).duplicate()
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.grab_cpu_escape_chance = 0.0
	_tackle.tuning.grab_cpu_throw_chance = 0.0
	add_child(_tackle)
	_tackle.set_physics_process(false)
	_carrier = _player(Vector3.ZERO)
	_tackler = _player(Vector3(0, 0, 0.75))
	_carrier_vis = _carrier.get_node("Visual") as PlayerVisual
	_tackler_vis = _tackler.get_node("Visual") as PlayerVisual
	await await_idle_frame()
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	_step(FRAME)


func _player(at: Vector3) -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.carrier_moves_need_ball = false
	body.events = _bus
	body.tackle = _tackle
	add_child(body)
	body.global_position = at
	body.set_physics_process(false)
	return body


func _step(seconds: float) -> void:
	for i in maxi(1, ceili(seconds / FRAME)):
		_carrier_vis._physics_process(FRAME)
		_tackler_vis._physics_process(FRAME)
		_carrier_vis.animation_tree.advance(FRAME)
		_tackler_vis.animation_tree.advance(FRAME)


func _grab() -> void:
	var outcome := _tackle.attempt_tackle(_carrier, TackleParticipant.create(95.0, 6.0),
			_tackler, TackleParticipant.create(95.0, 6.0))
	assert_int(outcome).is_equal(Tackle.Outcome.NONE)
	assert_bool(_tackle.is_grabbed(_carrier)).is_true()


func test_the_grab_pair_loops_while_the_grab_is_on() -> void:
	_grab()
	_step(0.2)
	assert_str(String(_carrier_vis.active_move_clip())).is_equal("grab_struggle_carrier")
	assert_str(String(_tackler_vis.active_move_clip())).is_equal("grab_hold_defender")
	# The tackler's lunge pose let go for the grab clip.
	assert_str(String(_tackler_vis.tackle_motion.active_clip())).is_equal("")


func test_breaking_free_plays_the_break_free_pair_once() -> void:
	_grab()
	_step(0.1)
	for i in _tackle.tuning.grab_presses_needed:
		_tackle.grab_mash()
	assert_bool(_tackle.is_grabbed(_carrier)).is_false()
	_step(FRAME)
	assert_str(String(_carrier_vis.active_move_clip())).is_equal("break_free_carrier")
	assert_str(String(_tackler_vis.active_move_clip())).is_equal("break_free_defender")
	_step(1.0)
	assert_str(String(_carrier_vis.active_move_clip())).is_not_equal("break_free_carrier")
	assert_str(String(_tackler_vis.active_move_clip())).is_not_equal("break_free_defender")


func test_a_throw_plays_the_paired_throw_clips_then_the_get_up() -> void:
	_grab()
	_step(0.1)
	assert_int(_tackle.grab_throw()).is_equal(Tackle.Outcome.BIG_HIT)
	_step(FRAME)
	assert_str(String(_tackler_vis.tackle_motion.active_clip())).is_equal("throw_player_defender")
	assert_str(String(_carrier_vis.tackle_motion.active_clip())).is_equal("thrown_player_carrier")
	# The thrower lets go after his clip; the thrown carrier lies on its last frame.
	var tm := _carrier_vis.tackle_motion
	_step(tm.tuning.throw_clip_s + 0.1)
	assert_str(String(_tackler_vis.tackle_motion.active_clip())).is_equal("")
	assert_str(String(tm.active_clip())).is_equal("thrown_player_carrier")
	# He gets up carrier_getup_delay_s after he lands.
	_step(tm.tuning.thrown_clip_s + tm.tuning.carrier_getup_delay_s - tm.tuning.throw_clip_s)
	assert_int(tm.phase).is_equal(TackleMotion.Phase.GETUP)


func test_a_new_play_clears_the_throw() -> void:
	_grab()
	_tackle.grab_throw()
	_step(FRAME)
	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.WHISTLE, false)
	assert_str(String(_carrier_vis.tackle_motion.active_clip())).is_equal("")
	assert_str(String(_tackler_vis.tackle_motion.active_clip())).is_equal("")


func test_the_grabbed_pitch_goes_to_the_catchers_side() -> void:
	# Facing +z, the body's right is -x.
	var b := Basis.IDENTITY
	assert_str(String(PlayerVisual.grabbed_pitch_clip(b, Vector3.ZERO, Vector3(-3, 0, -1)))) \
			.is_equal("pitch_lateral_grabbed")
	assert_str(String(PlayerVisual.grabbed_pitch_clip(b, Vector3.ZERO, Vector3(3, 0, -1)))) \
			.is_equal("pitch_lateral_grabbed_left")
	# Turned round, the sides swap.
	var back := Basis(Vector3.UP, PI)
	assert_str(String(PlayerVisual.grabbed_pitch_clip(back, Vector3.ZERO, Vector3(-3, 0, -1)))) \
			.is_equal("pitch_lateral_grabbed_left")


func test_a_grabbed_carriers_lateral_flicks_the_grabbed_pitch() -> void:
	_grab()
	_step(0.1)
	var catcher := _player(Vector3(-3, 0, -1))
	_carrier_vis._on_lateraled(_carrier, catcher)
	assert_array(["pitch_lateral_grabbed", "pitch_lateral_grabbed_left"]) \
			.contains([String(_carrier_vis.upper_body.active_clip())])
