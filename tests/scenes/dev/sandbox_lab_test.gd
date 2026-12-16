# gdUnit4 scene tests for the Dev Sandbox Lab (issue #502).
extends GdUnitTestSuite

const LAB_SCENE := preload("res://scenes/dev/sandbox_lab.tscn")
const MENU_SCENE := preload("res://scenes/menus/main_menu.tscn")


func after_test() -> void:
	Engine.time_scale = 1.0


func _spawn_lab() -> SandboxLab:
	var lab := LAB_SCENE.instantiate() as SandboxLab
	add_child(lab)
	auto_free(lab)
	return lab


func test_scene_loads_with_field_carrier_and_tackle() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	assert_object(lab.get_node_or_null(^"Field")).is_not_null()
	assert_object(lab.get_tackle()).is_not_null()
	var carrier := lab.get_carrier()
	assert_object(carrier).is_not_null()
	assert_bool(carrier.human_controlled).is_true()


func test_slow_mo_slider_updates_and_restores_time_scale_on_exit() -> void:
	var lab := LAB_SCENE.instantiate() as SandboxLab
	add_child(lab)
	await get_tree().process_frame
	var slider := lab.get_slow_mo_slider()
	slider.value = 0.25
	assert_float(Engine.time_scale).is_equal_approx(0.25, 0.001)

	remove_child(lab)
	lab.free()
	assert_float(Engine.time_scale).is_equal_approx(1.0, 0.001)


func test_animation_and_action_trigger() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	var dropdown := lab.get_action_dropdown()
	assert_int(dropdown.item_count).is_greater(10)

	var found_stop := -1
	var found_spin := -1
	var found_big_hit := -1
	var found_throw := -1
	for i in dropdown.item_count:
		var meta := String(dropdown.get_item_metadata(i))
		match meta:
			"clip:Stop": found_stop = i
			"move:spin": found_spin = i
			"action:big_hit": found_big_hit = i
			"action:throw": found_throw = i

	assert_int(found_stop).is_greater_equal(0)
	assert_int(found_spin).is_greater_equal(0)
	assert_int(found_big_hit).is_greater_equal(0)
	assert_int(found_throw).is_greater_equal(0)

	var carrier := lab.get_carrier()
	var visual := carrier.get_node(^"Visual") as PlayerVisual

	dropdown.select(found_stop)
	lab.get_play_button().pressed.emit()
	assert_bool(visual.animation_tree.active).is_false()
	assert_str(String(visual.animation_player.current_animation)).is_equal("Stop")

	dropdown.select(found_spin)
	lab.get_play_button().pressed.emit()
	assert_bool(visual.animation_tree.active).is_true()
	assert_int(carrier.carrier_moves.state).is_equal(CarrierMoves.State.SPIN)

	dropdown.select(found_big_hit)
	lab.get_play_button().pressed.emit()
	assert_int(visual.current_action()).is_equal(PlayerVisual.Action.BIG_HIT)

	dropdown.select(found_throw)
	lab.get_play_button().pressed.emit()
	assert_bool(visual.is_winding_up()).is_true()


func test_tackler_spawner_stationary_and_charging() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame

	# Stationary mode (default)
	assert_bool(lab.is_tackler_charging()).is_false()
	lab.get_spawn_tackler_button().pressed.emit()
	await get_tree().physics_frame
	var stationary_tackler := lab.get_tackler()
	assert_object(stationary_tackler).is_not_null()
	assert_bool(stationary_tackler.human_controlled).is_false()
	assert_vector(stationary_tackler.move_command).is_equal(Vector3.ZERO)

	# Switch to Charging mode and spawn
	lab.get_tackler_mode_button().pressed.emit()
	assert_bool(lab.is_tackler_charging()).is_true()
	var resolved_count := [0]
	lab.get_tackle().tackle_resolved.connect(func(_c: Node3D, _t: Node3D, _o: int) -> void:
		resolved_count[0] += 1)
	# A one-on-one wrap grabs first (Haymaker): the grab counts as the tackle landing.
	lab.get_tackle().grab_started.connect(func(_c: Node3D, _t: Node3D, _w: float) -> void:
		resolved_count[0] += 1)
	lab.get_spawn_tackler_button().pressed.emit()
	await get_tree().physics_frame
	var charging_tackler := lab.get_tackler()
	assert_object(charging_tackler).is_not_null()
	assert_bool(charging_tackler.move_command.length() > 0.5).is_true()

	# Move charging tackler into tackle range and step physics to trigger Tackle.attempt_tackle
	charging_tackler.global_position = lab.get_carrier().global_position + Vector3(0.0, 0.0, 1.0)
	await get_tree().physics_frame
	assert_int(resolved_count[0]).is_greater_equal(1)


func test_yeet_mode_toggle_and_main_menu_dev_lab_button() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	lab.get_yeet_mode_toggle().button_pressed = true
	assert_bool(lab.get_carrier().yeet_active).is_true()
	assert_float(lab.get_carrier().movement.speed_scale).is_greater(1.0)

	var menu := auto_free(MENU_SCENE.instantiate()) as MainMenu
	add_child(menu)
	await get_tree().process_frame
	var dev_btn := menu.get_dev_lab_button()
	assert_object(dev_btn).is_not_null()
	assert_bool(dev_btn.visible).is_equal(OS.is_debug_build())
	var opened := [0]
	menu.dev_lab_handler = func() -> void: opened[0] += 1
	dev_btn.pressed.emit()
	assert_int(opened[0]).is_equal(1)


func test_panel_closed_by_default_and_ignores_ui_input() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	assert_bool(lab.is_panel_open()).is_false()
	assert_bool(lab.get_panel().visible).is_false()
	assert_bool(lab.get_carrier().human_controlled).is_true()
	for c: Control in [lab.get_action_dropdown(), lab.get_slow_mo_slider(), lab.get_infinite_turbo_toggle(), lab.get_play_button()]:
		assert_int(c.focus_mode).is_equal(Control.FOCUS_NONE)
	assert_object(get_viewport().gui_get_focus_owner()).is_null()

	var dropdown := lab.get_action_dropdown()
	var before_idx := dropdown.selected
	var before_slow := lab.get_slow_mo_slider().value
	var before_turbo := lab.get_infinite_turbo_toggle().button_pressed
	for action in [&"ui_down", &"ui_right", &"ui_accept", &"ui_up", &"ui_left"]:
		Input.action_press(action)
		await get_tree().process_frame
		Input.action_release(action)
		await get_tree().process_frame
	assert_int(dropdown.selected).is_equal(before_idx)
	assert_float(lab.get_slow_mo_slider().value).is_equal(before_slow)
	assert_bool(lab.get_infinite_turbo_toggle().button_pressed).is_equal(before_turbo)
	assert_float(Engine.time_scale).is_equal_approx(1.0, 0.001)


func test_panel_toggle_hands_input_between_panel_and_gameplay() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	lab.set_panel_open(true)
	assert_bool(lab.get_panel().visible).is_true()
	assert_bool(lab.get_carrier().human_controlled).is_false()
	assert_object(get_viewport().gui_get_focus_owner()).is_not_null()
	assert_int(lab.get_slow_mo_slider().focus_mode).is_not_equal(Control.FOCUS_NONE)

	lab.set_panel_open(false)
	assert_bool(lab.get_panel().visible).is_false()
	assert_bool(lab.get_carrier().human_controlled).is_true()
	assert_object(get_viewport().gui_get_focus_owner()).is_null()
	assert_int(lab.get_slow_mo_slider().focus_mode).is_equal(Control.FOCUS_NONE)


func test_f1_and_back_button_toggle_panel() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_F1
	key.pressed = true
	lab._unhandled_input(key)
	assert_bool(lab.is_panel_open()).is_true()
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_BACK
	pad.pressed = true
	lab._unhandled_input(pad)
	assert_bool(lab.is_panel_open()).is_false()


# Throw Practice / infinite ball (dev lab).

func _press(action: StringName, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)


func test_throw_practice_is_on_by_default_with_ball_and_receivers() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	assert_bool(lab.is_throw_practice()).is_true()
	assert_bool(lab.get_throw_practice_toggle().button_pressed).is_true()
	var ball := lab.get_ball()
	assert_object(ball).is_not_null()
	assert_int(ball.state).is_equal(Ball.State.HELD)
	assert_object(ball.holder).is_same(lab.get_carrier())
	assert_object(lab.get_carrier().ball).is_same(ball)
	assert_int(lab.get_receivers().size()).is_equal(3)
	assert_int(ball.receivers_by_slot.size()).is_equal(3)


func test_real_throw_then_fresh_ball_and_old_ball_cleaned_up() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	var first := lab.get_ball()
	assert_bool(first.throw_to_slot(1, false)).is_true()
	# Windup, then release into flight on the real throw path.
	for i in 40:
		await get_tree().physics_frame
	assert_bool(first.state == Ball.State.IN_FLIGHT or first.state == Ball.State.HELD).is_true()
	# Fresh ball arrives after the refill delay.
	for i in 90:
		await get_tree().physics_frame
	var second := lab.get_ball()
	assert_object(second).is_not_same(first)
	assert_int(second.state).is_equal(Ball.State.HELD)
	assert_object(second.holder).is_same(lab.get_carrier())
	assert_int(lab.get_spent_ball_count()).is_equal(1)
	# The spent ball is freed after its lifetime.
	for i in 330:
		await get_tree().physics_frame
	assert_int(lab.get_spent_ball_count()).is_equal(0)
	assert_bool(is_instance_valid(first)).is_false()


func test_spent_balls_are_capped() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	for i in 8:
		lab.get_ball().throw_to_slot(0, true)
		for t in 60:
			await get_tree().physics_frame
	assert_int(lab.get_spent_ball_count()).is_less_equal(SandboxLab.MAX_SPENT_BALLS)


func test_toggle_off_removes_ball_and_receivers() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	lab.get_throw_practice_toggle().button_pressed = false
	assert_bool(lab.is_throw_practice()).is_false()
	assert_object(lab.get_ball()).is_null()
	assert_object(lab.get_carrier().ball).is_null()
	assert_int(lab.get_receivers().size()).is_equal(0)
	lab.get_throw_practice_toggle().button_pressed = true
	assert_object(lab.get_ball()).is_not_null()


func test_panel_open_blocks_passes() -> void:
	var lab := _spawn_lab()
	await get_tree().process_frame
	lab.set_panel_open(true)
	assert_bool(lab.get_ball().forward_passes_disabled).is_true()
	assert_bool(lab.get_ball().throw_to_slot(0, false)).is_false()
	lab.set_panel_open(false)
	assert_bool(lab.get_ball().forward_passes_disabled).is_false()
