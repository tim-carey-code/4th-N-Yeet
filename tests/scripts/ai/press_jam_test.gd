# Tests for PressJam: a man defender lined up on his receiver at the snap jams him.
extends GdUnitTestSuite

const STEP := 1.0 / 60.0
const ATTACK := Vector3(0, 0, 1)

var _jam: PressJam
var _nodes: Array = []


func before_test() -> void:
	_jam = PressJam.new()
	_jam.tuning = _jam.tuning.duplicate()
	_jam.tuning.press_chance = 1.0
	_jam.tuning.cpu_escape_chance = 0.0
	_jam.seed_rng(7)


func after_test() -> void:
	_jam.reset()
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _body(z: float, x := 0.0) -> PlayerController:
	var b := PlayerController.new()
	b.mode_tuning = null
	b.human_controlled = false
	b.set_physics_process(false)
	add_child(b)
	b.global_position = Vector3(x, 0, z)
	_nodes.append(b)
	return b


func _go(pairs: Array) -> void:
	_jam.plan(pairs, ATTACK)
	# Planning steps a defender up; the tests that place him by hand keep that spot.
	_jam.start(pairs, ATTACK)


func _pair(gap: float) -> Array:
	var r := _body(0.0)
	var d := _body(gap)
	return [{"defender": d, "receiver": r}, d, r]


func test_press_jams_a_receiver_in_range() -> void:
	var p := _pair(0.75)
	_go([p[0]])
	assert_bool(_jam.is_jammed(p[2])).is_true()
	_jam.step(STEP)
	assert_float((p[2] as PlayerController).movement.hold_scale).is_equal(_jam.tuning.receiver_speed_scale)
	assert_bool(_jam.holds_defender(p[1])).is_true()


func test_planning_steps_the_defender_up_on_the_receiver() -> void:
	var p := _pair(4.0)
	_jam.plan([p[0]], ATTACK)
	var gap := (p[1] as PlayerController).global_position - (p[2] as PlayerController).global_position
	assert_float(gap.z).is_equal_approx(_jam.tuning.press_gap_m, 0.01)
	_jam.start([p[0]], ATTACK)
	assert_bool(_jam.is_jammed(p[2])).is_true()


func test_out_of_range_or_behind_never_jams() -> void:
	var far := _pair(12.0)
	var behind := _pair(-1.0)
	_go([far[0], behind[0]])
	assert_bool(_jam.is_jammed(far[2])).is_false()
	assert_bool(_jam.is_jammed(behind[2])).is_false()


func test_press_chance_zero_never_jams() -> void:
	_jam.tuning.press_chance = 0.0
	var p := _pair(0.75)
	_go([p[0]])
	assert_bool(_jam.is_jammed(p[2])).is_false()


func test_human_defender_never_presses() -> void:
	var p := _pair(0.75)
	(p[1] as PlayerController).human_controlled = true
	_go([p[0]])
	assert_bool(_jam.is_jammed(p[2])).is_false()


func test_jam_ends_and_frees_the_receiver() -> void:
	var p := _pair(0.75)
	var ended: Array = []
	_jam.jam_ended.connect(func(_d, _r, beaten: bool) -> void: ended.append(beaten))
	_go([p[0]])
	for i in 120:
		_jam.step(STEP)
	assert_bool(_jam.is_jammed(p[2])).is_false()
	assert_array(ended).is_equal([false])
	assert_float((p[2] as PlayerController).movement.hold_scale).is_equal(1.0)


func test_receiver_is_shoved_sideways() -> void:
	var p := _pair(0.75)
	(p[2] as PlayerController).global_position.x = 0.2
	_go([p[0]])
	for i in 120:
		_jam.step(STEP)
	assert_float(absf((p[2] as PlayerController).global_position.x - 0.2)).is_greater(0.2)


func test_mashing_breaks_free_and_stalls_the_defender() -> void:
	var p := _pair(0.75)
	var ended: Array = []
	_jam.jam_ended.connect(func(_d, _r, beaten: bool) -> void: ended.append(beaten))
	_go([p[0]])
	_jam.mash(p[2])
	_jam.mash(p[2])
	_jam.step(STEP)
	assert_array(ended).is_equal([true])
	assert_bool(_jam.holds_defender(p[1])).is_true()
	for i in 60:
		_jam.step(STEP)
	assert_bool(_jam.holds_defender(p[1])).is_false()


func test_stronger_defender_holds_longer() -> void:
	var p := _pair(0.75)
	var weak := PlayerData.new()
	weak.strength = 40
	weak.agility = 40
	var strong := PlayerData.new()
	strong.strength = 99
	strong.coverage = 99
	(p[2] as PlayerController).player_data = weak
	(p[1] as PlayerController).player_data = strong
	var long_hold := _jam.hold_seconds(p[1], p[2])
	(p[2] as PlayerController).player_data = strong
	(p[1] as PlayerController).player_data = weak
	assert_float(long_hold).is_greater(_jam.hold_seconds(p[1], p[2]))


func test_roles_are_set_while_jammed_and_cleared_after() -> void:
	var p := _pair(0.75)
	_go([p[0]])
	assert_str(String((p[1] as PlayerController).press_jam_role)).is_equal("defender")
	assert_str(String((p[2] as PlayerController).press_jam_role)).is_equal("receiver")
	for i in 120:
		_jam.step(STEP)
	assert_str(String((p[1] as PlayerController).press_jam_role)).is_equal("")
	assert_str(String((p[2] as PlayerController).press_jam_role)).is_equal("")


func test_human_jam_reports_a_human_receivers_progress() -> void:
	var p := _pair(0.75)
	assert_bool(_jam.human_jam().is_empty()).is_true()
	(p[2] as PlayerController).human_controlled = true
	_go([p[0]])
	assert_float(_jam.human_jam()["progress"]).is_equal(0.0)
	_jam.mash(p[2])
	assert_float(_jam.human_jam()["progress"]).is_equal_approx(1.0 / _jam.tuning.escape_presses, 0.001)
