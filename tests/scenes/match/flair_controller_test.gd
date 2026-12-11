# Style runs and celebrations on the controller (issue #394): Turbo + Style held on the
# run is a style run (no taunt, style-move fumble risk); Style alone still taunts.
extends GdUnitTestSuite

const SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")

var _bus: Node
var _player: PlayerController
var _dt: float


func before_test() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_bus = EventsScript.new()
	_player = SCENE.instantiate() as PlayerController
	_player.events = _bus
	_player.carrier_moves_need_ball = false
	add_child(_player)
	_player.set_physics_process(false)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func after_test() -> void:
	remove_child(_player)
	_player.free()
	_bus.free()


func _hold(turbo: bool, style: bool, seconds: float) -> void:
	_player.movement._turbo_active = turbo
	var run := Vector3(0.0, 0.0, 8.0)
	for i in roundi(seconds / _dt):
		_player._carrier_step(run, _dt, turbo, style)


func test_turbo_and_style_held_is_a_style_run_and_does_not_taunt() -> void:
	var taunts := [0]
	_player.taunted.connect(func() -> void: taunts[0] += 1)
	_hold(true, true, 1.0)
	assert_bool(_player.is_style_running()).is_true()
	assert_int(taunts[0]).is_equal(0)
	assert_bool(_player.carrier_moves.is_taunting()).is_false()


func test_style_alone_still_taunts_and_is_not_a_style_run() -> void:
	var taunts := [0]
	_player.taunted.connect(func() -> void: taunts[0] += 1)
	_hold(false, true, 0.5)
	assert_int(taunts[0]).is_equal(1)
	assert_bool(_player.is_style_running()).is_false()


func test_a_style_run_ends_when_either_button_is_released() -> void:
	_hold(true, true, 0.3)
	assert_bool(_player.is_style_running()).is_true()
	_hold(true, false, 0.1)
	assert_bool(_player.is_style_running()).is_false()
	_hold(true, true, 0.1)
	assert_bool(_player.is_style_running()).is_true()
	_hold(false, true, 0.1)
	assert_bool(_player.is_style_running()).is_false()


func test_a_style_run_ends_when_the_play_does() -> void:
	_hold(true, true, 0.3)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_bool(_player.is_style_running()).is_false()


func test_a_style_run_carries_the_style_move_fumble_risk() -> void:
	assert_bool(Tackle._is_in_style_move(_player)).is_false()
	_hold(true, true, 0.3)
	assert_bool(Tackle._is_in_style_move(_player)).is_true()


func test_celebrate_emits_the_kind() -> void:
	var kinds: Array[int] = []
	_player.celebrated.connect(func(kind: int) -> void: kinds.append(kind))
	_player.celebrate()
	_player.celebrate(2)
	assert_array(kinds).is_equal([-1, 2])
