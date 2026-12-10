# Tests for TeamControllerSlot and HumanControl.input_slot (issue #356): each team
# binds to its own input slot or to the CPU, and nothing is shared between them.
extends GdUnitTestSuite

var _home: Array = []
var _away: Array = []
var _ball: Ball
var _added_actions: Array[StringName] = []


func before_test() -> void:
	_home = _make_roster(0.0)
	_away = _make_roster(100.0)
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)


func after_test() -> void:
	for n in _home + _away + [_ball]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	for action in _added_actions:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
	_added_actions.clear()


func _make_roster(base_x: float) -> Array:
	var out: Array = []
	for i in 4:
		var b := PlayerController.new()
		b.human_controlled = false
		b.add_child(BallCatcher.new())
		add_child(b)
		b.global_position = Vector3(base_x + i * 10.0, 0, 0)
		out.append(b)
	return out


func _human_count(roster: Array) -> int:
	return roster.filter(func(b: PlayerController) -> bool: return b.human_controlled).size()


func _loose_ball_at(x: float) -> void:
	_ball.state = Ball.State.LOOSE
	_ball.holder = null
	_ball.global_position = Vector3(x, 0, 0)


func _throw_landing_at(landing_x: float) -> void:
	_ball.global_position = Vector3(0, 0, 0)
	_ball._start_flight(Vector3(0, 1, 0), Vector3(landing_x, 4.9, 0), 9.8, 1.0, null)
	_ball.state = Ball.State.IN_FLIGHT


func _press(action: StringName, down: bool) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
		_added_actions.append(action)
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)


# --- two human slots stay apart -------------------------------------------

func test_two_human_teams_each_play_one_body_of_their_own_roster() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	_loose_ball_at(31.0)
	var home_pick := slots[0].choose_and_apply(_ball, _home)
	_loose_ball_at(131.0)
	var away_pick := slots[1].choose_and_apply(_ball, _away)
	assert_object(home_pick).is_same(_home[3])
	assert_object(away_pick).is_same(_away[3])
	assert_int(_human_count(_home)).is_equal(1)
	assert_int(_human_count(_away)).is_equal(1)
	assert_bool(_home[3].human_controlled).is_true()
	assert_bool(_away[3].human_controlled).is_true()


func test_releasing_one_team_leaves_the_other_teams_human_alone() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	_loose_ball_at(31.0)
	slots[0].choose_and_apply(_ball, _home)
	_loose_ball_at(131.0)
	slots[1].choose_and_apply(_ball, _away)
	slots[0].release(_home)
	assert_int(_human_count(_home)).is_equal(0)
	assert_int(_human_count(_away)).is_equal(1)
	assert_object(slots[0].control.current).is_null()
	assert_object(slots[1].control.current).is_not_null()


func test_each_slots_switch_state_is_its_own() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	_press(&"switch_defender", true)
	_press(&"p2_switch_defender", false)
	assert_bool(slots[0].read_switch_edge()).is_true()
	assert_bool(slots[1].read_switch_edge()).is_false()
	# Held: no second edge for slot 0.
	assert_bool(slots[0].read_switch_edge()).is_false()
	_press(&"switch_defender", false)
	_press(&"p2_switch_defender", true)
	assert_bool(slots[0].read_switch_edge()).is_false()
	assert_bool(slots[1].read_switch_edge()).is_true()
	assert_bool(slots[1].read_switch_edge()).is_false()
	_press(&"p2_switch_defender", false)


func test_a_cpu_slot_reads_no_switch_even_when_a_button_is_down() -> void:
	var slots := TeamControllerSlot.bindings(0, TeamControllerSlot.CPU, 3.0)
	_press(&"switch_defender", true)
	_press(&"p2_switch_defender", true)
	assert_bool(slots[1].read_switch_edge()).is_false()
	_press(&"switch_defender", false)
	_press(&"p2_switch_defender", false)


func test_the_landing_spot_switch_works_per_slot_without_colliding() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	# Team 1 throws toward x=20, then the home team (defending) switches to the
	# man nearest where it comes down; the away QB keeps the stick on his side.
	_ball.team = 1
	_throw_landing_at(20.0)
	slots[1].control.current = _away[0]
	var home_pick := slots[0].choose_and_apply(_ball, _home, true)
	var away_pick := slots[1].choose_and_apply(_ball, _away)
	assert_object(home_pick).is_same(_home[2])
	assert_object(away_pick).is_same(_away[0])
	assert_bool(_home[2].human_controlled).is_true()
	assert_bool(_away[0].human_controlled).is_true()
	assert_int(_human_count(_home)).is_equal(1)
	assert_int(_human_count(_away)).is_equal(1)


# --- input is not shared ---------------------------------------------------

func test_each_slot_has_its_own_input_buffer() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	assert_object(slots[0].input).is_not_null()
	assert_object(slots[1].input).is_not_null()
	assert_object(slots[0].input).is_not_same(slots[1].input)
	slots[0].input.remember(&"tackle", 1.0)
	assert_str(String(slots[0].input.action)).is_equal("tackle")
	assert_str(String(slots[1].input.action)).is_equal("")


func test_bind_roster_gives_each_body_its_own_teams_buffer_and_prefix() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	slots[0].bind_roster(_home)
	slots[1].bind_roster(_away)
	for b: PlayerController in _home:
		assert_object(b.gameplay_input).is_same(slots[0].input)
		assert_str(b.action_prefix).is_equal("")
	for b: PlayerController in _away:
		assert_object(b.gameplay_input).is_same(slots[1].input)
		assert_str(b.action_prefix).is_equal("p2_")


func test_action_names_follow_the_slot() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	assert_str(String(slots[0].action(&"snap"))).is_equal("snap")
	assert_str(String(slots[1].action(&"snap"))).is_equal("p2_snap")
	assert_str(String(TeamControllerSlot.new(1, 3).action(&"snap"))).is_equal("p4_snap")


func test_a_chosen_body_reads_its_humans_slot() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	_loose_ball_at(131.0)
	slots[1].choose_and_apply(_ball, _away)
	assert_str(_away[3].action_prefix).is_equal("p2_")
	assert_str(_home[3].action_prefix).is_equal("")


# --- CPU and mixed setups --------------------------------------------------

func test_human_home_against_a_cpu_away() -> void:
	var slots := TeamControllerSlot.bindings(0, TeamControllerSlot.CPU, 3.0)
	assert_bool(slots[0].is_human()).is_true()
	assert_bool(slots[1].is_human()).is_false()
	slots[0].bind_roster(_home)
	slots[1].bind_roster(_away)
	_loose_ball_at(31.0)
	slots[0].choose_and_apply(_ball, _home)
	assert_object(slots[1].choose_and_apply(_ball, _away)).is_null()
	assert_int(_human_count(_home)).is_equal(1)
	assert_int(_human_count(_away)).is_equal(0)
	for b: PlayerController in _away:
		assert_object(b.gameplay_input).is_null()
		assert_str(b.action_prefix).is_equal("")


func test_cpu_home_against_a_human_away_on_slot_two() -> void:
	var slots := TeamControllerSlot.bindings(TeamControllerSlot.CPU, 1, 3.0)
	slots[0].bind_roster(_home)
	slots[1].bind_roster(_away)
	_loose_ball_at(131.0)
	slots[1].choose_and_apply(_ball, _away)
	assert_int(_human_count(_home)).is_equal(0)
	assert_int(_human_count(_away)).is_equal(1)
	assert_object(slots[0].control).is_null()
	assert_object(slots[0].input).is_null()


func test_cpu_versus_cpu_has_no_human() -> void:
	var slots := TeamControllerSlot.bindings()
	for s in slots:
		assert_bool(s.is_human()).is_false()
		assert_object(s.cycle_and_apply(_home)).is_null()
		s.release(_home)
		s.sample_input([&"snap"])
	assert_int(_human_count(_home)).is_equal(0)
	assert_int(_human_count(_away)).is_equal(0)


func test_bind_roster_clears_a_body_that_was_human() -> void:
	var cpu := TeamControllerSlot.new(0, TeamControllerSlot.CPU)
	_home[1].human_controlled = true
	_home[1].gameplay_input = GameplayInputBuffer.new()
	_home[1].action_prefix = "p2_"
	cpu.bind_roster(_home)
	assert_bool(_home[1].human_controlled).is_false()
	assert_object(_home[1].gameplay_input).is_null()
	assert_str(_home[1].action_prefix).is_equal("")


func test_cycle_walks_one_teams_defenders_only() -> void:
	var slots := TeamControllerSlot.bindings(0, 1, 3.0)
	var first := slots[0].cycle_and_apply(_home)
	var second := slots[0].cycle_and_apply(_home)
	assert_object(first).is_same(_home[0])
	assert_object(second).is_same(_home[1])
	assert_object(slots[1].control.current).is_null()
	assert_int(_human_count(_away)).is_equal(0)


# --- refusing bad bindings -------------------------------------------------

func test_both_teams_cannot_share_an_input_slot() -> void:
	var slots := TeamControllerSlot.bindings(1, 1, 3.0)
	assert_int(slots[0].input_slot).is_equal(1)
	assert_int(slots[1].input_slot).is_equal(TeamControllerSlot.CPU)
	assert_bool(slots[1].is_human()).is_false()
	assert_error(func() -> void: TeamControllerSlot.bindings(1, 1, 3.0)) \
			.is_push_error("TeamControllerSlot: both teams cannot share input slot 1; team 1 plays as CPU")


func test_a_slot_out_of_range_plays_as_cpu() -> void:
	var slots := TeamControllerSlot.bindings(0, InputService.MAX_SLOTS, 3.0)
	assert_bool(slots[0].is_human()).is_true()
	assert_bool(slots[1].is_human()).is_false()
	assert_error(func() -> void: TeamControllerSlot.bindings(-5, 0, 3.0)) \
			.is_push_error("TeamControllerSlot: input slot -5 is out of range (0 to 3); team 0 plays as CPU")


# --- HumanControl.input_slot ----------------------------------------------

func test_human_control_defaults_to_slot_zero_and_the_plain_action_names() -> void:
	var hc := HumanControl.new(0, 3.0)
	assert_int(hc.input_slot).is_equal(0)
	hc.apply(_home[2], _home)
	assert_str(_home[2].action_prefix).is_equal("")


func test_human_control_apply_points_the_chosen_body_at_its_slot() -> void:
	var hc := HumanControl.new(1, 3.0, 1)
	hc.apply(_away[2], _away)
	assert_str(_away[2].action_prefix).is_equal("p2_")
	assert_bool(_away[2].human_controlled).is_true()
