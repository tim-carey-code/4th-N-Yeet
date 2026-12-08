# Tests for the InputService autoload (scripts/autoload/input_service.gd).
# Each test uses its own InputService, GameSettings, Events bus and defaults
# files in user://, with test-only action names that are removed again, so it
# never touches the real settings or the real InputMap actions.
extends GdUnitTestSuite

const InputServiceScript := preload("res://scripts/autoload/input_service.gd")
const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")
const INPUT_DEFAULTS_FILE := "user://test_input_defaults.tres"
const SETTINGS_DEFAULTS_FILE := "user://test_input_settings_defaults.tres"
const SETTINGS_FILE := "user://test_input_settings.cfg"

var _input: Node
var _settings: Node
var _bus: Node
var _devices: Array = []
var _bindings_changed: Array[StringName] = []
var _disconnected: Array = []
var _reconnected: Array = []


func before_test() -> void:
	var actions := InputDefaults.new()
	actions.actions = {
		&"t_turbo": {"keyboard": PackedStringArray(["key:Shift"]), "controller": PackedStringArray(["joy_axis:trigger_right+"])},
		&"t_snap": {"keyboard": PackedStringArray(["key:Space"]), "controller": PackedStringArray(["joy_button:a"])},
		&"t_jump": {"keyboard": PackedStringArray(["key:Space"]), "controller": PackedStringArray(["joy_button:a"])},
		&"t_move_left": {"keyboard": PackedStringArray(["key:A"]), "controller": PackedStringArray(["joy_axis:left_x-"]), "deadzone": 0.2},
	}
	ResourceSaver.save(actions, INPUT_DEFAULTS_FILE)
	var defaults := SettingsDefaults.new()
	defaults.values = {&"controls": {&"bindings": "", &"prompt_style": &"auto"}}
	defaults.limits = {&"controls": {&"prompt_style": {"options": [&"auto", &"xbox", &"playstation", &"steam_deck"]}}}
	ResourceSaver.save(defaults, SETTINGS_DEFAULTS_FILE)
	_remove(SETTINGS_FILE)
	_devices.clear()
	_bindings_changed.clear()
	_disconnected.clear()
	_reconnected.clear()
	_bus = EventsScript.new()
	_bus.input_device_changed.connect(func(type: StringName, id: int) -> void: _devices.append([type, id]))
	_bus.input_binding_changed.connect(func(action: StringName) -> void: _bindings_changed.append(action))
	_bus.input_slot_disconnected.connect(func(slot: int, id: int) -> void: _disconnected.append([slot, id]))
	_bus.input_slot_reconnected.connect(func(slot: int, id: int) -> void: _reconnected.append([slot, id]))
	_settings = _make_settings()
	_input = _make_input()
	_bindings_changed.clear()


func after_test() -> void:
	_input.unregister_actions()
	_input.free()
	_settings.free()
	_bus.free()
	_remove(SETTINGS_FILE)
	_remove(INPUT_DEFAULTS_FILE)
	_remove(SETTINGS_DEFAULTS_FILE)


func _remove(path: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _make_settings() -> Node:
	var node: Node = GameSettingsScript.new()
	node.events = _bus
	node.defaults_path = SETTINGS_DEFAULTS_FILE
	node.settings_path = SETTINGS_FILE
	node.load_settings()
	return node


func _make_input() -> Node:
	var node: Node = InputServiceScript.new()
	node.events = _bus
	node.settings = _settings
	node.defaults_path = INPUT_DEFAULTS_FILE
	node.initialize()
	return node


func _key(code: Key, pressed := true) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = pressed
	return e


func _pad_button(button: JoyButton, device := 0) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.device = device
	e.pressed = true
	return e


func _pad_axis(axis: JoyAxis, value: float, device := 0) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	e.device = device
	return e


# --- Defaults and the InputMap ---


func test_actions_come_from_the_defaults_file() -> void:
	assert_array(_input.get_actions()).contains_exactly_in_any_order(
		[&"t_turbo", &"t_snap", &"t_jump", &"t_move_left"])
	assert_array(_input.get_bindings(&"t_turbo", &"keyboard")).contains_exactly(["key:Shift"])
	assert_array(_input.get_bindings(&"t_turbo", &"controller")).contains_exactly(["joy_axis:trigger_right+"])
	assert_bool(_input.is_default(&"t_turbo", &"keyboard")).is_true()


func test_actions_are_registered_in_the_input_map() -> void:
	assert_bool(InputMap.has_action(&"t_turbo")).is_true()
	assert_int(InputMap.action_get_events(&"t_turbo").size()).is_equal(2)
	assert_float(InputMap.action_get_deadzone(&"t_move_left")).is_equal_approx(0.2, 0.001)
	var shift := _key(KEY_SHIFT)
	assert_bool(InputMap.event_is_action(shift, &"t_turbo")).is_true()
	assert_bool(InputMap.event_is_action(_key(KEY_Q), &"t_turbo")).is_false()


func test_input_map_matches_pad_events_from_any_device() -> void:
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 3), &"t_snap")).is_true()
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_B, 3), &"t_snap")).is_false()
	# event_is_action() ignores stick direction, so check is_action_pressed().
	assert_bool(_pad_axis(JOY_AXIS_LEFT_X, -1.0, 2).is_action_pressed(&"t_move_left")).is_true()
	assert_bool(_pad_axis(JOY_AXIS_LEFT_X, 1.0, 2).is_action_pressed(&"t_move_left")).is_false()


func test_shipped_defaults_are_all_valid() -> void:
	var shipped := InputServiceScript.new()
	shipped.events = _bus
	shipped.settings = _settings
	shipped.register_in_input_map = false
	shipped.initialize()
	assert_bool(shipped.has_action(&"snap")).is_true()
	assert_bool(shipped.has_action(&"pass_5")).is_true()
	for action: StringName in shipped.get_actions():
		for kind: StringName in [&"keyboard", &"controller"]:
			assert_bool(shipped.get_default_bindings(action, kind).is_empty()).is_false()
			for binding in shipped.get_default_bindings(action, kind):
				assert_object(InputServiceScript.binding_to_event(binding)).is_not_null()
	shipped.free()


# --- Binding text ---


func test_binding_text_round_trips() -> void:
	for binding in ["key:W", "key:Shift", "key:Space", "key:Escape", "mouse:1", "joy_button:right_shoulder", "joy_axis:left_x-", "joy_axis:trigger_right+"]:
		var event := InputServiceScript.binding_to_event(binding)
		assert_object(event).is_not_null()
		assert_str(InputServiceScript.event_to_binding(event)).is_equal(binding)


func test_bad_binding_text_is_rejected() -> void:
	for binding in ["", "key:", "key:NotAKey", "mouse:0", "mouse:x", "joy_button:nope", "joy_axis:left_x", "joy_axis:nope+", "pad:a"]:
		assert_object(InputServiceScript.binding_to_event(binding)).is_null()


func test_events_that_cannot_be_bound_give_empty_text() -> void:
	assert_str(InputServiceScript.event_to_binding(InputEventMouseMotion.new())).is_equal("")
	assert_str(InputServiceScript.event_to_binding(_pad_axis(JOY_AXIS_LEFT_X, 0.1))).is_equal("")


# --- Rebinding ---


func test_rebind_keyboard_leaves_controller_alone() -> void:
	assert_bool(_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Tab"]))).is_true()
	assert_array(_input.get_bindings(&"t_turbo", &"keyboard")).contains_exactly(["key:Tab"])
	assert_bool(_input.is_default(&"t_turbo", &"controller")).is_true()
	assert_bool(InputMap.event_is_action(_key(KEY_TAB), &"t_turbo")).is_true()
	assert_bool(InputMap.event_is_action(_key(KEY_SHIFT), &"t_turbo")).is_false()
	assert_bool(InputMap.event_is_action(_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0), &"t_turbo")).is_true()
	assert_array(_bindings_changed).contains_exactly([&"t_turbo"])


func test_rebind_controller_leaves_keyboard_alone() -> void:
	_input.set_bindings(&"t_snap", &"controller", PackedStringArray(["joy_button:x"]))
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_X), &"t_snap")).is_true()
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A), &"t_snap")).is_false()
	assert_bool(InputMap.event_is_action(_key(KEY_SPACE), &"t_snap")).is_true()


func test_rebind_to_event_picks_the_list_by_device() -> void:
	assert_bool(_input.rebind_to_event(&"t_jump", _pad_button(JOY_BUTTON_Y))).is_true()
	assert_array(_input.get_bindings(&"t_jump", &"controller")).contains_exactly(["joy_button:y"])
	assert_bool(_input.is_default(&"t_jump", &"keyboard")).is_true()
	assert_bool(_input.rebind_to_event(&"t_jump", _key(KEY_V))).is_true()
	assert_array(_input.get_bindings(&"t_jump", &"keyboard")).contains_exactly(["key:V"])
	assert_bool(_input.rebind_to_event(&"t_jump", InputEventMouseMotion.new())).is_false()


func test_invalid_rebinds_change_nothing() -> void:
	assert_bool(_input.set_bindings(&"nope", &"keyboard", PackedStringArray(["key:A"]))).is_false()
	assert_bool(_input.set_bindings(&"t_turbo", &"gamepad", PackedStringArray(["key:A"]))).is_false()
	assert_bool(_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray())).is_false()
	assert_bool(_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Bogus"]))).is_false()
	# A pad button on the keyboard list is the wrong device.
	assert_bool(_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["joy_button:a"]))).is_false()
	assert_bool(_input.is_default(&"t_turbo", &"keyboard")).is_true()
	assert_array(_bindings_changed).is_empty()
	assert_str(str(_settings.get_value(&"controls", &"bindings"))).is_equal("")


func test_reset_action_and_reset_all() -> void:
	_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Tab"]))
	_input.set_bindings(&"t_turbo", &"controller", PackedStringArray(["joy_button:b"]))
	_input.set_bindings(&"t_snap", &"keyboard", PackedStringArray(["key:V"]))
	_input.reset_action(&"t_turbo", &"keyboard")
	assert_bool(_input.is_default(&"t_turbo", &"keyboard")).is_true()
	assert_bool(_input.is_default(&"t_turbo", &"controller")).is_false()
	assert_bool(InputMap.event_is_action(_key(KEY_SHIFT), &"t_turbo")).is_true()
	_input.reset_all(&"controller")
	assert_bool(_input.is_default(&"t_turbo", &"controller")).is_true()
	assert_bool(_input.is_default(&"t_snap", &"keyboard")).is_false()
	_input.reset_all()
	assert_bool(_input.is_default(&"t_snap", &"keyboard")).is_true()
	assert_str(str(_settings.get_value(&"controls", &"bindings"))).is_equal("")


func test_shared_bindings_are_reported_not_blocked() -> void:
	assert_array(_input.find_conflicts(&"t_snap", &"keyboard", "key:Space")).contains_exactly([&"t_jump"])
	assert_array(_input.find_conflicts(&"t_snap", &"keyboard", "key:Q")).is_empty()
	assert_bool(_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Space"]))).is_true()


# --- Saving through GameSettings ---


func test_bindings_save_and_load_through_game_settings() -> void:
	_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Tab", "key:Q"]))
	_input.set_bindings(&"t_snap", &"controller", PackedStringArray(["joy_button:x"]))
	_settings.flush()
	var settings2 := _make_settings()
	var input2: Node = InputServiceScript.new()
	input2.events = _bus
	input2.settings = settings2
	input2.defaults_path = INPUT_DEFAULTS_FILE
	input2.register_in_input_map = false
	input2.initialize()
	assert_array(input2.get_bindings(&"t_turbo", &"keyboard")).contains_exactly(["key:Tab", "key:Q"])
	assert_array(input2.get_bindings(&"t_snap", &"controller")).contains_exactly(["joy_button:x"])
	assert_bool(input2.is_default(&"t_jump", &"keyboard")).is_true()
	input2.free()
	settings2.free()


func test_only_changes_are_saved() -> void:
	_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Tab"]))
	var saved: Variant = JSON.parse_string(str(_settings.get_value(&"controls", &"bindings")))
	assert_dict(saved).contains_keys(["t_turbo"])
	assert_dict(saved).not_contains_keys(["t_snap", "t_jump"])
	assert_dict(saved["t_turbo"]).contains_keys(["keyboard"])
	assert_dict(saved["t_turbo"]).not_contains_keys(["controller"])


func test_binding_back_to_the_default_is_not_saved() -> void:
	_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Tab"]))
	_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Shift"]))
	assert_str(str(_settings.get_value(&"controls", &"bindings"))).is_equal("")


func test_saved_junk_is_ignored() -> void:
	var junk := {
		"gone_action": {"keyboard": ["key:A"]},
		"t_turbo": {"keyboard": ["key:Bogus"], "controller": ["key:A"]},
		"t_snap": {"keyboard": []},
		"t_jump": {"keyboard": ["key:V"]},
	}
	_settings.set_value(&"controls", &"bindings", JSON.stringify(junk))
	assert_bool(_input.is_default(&"t_turbo", &"keyboard")).is_true()
	assert_bool(_input.is_default(&"t_turbo", &"controller")).is_true()
	assert_bool(_input.is_default(&"t_snap", &"keyboard")).is_true()
	assert_array(_input.get_bindings(&"t_jump", &"keyboard")).contains_exactly(["key:V"])
	_settings.set_value(&"controls", &"bindings", "{not json")
	assert_bool(_input.is_default(&"t_jump", &"keyboard")).is_true()


func test_settings_reset_puts_bindings_back() -> void:
	_input.set_bindings(&"t_turbo", &"keyboard", PackedStringArray(["key:Tab"]))
	_settings.reset_section(&"controls")
	assert_bool(_input.is_default(&"t_turbo", &"keyboard")).is_true()
	assert_bool(InputMap.event_is_action(_key(KEY_SHIFT), &"t_turbo")).is_true()


# --- Devices ---


func test_last_device_changes_and_signals_once() -> void:
	assert_str(_input.get_last_device()).is_equal("keyboard")
	_input.handle_event(_key(KEY_W))
	assert_array(_devices).is_empty()
	_input.handle_event(_pad_button(JOY_BUTTON_A, 2))
	assert_array(_devices).has_size(1)
	assert_str(_devices[0][0]).is_equal("xbox")
	assert_int(_devices[0][1]).is_equal(2)
	_input.handle_event(_pad_button(JOY_BUTTON_B, 2))
	assert_array(_devices).has_size(1)
	_input.handle_event(_key(KEY_W))
	assert_array(_devices).has_size(2)
	assert_str(_devices[1][0]).is_equal("keyboard")
	assert_int(_devices[1][1]).is_equal(-1)


func test_drifting_stick_and_key_release_do_not_switch_device() -> void:
	_input.handle_event(_pad_axis(JOY_AXIS_LEFT_X, 0.1))
	_input.handle_event(_pad_button(JOY_BUTTON_A))
	_input.handle_event(_key(KEY_W, false))
	assert_str(_input.get_last_device()).is_equal("xbox")
	_input.handle_event(_pad_axis(JOY_AXIS_LEFT_X, 0.8))
	assert_array(_devices).has_size(1)
	_input.handle_event(InputEventMouseMotion.new())
	assert_str(_input.get_last_device()).is_equal("xbox")


func test_pad_type_from_name() -> void:
	assert_str(InputServiceScript.device_type_from_name("PS5 Controller")).is_equal("playstation")
	assert_str(InputServiceScript.device_type_from_name("Sony DualSense")).is_equal("playstation")
	assert_str(InputServiceScript.device_type_from_name("Steam Deck Controller")).is_equal("steam_deck")
	assert_str(InputServiceScript.device_type_from_name("Xbox 360 Controller")).is_equal("xbox")
	assert_str(InputServiceScript.device_type_from_name("Some Unknown Pad")).is_equal("xbox")
	# Steam Input on a desktop is not a Deck (decision 0013).
	assert_str(InputServiceScript.device_type_from_name("Steam Virtual Gamepad")).is_equal("xbox")
	assert_str(InputServiceScript.device_type_from_name("Nintendo Switch Pro Controller")).is_equal("xbox")


# --- Glyph style ---


func test_auto_glyph_style_follows_the_device() -> void:
	assert_str(_input.get_glyph_style()).is_equal("keyboard")
	assert_str(_input.get_prompt_label(&"t_turbo")).is_equal("Shift")
	assert_str(_input.get_glyph_id(&"t_turbo")).is_equal("keyboard/shift")
	_input._set_last_device(&"playstation", 0)
	assert_str(_input.get_glyph_style()).is_equal("playstation")
	assert_str(_input.get_prompt_label(&"t_turbo")).is_equal("R2")
	assert_str(_input.get_prompt_label(&"t_snap")).is_equal("Cross")
	assert_str(_input.get_glyph_id(&"t_turbo")).is_equal("playstation/trigger_right")
	_input._set_last_device(&"keyboard", -1)
	assert_str(_input.get_glyph_style()).is_equal("keyboard")
	assert_str(_input.get_controller_style()).is_equal("playstation")


func test_forced_glyph_style_wins_for_controllers_only() -> void:
	_settings.set_value(&"controls", &"prompt_style", &"steam_deck")
	_input._set_last_device(&"xbox", 0)
	assert_str(_input.get_glyph_style()).is_equal("steam_deck")
	assert_str(_input.get_prompt_label(&"t_turbo")).is_equal("R2")
	_input._set_last_device(&"keyboard", -1)
	assert_str(_input.get_glyph_style()).is_equal("keyboard")
	assert_bool(_settings.set_value(&"controls", &"prompt_style", &"nintendo")).is_false()


# --- Player slots ---


func test_slot_without_device_accepts_any_event() -> void:
	assert_bool(_input.is_event_for_slot(_key(KEY_W), 0)).is_true()
	assert_bool(_input.is_event_for_slot(_pad_button(JOY_BUTTON_A, 4), 1)).is_true()
	assert_int(_input.get_slot_for_event(_key(KEY_W))).is_equal(-1)
	assert_bool(_input.has_slot_device(0)).is_false()


func test_slots_filter_events_by_device() -> void:
	_input.assign_device(0, -1)
	_input.assign_device(1, 3)
	_input.assign_device(2, 5)
	assert_bool(_input.is_event_for_slot(_key(KEY_W), 0)).is_true()
	assert_bool(_input.is_event_for_slot(_pad_button(JOY_BUTTON_A, 3), 0)).is_false()
	assert_bool(_input.is_event_for_slot(_pad_button(JOY_BUTTON_A, 3), 1)).is_true()
	assert_bool(_input.is_event_for_slot(_pad_axis(JOY_AXIS_LEFT_X, 1.0, 3), 1)).is_true()
	assert_bool(_input.is_event_for_slot(_pad_button(JOY_BUTTON_A, 5), 1)).is_false()
	assert_bool(_input.is_event_for_slot(_key(KEY_W), 1)).is_false()
	assert_int(_input.get_slot_for_event(_pad_button(JOY_BUTTON_A, 5))).is_equal(2)
	assert_int(_input.get_slot_for_event(_pad_button(JOY_BUTTON_A, 9))).is_equal(-1)
	_input.unassign_slot(1)
	assert_int(_input.get_slot_device(1)).is_equal(InputServiceScript.NO_DEVICE)


# --- Couch co-op actions (decision 0013) ---


func _events_of(action: StringName) -> Array[InputEvent]:
	return InputMap.action_get_events(action)


func test_slot_action_names() -> void:
	assert_str(_input.action_name(0, &"snap")).is_equal("snap")
	assert_str(_input.action_name(1, &"snap")).is_equal("p2_snap")
	assert_str(_input.action_name(2, &"snap")).is_equal("p3_snap")
	assert_str(InputServiceScript.slot_prefix(1)).is_equal("p2_")


func test_unassigned_slots_have_only_plain_actions() -> void:
	assert_bool(InputMap.has_action(&"t_snap")).is_true()
	assert_bool(InputMap.has_action(&"p2_t_snap")).is_false()
	# Single player: any pad and the keyboard work.
	assert_int(_events_of(&"t_snap").size()).is_equal(2)


func test_assigning_a_pad_registers_per_slot_actions_for_that_pad() -> void:
	_input.assign_device(1, 7)
	assert_bool(InputMap.has_action(&"p2_t_snap")).is_true()
	assert_float(InputMap.action_get_deadzone(&"p2_t_move_left")).is_equal_approx(0.2, 0.001)
	var events := _events_of(&"p2_t_snap")
	assert_int(events.size()).is_equal(1)
	assert_object(events[0]).is_instanceof(InputEventJoypadButton)
	assert_int(events[0].device).is_equal(7)
	var axis_events := _events_of(&"p2_t_move_left")
	assert_int(axis_events[0].device).is_equal(7)


func test_two_pads_do_not_share_actions() -> void:
	_input.assign_device(0, 3)
	_input.assign_device(1, 7)
	var p1 := _events_of(&"t_snap")
	assert_int(p1.size()).is_equal(1)
	assert_int(p1[0].device).is_equal(3)
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 7), &"t_snap")).is_false()
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 3), &"t_snap")).is_true()
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 7), &"p2_t_snap")).is_true()
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 3), &"p2_t_snap")).is_false()


func test_keyboard_slot_with_pad_player() -> void:
	_input.assign_device(0, InputServiceScript.KEYBOARD_DEVICE_ID)
	_input.assign_device(1, 4)
	var p1 := _events_of(&"t_snap")
	assert_int(p1.size()).is_equal(1)
	assert_object(p1[0]).is_instanceof(InputEventKey)
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 4), &"t_snap")).is_false()


func test_unassigning_a_slot_removes_its_actions_and_restores_plain_ones() -> void:
	_input.assign_device(0, 3)
	_input.assign_device(1, 7)
	_input.unassign_slot(1)
	_input.unassign_slot(0)
	assert_bool(InputMap.has_action(&"p2_t_snap")).is_false()
	assert_int(_events_of(&"t_snap").size()).is_equal(2)


func test_rebinding_updates_slot_actions() -> void:
	_input.assign_device(1, 7)
	assert_bool(_input.set_bindings(&"t_snap", &"controller", PackedStringArray(["joy_button:x"]))).is_true()
	var events := _events_of(&"p2_t_snap")
	assert_int(events.size()).is_equal(1)
	assert_int(events[0].button_index).is_equal(JOY_BUTTON_X)
	assert_int(events[0].device).is_equal(7)


func test_slot_out_of_range_is_refused() -> void:
	_input.assign_device(InputServiceScript.MAX_SLOTS, 3)
	assert_bool(_input.has_slot_device(InputServiceScript.MAX_SLOTS)).is_false()


func test_second_players_pad_does_not_change_last_device() -> void:
	_input.assign_device(0, 3)
	_input.assign_device(1, 7)
	_devices.clear()
	_input.handle_event(_pad_button(JOY_BUTTON_A, 7))
	assert_array(_devices).is_empty()
	_input.handle_event(_pad_button(JOY_BUTTON_A, 3))
	assert_array(_devices).has_size(1)
	assert_int(_input.get_last_device_id()).is_equal(3)


func test_slot_device_type() -> void:
	_input.assign_device(0, InputServiceScript.KEYBOARD_DEVICE_ID)
	assert_str(_input.get_slot_device_type(0)).is_equal("keyboard")
	assert_str(_input.get_slot_device_type(3)).is_equal(str(_input.get_last_device()))


func test_invalid_device_id_is_refused() -> void:
	_input.assign_device(1, InputServiceScript.NO_DEVICE)
	assert_bool(_input.has_slot_device(1)).is_false()
	assert_bool(InputMap.has_action(&"p2_t_snap")).is_false()


# --- Pad disconnect, reconnect and id reuse (#100) ---


func test_disconnect_emits_signal_reserves_slot_and_clears_stale_events() -> void:
	_input.assign_device(0, 2)
	_input.assign_device(1, 5)
	_input.handle_joy_connection_changed(5, false)
	assert_array(_disconnected).has_size(1)
	assert_int(_disconnected[0][0]).is_equal(1)
	assert_int(_disconnected[0][1]).is_equal(5)
	assert_bool(_input.is_slot_disconnected(1)).is_true()
	assert_array(_input.get_disconnected_slots()).contains_exactly([1])
	assert_bool(_input.has_slot_device(1)).is_false()
	assert_int(_input.get_slot_device(1)).is_equal(InputServiceScript.NO_DEVICE)
	# Action stays registered with zero events so polling never errors and stale id 5 is ignored.
	assert_bool(InputMap.has_action(&"p2_t_snap")).is_true()
	assert_int(_events_of(&"p2_t_snap").size()).is_equal(0)
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 5), &"p2_t_snap")).is_false()
	assert_bool(_input.is_event_for_slot(_pad_button(JOY_BUTTON_A, 5), 1)).is_false()
	assert_int(_input.get_slot_for_event(_pad_button(JOY_BUTTON_A, 5))).is_equal(-1)
	# Slot 0 is untouched.
	assert_int(_input.get_slot_device(0)).is_equal(2)
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 2), &"t_snap")).is_true()


func test_slot_zero_disconnect_does_not_fall_back_to_other_devices() -> void:
	_input.assign_device(0, 2)
	_input.assign_device(1, 5)
	_devices.clear()
	_input.handle_joy_connection_changed(2, false)
	assert_bool(_input.is_slot_disconnected(0)).is_true()
	assert_int(_events_of(&"t_snap").size()).is_equal(0)
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 5), &"t_snap")).is_false()
	assert_bool(InputMap.event_is_action(_key(KEY_SPACE), &"t_snap")).is_false()
	assert_bool(_input.is_event_for_slot(_pad_button(JOY_BUTTON_A, 5), 0)).is_false()
	assert_bool(_input.is_event_for_slot(_key(KEY_SPACE), 0)).is_false()
	# Player 2's pad does not flip slot 0's last-device prompts while slot 0 is unplugged.
	_input.handle_event(_pad_button(JOY_BUTTON_A, 5))
	assert_array(_devices).is_empty()


func test_reconnect_reassigns_reserved_slot_and_rebuilds_actions() -> void:
	_input.assign_device(0, 2)
	_input.assign_device(1, 5)
	_input.handle_joy_connection_changed(5, false)
	_input.handle_joy_connection_changed(9, true)
	assert_array(_reconnected).has_size(1)
	assert_int(_reconnected[0][0]).is_equal(1)
	assert_int(_reconnected[0][1]).is_equal(9)
	assert_bool(_input.is_slot_disconnected(1)).is_false()
	assert_int(_input.get_slot_device(1)).is_equal(9)
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 9), &"p2_t_snap")).is_true()
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 5), &"p2_t_snap")).is_false()


func test_id_reuse_does_not_hijack_reassigned_slot() -> void:
	_input.assign_device(0, 2)
	_input.assign_device(1, 3)
	_input.handle_joy_connection_changed(3, false)
	# Player 2 manually switches to pad 7 while pad 3 is unplugged.
	_input.assign_device(1, 7)
	assert_array(_reconnected).has_size(1)
	assert_int(_reconnected[0][0]).is_equal(1)
	assert_int(_reconnected[0][1]).is_equal(7)
	assert_bool(_input.is_slot_disconnected(1)).is_false()
	# OS plugs another controller in and reuses id 3: slot 1 keeps pad 7.
	_input.handle_joy_connection_changed(3, true)
	assert_int(_input.get_slot_device(1)).is_equal(7)
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 7), &"p2_t_snap")).is_true()
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 3), &"p2_t_snap")).is_false()


func test_id_reuse_prefers_slot_that_held_that_id_and_ignores_active_ids() -> void:
	_input.assign_device(0, 0)
	_input.assign_device(1, 1)
	_input.handle_joy_connection_changed(0, false)
	_input.handle_joy_connection_changed(1, false)
	assert_array(_input.get_disconnected_slots()).contains_exactly([0, 1])
	# Pad 1 returns first: matches slot 1 instead of FIFO slot 0.
	_input.handle_joy_connection_changed(1, true)
	assert_int(_input.get_slot_device(1)).is_equal(1)
	assert_bool(_input.is_slot_disconnected(0)).is_true()
	# Duplicate connect event for already-active pad 1 must not steal it into slot 0.
	_input.handle_joy_connection_changed(1, true)
	assert_bool(_input.is_slot_disconnected(0)).is_true()
	assert_int(_input.get_slot_device(1)).is_equal(1)
	# Next pad connects with a brand new id 4: fills the remaining reserved slot 0.
	_input.handle_joy_connection_changed(4, true)
	assert_int(_input.get_slot_device(0)).is_equal(4)
	assert_bool(_input.is_slot_disconnected(0)).is_false()
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 4), &"t_snap")).is_true()


func test_manual_pick_mode_and_unassign_clear_reservation() -> void:
	_input.auto_reconnect_slots = false
	_input.assign_device(0, 2)
	_input.assign_device(1, 5)
	_input.handle_joy_connection_changed(5, false)
	_input.handle_joy_connection_changed(6, true)
	# With auto-reconnect off, slot 1 stays reserved until the player picks pad 6.
	assert_bool(_input.is_slot_disconnected(1)).is_true()
	assert_array(_reconnected).is_empty()
	_input.assign_device(1, 6)
	assert_bool(_input.is_slot_disconnected(1)).is_false()
	assert_int(_input.get_slot_device(1)).is_equal(6)
	assert_array(_reconnected).has_size(1)
	assert_bool(InputMap.event_is_action(_pad_button(JOY_BUTTON_A, 6), &"p2_t_snap")).is_true()
	# Unassigning a disconnected slot 0 clears its reservation and restores single-player bindings.
	_input.handle_joy_connection_changed(2, false)
	_input.unassign_slot(0)
	assert_bool(_input.is_slot_disconnected(0)).is_false()
	assert_int(_events_of(&"t_snap").size()).is_equal(2)


func test_unassigned_pad_disconnect_is_ignored() -> void:
	_input.handle_joy_connection_changed(8, false)
	assert_array(_disconnected).is_empty()
	assert_array(_input.get_disconnected_slots()).is_empty()
	assert_int(_events_of(&"t_snap").size()).is_equal(2)
