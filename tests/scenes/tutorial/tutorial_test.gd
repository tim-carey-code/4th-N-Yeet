# Tests for the playable tutorial (issue #173): the four-drill progression on
# real gameplay paths, skip/exit teardown, the drill menu, and prompt updates.
# The tutorial is stepped by hand (auto_run = false) like the match tests; the
# learner's buttons are pressed through the Input API, and the ball's button
# paths through its input handler, the way the other ball tests do.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const TUTORIAL_SCENE := preload("res://scenes/tutorial/tutorial.tscn")
const STEP := 1.0 / 60.0

var _bus: Node
var _tutorial: Tutorial
var _held: Array[StringName] = []


func before_test() -> void:
	_bus = EventsScript.new()
	_tutorial = TUTORIAL_SCENE.instantiate() as Tutorial
	_tutorial.events = _bus
	_tutorial.auto_run = false
	_tutorial.auto_start = false
	add_child(_tutorial)
	# A perfect catching hand: progression tests should not hinge on catch rolls.
	_tutorial.ball.tuning = _tutorial.ball.tuning.duplicate()
	_tutorial.ball.tuning.catch_base = 1.0


func after_test() -> void:
	get_tree().paused = false
	for action in _held:
		Input.action_release(action)
	_held.clear()
	if is_instance_valid(_tutorial):
		_tutorial.get_parent().remove_child(_tutorial)
		_tutorial.free()
	_bus.free()


# --- Button helpers (the learner's device, polled by the tutorial) ---


func _press(action: StringName) -> void:
	Input.action_press(action)
	if not _held.has(action):
		_held.append(action)


func _release(action: StringName) -> void:
	Input.action_release(action)
	_held.erase(action)


func _tap(action: StringName) -> void:
	_press(action)
	_tutorial.step(STEP)
	_release(action)
	_tutorial.step(STEP)


## Steps until the callback says so (or the cap runs out) and reports whether
## it ever did.
func _wait_until(done: Callable, max_seconds := 20.0) -> bool:
	var steps := roundi(max_seconds / STEP)
	for i in steps:
		if done.call():
			return true
		_tutorial.step(STEP)
	return done.call()


## Steps until the carrier's current move is over (state back to NONE).
func _wait_move_done(carrier: PlayerController) -> void:
	_wait_until(func() -> bool: return carrier.carrier_moves.state == CarrierMoves.State.NONE, 2.0)


func _ball_action(action: StringName, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	_tutorial.ball._unhandled_input(e)


# --- Build and start ---


func test_the_tutorial_builds_four_drills_on_the_real_field() -> void:
	assert_object(_tutorial.field).is_not_null()
	assert_object(_tutorial.ball).is_not_null()
	assert_object(_tutorial.camera).is_not_null()
	assert_int(_tutorial._drills.size()).is_equal(4)
	assert_int(_tutorial.drill_index).is_equal(-1)
	# Before start the prompt shows the intro line.
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_INTRO")


func test_start_opens_drill_1_waiting_for_the_snap() -> void:
	assert_bool(_tutorial.start()).is_true()
	assert_int(_tutorial.drill_index).is_equal(0)
	assert_int(_tutorial._bodies().size()).is_equal(4)
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D1_SNAP")
	# The ball is with the QB behind the line, not live yet.
	assert_object(_tutorial.ball.holder).is_not_null()
	assert_bool(_tutorial.ball.can_throw()).is_false()


func test_tutorial_players_wear_distinct_numbers_within_each_team() -> void:
	_tutorial.start()
	var numbers: Array[int] = []
	for body: PlayerController in _tutorial._bodies():
		var jersey := body.find_child("Gear_Jersey", true, false) as MeshInstance3D
		var material := jersey.material_override as ShaderMaterial
		numbers.append(material.get_shader_parameter("jersey_number"))
	assert_array(numbers).contains_exactly_in_any_order([1, 2, 3, 4])


# --- Full progression through all four drills ---


func test_drill_1_snap_fake_then_catch_advances_to_drill_2() -> void:
	var advanced := [0]
	_tutorial.drill_changed.connect(func(index: int, _total: int) -> void: advanced[0] = index)
	_tutorial.start()
	_tap(&"snap")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D1_FAKE")
	# Pump fake: LB held, tap a receiver button. The ball stays in hand.
	_ball_action(&"pump_fake", true)
	_ball_action(&"pass_1", true)
	_ball_action(&"pass_1", false)
	_ball_action(&"pump_fake", false)
	_tutorial.step(STEP)
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D1_PASS")
	# Tap-lob to receiver 1 and let it fly to the catch.
	_ball_action(&"pass_1", true)
	_ball_action(&"pass_1", false)
	assert_bool(_wait_until(func() -> bool: return _tutorial.ball.state == Ball.State.IN_FLIGHT, 1.0)).is_true()
	assert_bool(_wait_until(func() -> bool: return _tutorial.drill_index == 1, 8.0)).is_true()
	assert_int(advanced[0]).is_equal(1)
	# The drill's bodies are gone; drill 2 has just its carrier.
	assert_int(_tutorial._bodies().size()).is_equal(1)
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D2_JUKE")


func test_an_incomplete_pass_returns_to_the_snap() -> void:
	_tutorial.start()
	_tap(&"snap")
	_ball_action(&"pump_fake", true)
	_ball_action(&"pass_1", true)
	_ball_action(&"pass_1", false)
	_ball_action(&"pump_fake", false)
	# The throw-away always lands incomplete, wherever the receivers stand.
	assert_bool(_tutorial.ball.throw_away()).is_true()
	# The reset hands the ball straight back to the QB: a fresh play, the
	# prompt back on the snap, the fake already done.
	var qb: PlayerController = _tutorial.current_drill._qb
	assert_bool(_wait_until(func() -> bool:
		return str(_tutorial.prompt.task_key()) == "TUT_D1_SNAP", 8.0)).is_true()
	assert_int(_tutorial.ball.state).is_equal(Ball.State.HELD)
	assert_object(_tutorial.ball.holder).is_same(qb)
	assert_bool(_tutorial.ball.can_throw()).is_false()
	_tap(&"snap")
	# The pump fake stays done: straight to the pass task.
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D1_PASS")


func test_drill_2_runs_the_five_carrier_moves() -> void:
	_tutorial.start()
	_skip_to(1)
	var carrier: PlayerController = _tutorial.current_drill._carrier
	assert_object(carrier).is_not_null()	# Run to build speed over the moves' minimum.
	_press(&"move_up")
	assert_bool(_wait_until(func() -> bool: return carrier.get_speed() > 2.5, 3.0)).is_true()
	_tap(&"juke_left")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D2_SPIN")
	# Each move runs for a beat; the next one needs the carrier settled again.
	_wait_move_done(carrier)
	_tap(&"spin")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D2_HURDLE")
	_wait_move_done(carrier)
	_tap(&"jump")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D2_ARM")
	# Wait out the jump, turn back up the field (the run has neared the end
	# wall), and stiff arm at speed.
	_release(&"move_up")
	_press(&"move_down")
	_wait_move_done(carrier)
	assert_bool(_wait_until(func() -> bool: return carrier.is_on_floor() and not carrier.is_airborne(), 3.0)).is_true()
	assert_bool(_wait_until(func() -> bool: return carrier.get_speed() > 2.0, 3.0)).is_true()
	_tap(&"stiff_arm")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D2_TRUCK")
	# The truck needs the stiff-arm cooldown gone, then turbo + stiff arm.
	_press(&"turbo")
	var taps := [0]
	assert_bool(_wait_until(
		func() -> bool:
			taps[0] += 1
			if taps[0] % 20 == 0:
				_tap(&"stiff_arm")
			return _tutorial.drill_index == 2,
		8.0)).is_true()
	_release(&"turbo")
	_release(&"move_down")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D3_RUN")


## A hand-stepped body moves velocity * the step it was given, not the last
## idle frame's wall-clock delta that move_and_slide() falls back on outside a
## physics frame. That fallback made drill 2 run a different distance on every
## run and flake on CI.
func test_a_hand_step_moves_the_carrier_by_its_own_delta() -> void:
	_tutorial.start()
	_skip_to(1)
	var carrier: PlayerController = _tutorial.current_drill._carrier
	_press(&"move_up")
	assert_bool(_wait_until(func() -> bool: return carrier.get_speed() > 2.5, 3.0)).is_true()
	for i in 5:
		var z0 := carrier.global_position.z
		_tutorial.step(STEP)
		assert_float(carrier.global_position.z - z0).is_equal_approx(carrier.velocity.z * STEP, 0.0005)


func test_drill_3_wall_run_then_wall_jump() -> void:
	_tutorial.start()
	_skip_to(2)
	var carrier: PlayerController = _tutorial.current_drill._carrier
	var half_width: float = _tutorial.arena_half_width_m()
	# Diagonal to the wall, then run parallel to it, then jump: the run wants
	# a shallow approach angle and a wall beside the player.
	_press(&"move_left")
	_press(&"move_up")
	assert_bool(_wait_until(func() -> bool: return carrier.global_position.x >= half_width - 0.85, 8.0)).is_true()
	_release(&"move_left")
	# Let the run straighten out along the wall: the wall run refuses a 45
	# degree diagonal as too steep.
	assert_bool(_wait_until(func() -> bool: return carrier.velocity.x < 0.5, 3.0)).is_true()
	assert_bool(_wait_until(func() -> bool: return carrier.get_speed() > carrier.tuning.top_speed_mps * 0.75, 3.0)).is_true()
	_tap(&"jump")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D3_JUMP")
	_tap(&"jump")
	_release(&"move_up")
	assert_int(_tutorial.drill_index).is_equal(3)


func test_drill_4_switch_big_hit_strip_then_tutorial_finishes() -> void:
	var finished := [false]
	_tutorial.tutorial_finished.connect(func() -> void: finished[0] = true)
	_tutorial.start()
	_skip_to(3)
	var runner: PlayerController = _tutorial.current_drill._runner
	assert_object(runner).is_not_null()
	_tap(&"switch_defender")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D4_BIG_HIT")
	# Big hit: turbo held, tackle presses until the carrier is down. Tackle
	# reach is 1.2 yd (~1.1 m), so press only when the defender is that close.
	_press(&"turbo")
	var strip_key := str(&"TUT_D4_STRIP")
	assert_bool(_wait_until(
		func() -> bool:
			if str(_tutorial.prompt.task_key()) == strip_key:
				return true
			if _flat_distance_to_runner() < 1.05:
				_tap(&"tackle")
			return false,
		25.0)).is_true()
	_release(&"turbo")
	# Strip: presses until the ball comes loose, which ends the tutorial.
	var strip_now := func() -> bool:
		if _flat_distance_to_runner() < 1.05:
			_tap(&"strip")
		return _tutorial.is_finished
	assert_bool(_wait_until(strip_now, 25.0)).is_true()
	assert_bool(finished[0]).is_true()
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_DONE")
	# The clean return: after the done delay the tutorial exits by itself.
	assert_bool(_wait_until(func() -> bool: return _tutorial.is_exited, 5.0)).is_true()


func _flat_distance_to_runner() -> float:
	var runner: PlayerController = _tutorial.current_drill._runner
	var chosen: PlayerController = _tutorial.current_drill._human_control.current
	if runner == null or chosen == null:
		return INF
	return Vector2(chosen.global_position.x - runner.global_position.x,
			chosen.global_position.z - runner.global_position.z).length()


## Skips into a drill by index through the real skip path.
func _skip_to(index: int) -> void:
	while _tutorial.drill_index < index:
		_tutorial.skip_drill()
	assert_int(_tutorial.drill_index).is_equal(index)


# --- Skip, exit and the menu ---


func test_skip_tears_the_drill_down_and_advances() -> void:
	_tutorial.start()
	var qb: PlayerController = _tutorial.current_drill._qb
	assert_object(qb).is_not_null()
	_tutorial.skip_drill()
	assert_int(_tutorial.drill_index).is_equal(1)
	assert_bool(is_instance_valid(qb)).is_false()
	assert_int(_tutorial._bodies().size()).is_equal(1)
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D2_JUKE")


func test_skipping_the_last_drill_finishes_the_tutorial() -> void:
	var finished := [false]
	_tutorial.tutorial_finished.connect(func() -> void: finished[0] = true)
	_tutorial.start()
	_skip_to(3)
	_tutorial.skip_drill()
	assert_bool(_tutorial.is_finished).is_true()
	assert_bool(finished[0]).is_true()
	assert_object(_tutorial.current_drill).is_null()


func test_exit_tears_everything_down_and_steps_do_nothing_after() -> void:
	var exited := [false]
	_tutorial.tutorial_exited.connect(func() -> void: exited[0] = true)
	_tutorial.start()
	_tap(&"snap")
	_tutorial.exit_tutorial()
	assert_bool(_tutorial.is_exited).is_true()
	assert_bool(exited[0]).is_true()
	assert_object(_tutorial.current_drill).is_null()
	assert_int(_tutorial._bodies().size()).is_equal(0)
	var index_before := _tutorial.drill_index
	_tutorial.step(STEP)
	assert_int(_tutorial.drill_index).is_equal(index_before)


func test_the_menu_opens_on_pause_and_its_buttons_work() -> void:
	_tutorial.start()
	_tap(&"pause")
	assert_bool(_tutorial.is_menu_open()).is_true()
	var skip_button: Button = _tutorial._menu_layer.get_node(^"Panel/Actions/TUT_MENU_SKIP")
	assert_object(skip_button).is_not_null()
	# A press between ticks is not an edge: no toggle while held.
	skip_button.pressed.emit()
	assert_int(_tutorial.drill_index).is_equal(1)
	assert_bool(_tutorial.is_menu_open()).is_false()
	_tap(&"pause")
	assert_bool(_tutorial.is_menu_open()).is_true()
	var exit_button: Button = _tutorial._menu_layer.get_node(^"Panel/Actions/TUT_MENU_EXIT")
	exit_button.pressed.emit()
	assert_bool(_tutorial.is_exited).is_true()
	assert_bool(_tutorial.is_menu_open()).is_false()


func test_prompts_name_the_current_actions_with_glyph_labels() -> void:
	_tutorial.start()
	assert_str(_tutorial.prompt.label_for(&"snap")).is_not_empty()
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D1_SNAP")
	_tap(&"snap")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D1_FAKE")
	# The fake names two actions, in order: the modifier, then the button.
	assert_str(_tutorial.prompt.label_for(&"pump_fake")).is_not_empty()
	assert_str(_tutorial.prompt.label_for(&"pass_1")).is_not_empty()
	# The label follows the InputService, so prompts show the real binding.
	var service := _tutorial.get_node_or_null(^"/root/InputService")
	assert_object(service).is_not_null()
	var label: String = service.call(&"get_prompt_label", &"pass_1")
	if not label.is_empty():
		assert_str(_tutorial.prompt.label_for(&"pass_1")).is_equal(label)
	# A device or binding change clears the cache and refreshes in place.
	Events.input_device_changed.emit(service.DEVICE_XBOX, 0)
	Events.input_binding_changed.emit(&"pass_1")
	assert_str(String(_tutorial.prompt.task_key())).is_equal("TUT_D1_FAKE")
	assert_str(_tutorial.prompt.label_for(&"pass_1")).is_not_empty()


func test_the_menu_hint_shows_the_pause_glyph_not_the_raw_placeholder() -> void:
	var hint: Label = _tutorial.prompt.get_node(^"MenuHint")
	assert_str(hint.text).is_not_empty()
	assert_bool(hint.text.contains("{action}")).is_false()
	assert_bool(hint.text.contains(_tutorial.prompt.label_for(&"pause"))).is_true()
	# A binding change refreshes the hint in place.
	Events.input_binding_changed.emit(&"pause")
	assert_bool(hint.text.contains("{action}")).is_false()


func test_pause_closes_the_menu_while_the_tree_is_paused() -> void:
	_tutorial.start()
	_tutorial.auto_run = true
	var watcher: Node = _tutorial.get_node(^"PauseWatcher")
	_press(&"pause")
	watcher._physics_process(STEP)
	_release(&"pause")
	watcher._physics_process(STEP)
	assert_bool(_tutorial.is_menu_open()).is_true()
	get_tree().paused = true
	# The paused tree stops the Tutorial but not the watcher.
	assert_bool(_tutorial.can_process()).is_false()
	assert_bool(watcher.can_process()).is_true()
	_press(&"pause")
	watcher._physics_process(STEP)
	_release(&"pause")
	watcher._physics_process(STEP)
	get_tree().paused = false
	assert_bool(_tutorial.is_menu_open()).is_false()


func test_tutorial_players_wear_their_teams_uniform() -> void:
	# Issue #196: the old paint looked for a capsule "Mesh" node and did nothing.
	var kits := _tutorial.setup.uniforms()
	for team in 2:
		var body := _tutorial.spawn_body(team, Vector3(0, 0, 10 * team))
		assert_int(body.find_children("Gear_*", "MeshInstance3D", true, false).size()).is_equal(1)  # the fitted jersey only (#793)
		var jersey := (body.find_child("BodyMesh", true, false) as MeshInstance3D).material_override as ShaderMaterial
		assert_object(jersey.get_shader_parameter("primary_color")).is_equal(kits[team].primary)


func test_the_human_body_gets_a_control_ring_and_the_ai_does_not() -> void:
	var human := _tutorial.spawn_body(0, Vector3(0, 0, 5), true)
	var cpu := _tutorial.spawn_body(1, Vector3(3, 0, 5), false)
	var human_ring := human.get_node("ControlRing") as ControlRing
	var cpu_ring := cpu.get_node("ControlRing") as ControlRing
	human_ring.refresh()
	cpu_ring.refresh()
	assert_bool(human_ring.visible).is_true()
	assert_bool(cpu_ring.visible).is_false()
