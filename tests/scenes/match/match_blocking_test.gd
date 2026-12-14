# Match wiring for block engagement (issue #231): the match builds a Blocking
# node, hands it to the Tackle, and blocks happen in a real CPU-vs-CPU game.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0

var _bus: Node
var _match: Match


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()
	# A big hit's hit-stop may still be slowing time when the match is freed.
	Engine.time_scale = 1.0


func test_blocks_happen_in_a_cpu_match() -> void:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1
	_match.quarter_length_override_sec = 60.0
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	assert_object(_match.blocking).is_not_null()
	assert_object(_match.tackle.blocking).is_same(_match.blocking)
	var engaged := [0]
	_match.blocking.block_engaged.connect(func(_b: PlayerController, _d: PlayerController, _s: float) -> void:
		engaged[0] += 1)
	assert_bool(_match.start()).is_true()
	for i in 60 * 40:
		_match.step(STEP)
		if engaged[0] >= 3:
			break
	assert_int(engaged[0]).is_greater_equal(3)
	# Between plays nobody is left slowed.
	for i in 60 * 30:
		_match.step(STEP)
		if _match.get_phase() != MatchStateMachine.Phase.LIVE:
			break
	for roster: Array in _match.rosters:
		for body: PlayerController in roster:
			assert_float(body.movement.hold_scale).is_equal(1.0)


## Issue #393: the match hands Blocking the Yeet Meter, and sheds happen in a CPU
## game with a move each; nobody is left on the ground between plays.
func test_sheds_roll_moves_in_a_cpu_match_and_nobody_stays_down() -> void:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1
	_match.quarter_length_override_sec = 120.0
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	assert_object(_match.blocking.yeet).is_same(_match.yeet_meter.meter)
	var moves := {}
	_match.blocking.shed_move.connect(func(_b: PlayerController, _d: PlayerController, move: int, knockdown: bool) -> void:
		moves[move] = int(moves.get(move, 0)) + 1
		assert_bool(knockdown).is_equal(move == Blocking.ShedMove.POWER))
	assert_bool(_match.start()).is_true()
	var total := 0
	for i in 60 * 120:
		_match.step(STEP)
		total = 0
		for n: int in moves.values():
			total += n
		if total >= 8:
			break
	assert_int(total).is_greater_equal(3)
	# Between plays nobody is left on the ground.
	for i in 60 * 30:
		_match.step(STEP)
		if _match.get_phase() != MatchStateMachine.Phase.LIVE:
			break
	for roster: Array in _match.rosters:
		for body: PlayerController in roster:
			assert_bool(_match.blocking.is_downed(body)).is_false()
	print("shed moves seen in a CPU match: ", moves)


## Issue #732: CPU bodies get the ball too, or they never juke and their QB is
## never pocket locked.
func test_every_body_in_a_cpu_match_knows_the_ball() -> void:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1
	add_child(_match)
	await await_idle_frame()
	for roster: Array in _match.rosters:
		for body: PlayerController in roster:
			assert_object(body.ball).is_same(_match.ball)
