# Fight for yards in a real match (issue #423): a won wrap drives the tackler forward
# before the carrier goes down; the whistle and the spot wait for it.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase

var _bus: Node
var _match: Match
var _spots: Array = []
var _starts: Array = []


func before_test() -> void:
	_bus = EventsScript.new()
	_spots = []
	_starts = []
	_bus.match_ball_spotted.connect(func(s: float, d: bool) -> void: _spots.append([s, d]))


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()
	Engine.time_scale = 1.0


func _live_match() -> Dictionary:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1
	_match.quarter_length_override_sec = 180.0
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	_match.start()
	for i in 200:
		if _match.get_phase() == Phase.LIVE:
			break
		_match.step(STEP)
	for d in _match.offense_drivers + _match.defense_drivers:
		d.active = false
	var carrier: PlayerController = _match.rosters[_match.offense_team][0]
	var tackler: PlayerController = _match.rosters[1 - _match.offense_team][0]
	_match.ball.give_to(carrier)
	for body: PlayerController in [carrier, tackler]:
		body.velocity = Vector3.ZERO
	var dir := Match.attack_dir_of(_match.offense_team)
	tackler.global_position = carrier.global_position + Vector3(0.0, 0.0, 0.8 * dir)
	# Only a wrap, never a fumble; the fight on, with a sure win for the carrier.
	var t := _match.tackle.tuning.duplicate() as TackleTuning
	_match.tackle.tuning = t
	t.broken_tackle_base = 0.0
	t.stumble_base = 0.0
	t.wrap_base = 1.0
	t.big_hit_base = 0.0
	for f in ["broken_tackle_shift", "stumble_shift", "wrap_shift", "big_hit_shift",
			"wrap_fumble_chance", "low_turbo_fumble_bonus"]:
		t.set(f, 0.0)
	t.fight_variance = 0.0
	_match.tackle.fight_started.connect(func(_c: Node3D, _t: Node3D, d: float, s: float) -> void:
		_starts.append([d, s]))
	return {"carrier": carrier, "tackler": tackler, "dir": dir}


func _strong(strong: bool) -> TackleParticipant:
	return TackleParticipant.create(120.0 if strong else 70.0, 6.0, 95.0 if strong else 40.0,
			95.0 if strong else 40.0, 40.0 if strong else 95.0, 50.0)


func _wrap(m: Dictionary, carrier_strong: bool) -> void:
	_match.tackle.attempt_tackle(m["carrier"], _strong(carrier_strong), m["tackler"], _strong(not carrier_strong))


func test_a_dominant_carrier_drags_the_tackler_before_going_down() -> void:
	var m: Dictionary = await _live_match()
	var carrier: PlayerController = m["carrier"]
	var tackler: PlayerController = m["tackler"]
	var start := carrier.global_position
	_wrap(m, true)
	assert_int(_starts.size()).is_equal(1)
	assert_float(_starts[0][0]).is_greater(1.0)
	assert_bool(_match.tackle.is_fighting(carrier)).is_true()
	assert_bool(carrier.fight_locked and tackler.fight_locked).is_true()
	# No whistle while the pile is still moving.
	_match.step(STEP)
	assert_int(_match.get_phase()).is_equal(Phase.LIVE)
	for i in 80:
		_match.step(STEP)
		if _match.get_phase() != Phase.LIVE:
			break
	assert_int(_match.get_phase()).is_not_equal(Phase.LIVE)
	var gained := (carrier.global_position - start).dot(Vector3(0.0, 0.0, float(m["dir"])))
	assert_float(gained).is_greater(1.0)
	assert_float(gained).is_less_equal(2.51)
	# Both walk free again afterwards and the tackler was dragged along.
	assert_bool(carrier.fight_locked or tackler.fight_locked).is_false()
	assert_float((tackler.global_position - start).dot(Vector3(0.0, 0.0, float(m["dir"])))).is_greater(0.5)


func test_the_ball_is_spotted_where_the_pile_ended() -> void:
	var m: Dictionary = await _live_match()
	var carrier: PlayerController = m["carrier"]
	_wrap(m, true)
	for i in 120:
		_match.step(STEP)
		if _spots.size() > 0:
			break
	assert_int(_spots.size()).is_equal(1)
	var expected := _match.to_team_yd(LiveBallPort.world_to_yd(carrier.global_position, _match.setup.arena).y,
			_match.offense_team)
	assert_float(_spots[0][0]).is_equal_approx(expected, 0.05)


func test_a_dominant_tackler_stops_the_carrier_on_the_spot() -> void:
	var m: Dictionary = await _live_match()
	var carrier: PlayerController = m["carrier"]
	var at := carrier.global_position
	_wrap(m, false)
	assert_int(_starts.size()).is_equal(0)
	assert_bool(_match.tackle.is_fighting(carrier)).is_false()
	_match.step(STEP)
	assert_int(_match.get_phase()).is_not_equal(Phase.LIVE)
	assert_float(carrier.global_position.distance_to(at)).is_less(0.01)


func test_a_fight_over_the_goal_line_scores() -> void:
	var m: Dictionary = await _live_match()
	var carrier: PlayerController = m["carrier"]
	var tackler: PlayerController = m["tackler"]
	var scores := []
	_bus.match_scored.connect(func(t: int, k: int, _p: int, _a: int, _b: int) -> void: scores.append([t, k]))
	var goal_z := LiveBallPort.yd_to_world(Vector2(0, _match.to_field_yd(
			_match.setup.arena.field_length_yd, _match.offense_team)), _match.setup.arena).z
	carrier.global_position = Vector3(0.0, carrier.global_position.y, goal_z - 0.4 * float(m["dir"]))
	tackler.global_position = carrier.global_position + Vector3(0.0, 0.0, 0.8 * float(m["dir"]))
	_wrap(m, true)
	for i in 120:
		_match.step(STEP)
		if _match.get_phase() != Phase.LIVE:
			break
	for i in 5:
		_match.step(STEP)
	assert_int(scores.size()).is_greater_equal(1)
	assert_int(scores[0][1]).is_equal(MatchScore.Kind.TOUCHDOWN)
	assert_bool(carrier.fight_locked or tackler.fight_locked).is_false()


func test_nobody_else_can_tackle_during_the_fight() -> void:
	var m: Dictionary = await _live_match()
	_wrap(m, true)
	var other: PlayerController = _match.rosters[1 - _match.offense_team][1]
	assert_int(_match.tackle.attempt_tackle(m["carrier"], _strong(true), other, _strong(false))) \
			.is_equal(Tackle.Outcome.NONE)


func test_a_locked_body_ignores_input() -> void:
	var m: Dictionary = await _live_match()
	var carrier: PlayerController = m["carrier"]
	_wrap(m, true)
	carrier.move_command = Vector3(1.0, 0.0, 0.0)
	var x := carrier.global_position.x
	for i in 5:
		carrier.physics_step(STEP)
	assert_float(carrier.global_position.x).is_equal_approx(x, 0.001)
