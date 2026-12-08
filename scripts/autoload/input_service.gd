extends Node
## Input devices, prompt glyphs and rebinding (autoload "InputService").
##
## What it does (docs/gdd/14, 05 and 12):
## - Registers every gameplay action in Godot's InputMap from
##   data/input/default_bindings.tres, so gameplay reads the normal Input API
##   (Input.get_vector("move_left", ...), event.is_action_pressed("snap")).
## - Tracks the last-used device and emits Events.input_device_changed.
## - Picks the prompt glyph style: automatic from the last controller, or
##   forced by the controls/prompt_style setting.
## - Lets the player rebind any action, separately for keyboard and for
##   controller, and reset to defaults. Only changes from the defaults are
##   saved, as one JSON text in GameSettings (controls/bindings), so a changed
##   default reaches every player who never touched that action.
## - Keeps a table of player slot -> device for local couch co-op (decision
##   0013). A slot with a device gets its own actions: slot 0 keeps the plain
##   names ("move_left"), slot 1 gets "p2_move_left", slot 2 "p3_...", and so on.
##   Each one only hears its own device, so Input.get_vector() polling works
##   per player. Use action_name(slot, action) to build the name.
##
## Bindings are text such as "key:W" or "joy_button:a" (see InputDefaults).
## With no slot device assigned (single player), binding events are registered
## for every device (device -1), so any pad works. Once a slot has a device, its
## actions only get that device's bindings (a pad slot gets controller bindings
## with the pad's id; a keyboard slot gets keyboard bindings). One keyboard slot
## at most: two players cannot share the keyboard.
##
## Startup order: GameSettings loads first. Systems that show prompts read
## get_glyph_style() in their own _ready(), then listen to
## Events.input_device_changed, Events.input_binding_changed and
## Events.setting_changed.

const DEFAULTS_PATH := "res://data/input/default_bindings.tres"
const SETTINGS_SECTION := &"controls"
const BINDINGS_KEY := &"bindings"
const PROMPT_STYLE_KEY := &"prompt_style"
const EventsBus := preload("res://scripts/autoload/events.gd")
const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")

const KEYBOARD := &"keyboard"
const CONTROLLER := &"controller"
## Device type names, used by the signal, the glyph styles and slot tables.
const DEVICE_KEYBOARD := &"keyboard"
const DEVICE_XBOX := &"xbox"
const DEVICE_PLAYSTATION := &"playstation"
const DEVICE_STEAM_DECK := &"steam_deck"
## Prompt style values (the setting also allows "auto").
const STYLE_AUTO := &"auto"
## Device id used for the keyboard and mouse in the slot table.
const KEYBOARD_DEVICE_ID := -1
const NO_DEVICE := -2
## Slots above 0 prefix their action names: slot 1 is "p2_", slot 2 is "p3_".
const MAX_SLOTS := 4
## A stick must move this far before it counts as the player using a pad,
## so drift does not flip the prompts.
const AXIS_ACTIVITY := 0.5

## Gamepad button names to Godot's JoyButton values.
const JOY_BUTTONS := {
	&"a": JOY_BUTTON_A, &"b": JOY_BUTTON_B, &"x": JOY_BUTTON_X, &"y": JOY_BUTTON_Y,
	&"back": JOY_BUTTON_BACK, &"guide": JOY_BUTTON_GUIDE, &"start": JOY_BUTTON_START,
	&"left_stick": JOY_BUTTON_LEFT_STICK, &"right_stick": JOY_BUTTON_RIGHT_STICK,
	&"left_shoulder": JOY_BUTTON_LEFT_SHOULDER, &"right_shoulder": JOY_BUTTON_RIGHT_SHOULDER,
	&"dpad_up": JOY_BUTTON_DPAD_UP, &"dpad_down": JOY_BUTTON_DPAD_DOWN,
	&"dpad_left": JOY_BUTTON_DPAD_LEFT, &"dpad_right": JOY_BUTTON_DPAD_RIGHT,
}
## Gamepad axis names to Godot's JoyAxis values.
const JOY_AXES := {
	&"left_x": JOY_AXIS_LEFT_X, &"left_y": JOY_AXIS_LEFT_Y,
	&"right_x": JOY_AXIS_RIGHT_X, &"right_y": JOY_AXIS_RIGHT_Y,
	&"trigger_left": JOY_AXIS_TRIGGER_LEFT, &"trigger_right": JOY_AXIS_TRIGGER_RIGHT,
}
## Short prompt text per style, for text fallbacks until glyph art exists.
## Anything not listed shows its binding name.
const CONTROLLER_LABELS := {
	DEVICE_XBOX: {
		&"a": "A", &"b": "B", &"x": "X", &"y": "Y", &"back": "View", &"start": "Menu",
		&"left_shoulder": "LB", &"right_shoulder": "RB", &"left_stick": "LS", &"right_stick": "RS",
		&"trigger_left": "LT", &"trigger_right": "RT",
	},
	DEVICE_PLAYSTATION: {
		&"a": "Cross", &"b": "Circle", &"x": "Square", &"y": "Triangle", &"back": "Create", &"start": "Options",
		&"left_shoulder": "L1", &"right_shoulder": "R1", &"left_stick": "L3", &"right_stick": "R3",
		&"trigger_left": "L2", &"trigger_right": "R2",
	},
	DEVICE_STEAM_DECK: {
		&"a": "A", &"b": "B", &"x": "X", &"y": "Y", &"back": "View", &"start": "Menu",
		&"left_shoulder": "L1", &"right_shoulder": "R1", &"left_stick": "L3", &"right_stick": "R3",
		&"trigger_left": "L2", &"trigger_right": "R2",
	},
}

var defaults_path: String = DEFAULTS_PATH
## The bus to emit on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
## The settings node. Null means the GameSettings autoload; tests pass their own.
var settings: GameSettingsScript = null
## When false, actions are not put in the InputMap and no events are read
## (tests that must not touch the global InputMap).
var register_in_input_map := true
## When true, a newly connected pad automatically reclaims a reserved
## (disconnected) slot. Set false while a controller-picker UI lets the player
## choose which slot gets the pad via assign_device().
var auto_reconnect_slots := true

var _defaults: Dictionary = {}
## action -> { kind -> PackedStringArray }; only what differs from the defaults.
var _overrides: Dictionary = {}
var _last_device := DEVICE_KEYBOARD
var _last_device_id := KEYBOARD_DEVICE_ID
## Last gamepad type seen, so prompts can return to it after a keyboard press.
var _last_controller_type := DEVICE_XBOX
## slot -> device id (KEYBOARD_DEVICE_ID or a joypad id).
var _slot_devices: Dictionary = {}
## Reserved slots whose assigned pad was unplugged, in disconnect order.
var _disconnected_slots: Array[int] = []
## slot -> last joypad device id held before disconnect, used to prefer the
## same slot if the OS hands back the same id on reconnect.
var _disconnected_last_device: Dictionary = {}
var _registered: Array[StringName] = []
var _writing := false
var _initialized := false


func _ready() -> void:
	initialize()


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(handle_joy_connection_changed):
		Input.joy_connection_changed.disconnect(handle_joy_connection_changed)
	unregister_actions()


func _input(event: InputEvent) -> void:
	handle_event(event)


## Loads the defaults and the player's bindings and registers the actions.
## Called from _ready(); tests call it directly on a node outside the tree.
func initialize() -> void:
	_load_defaults()
	if not _initialized:
		_initialized = true
		_bus().setting_changed.connect(_on_setting_changed)
		_bus().settings_reloaded.connect(reload_bindings)
		if not Input.joy_connection_changed.is_connected(handle_joy_connection_changed):
			Input.joy_connection_changed.connect(handle_joy_connection_changed)
	reload_bindings()


## Reads the saved bindings again and applies them to every action.
func reload_bindings() -> void:
	_overrides = _parse_overrides(str(_settings().get_value(SETTINGS_SECTION, BINDINGS_KEY)))
	for action: StringName in _defaults:
		_apply_action(action)
		_bus().input_binding_changed.emit(action)


## Takes the actions out of the InputMap again (tests, and when the node leaves the tree).
func unregister_actions() -> void:
	for action in _registered:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
	_registered.clear()


# --- Actions and bindings ---


func has_action(action: StringName) -> bool:
	return _defaults.has(action)


func get_actions() -> Array[StringName]:
	var out: Array[StringName] = []
	for action: StringName in _defaults:
		out.append(action)
	return out


## The bindings now in effect for an action and device kind (KEYBOARD or CONTROLLER).
func get_bindings(action: StringName, kind: StringName) -> PackedStringArray:
	if not _valid(action, kind):
		return PackedStringArray()
	if _overrides.has(action) and (_overrides[action] as Dictionary).has(kind):
		return _overrides[action][kind]
	return get_default_bindings(action, kind)


func get_default_bindings(action: StringName, kind: StringName) -> PackedStringArray:
	if not _valid(action, kind):
		return PackedStringArray()
	return PackedStringArray((_defaults[action] as Dictionary).get(kind, PackedStringArray()))


func is_default(action: StringName, kind: StringName) -> bool:
	return get_bindings(action, kind) == get_default_bindings(action, kind)


## Replaces all bindings of one kind for an action. Returns false (and changes
## nothing) for an unknown action or kind, an empty list, or a binding that is
## not valid text or is on the wrong kind of device (a key on the controller list).
func set_bindings(action: StringName, kind: StringName, bindings: PackedStringArray) -> bool:
	if not _valid(action, kind) or bindings.is_empty():
		push_error("InputService: cannot bind %s/%s to %s" % [action, kind, bindings])
		return false
	for binding in bindings:
		var event := binding_to_event(binding)
		if event == null or kind_of_event(event) != kind:
			push_error("InputService: %s is not a valid %s binding" % [binding, kind])
			return false
	if bindings == get_default_bindings(action, kind):
		_clear_override(action, kind)
	else:
		if not _overrides.has(action):
			_overrides[action] = {}
		_overrides[action][kind] = bindings
	_changed(action)
	return true


## For a rebind screen: binds the action to the event the player just pressed,
## on the list that fits the event (key or mouse is keyboard, pad is controller).
## Returns false for an event that cannot be bound, such as a mouse move.
func rebind_to_event(action: StringName, event: InputEvent) -> bool:
	var binding := event_to_binding(event)
	if binding == "" or not has_action(action):
		return false
	return set_bindings(action, kind_of_event(event), PackedStringArray([binding]))


## Puts one device kind of an action back to its default.
func reset_action(action: StringName, kind: StringName) -> void:
	if not _valid(action, kind):
		return
	_clear_override(action, kind)
	_changed(action)


## Puts everything of one device kind back to defaults, or both when kind is empty.
func reset_all(kind: StringName = &"") -> void:
	for action: StringName in _defaults:
		for k: StringName in [KEYBOARD, CONTROLLER]:
			if kind == &"" or kind == k:
				_clear_override(action, k)
		_apply_action(action)
		_bus().input_binding_changed.emit(action)
	_save_overrides()


## Other actions that use the same binding on that device kind. Sharing is
## allowed (Space is jump and snap), so the options screen decides whether to warn.
func find_conflicts(action: StringName, kind: StringName, binding: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for other: StringName in _defaults:
		if other != action and binding in get_bindings(other, kind):
			out.append(other)
	return out


# --- Devices ---


## Type of the device used last: keyboard, xbox, playstation or steam_deck.
func get_last_device() -> StringName:
	return _last_device


func get_last_device_id() -> int:
	return _last_device_id


## Looks at an input event and switches the last-used device if it came from
## another one. With couch co-op only slot 0's device counts, so a second
## player's pad does not flip the prompts of the first. (Per-slot prompts:
## get_slot_device_type().) Called for every event by _input(); public so tests can feed events.
func handle_event(event: InputEvent) -> void:
	var type := StringName()
	var device_id := KEYBOARD_DEVICE_ID
	if event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			type = DEVICE_KEYBOARD
	elif event is InputEventJoypadButton:
		if event.is_pressed():
			type = device_type_from_name(Input.get_joy_name(event.device))
			device_id = event.device
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) >= AXIS_ACTIVITY:
			type = device_type_from_name(Input.get_joy_name(event.device))
			device_id = event.device
	if type != &"" and is_event_for_slot(event, 0):
		_set_last_device(type, device_id)


## Guesses the prompt family from a gamepad's name. Unknown pads get Xbox
## prompts (A/B/X/Y layout), the most common. Only "steam deck" gets Deck
## prompts: a desktop player on Steam Input is named "steam virtual gamepad"
## and gets Xbox prompts (decision 0013).
static func device_type_from_name(joy_name: String) -> StringName:
	var lowered := joy_name.to_lower()
	if lowered.contains("steam deck") or lowered.contains("steamdeck"):
		return DEVICE_STEAM_DECK
	for word in ["ps3", "ps4", "ps5", "dualshock", "dualsense", "playstation", "sony"]:
		if lowered.contains(word):
			return DEVICE_PLAYSTATION
	return DEVICE_XBOX


## Gamepad ids currently connected.
func get_connected_pads() -> Array[int]:
	var out: Array[int] = []
	for id in Input.get_connected_joypads():
		out.append(id)
	return out


## Player slot -> device. A slot with no device accepts events from any device
## (single-player). Use KEYBOARD_DEVICE_ID for the keyboard and mouse.
func assign_device(slot: int, device_id: int) -> void:
	if slot < 0 or slot >= MAX_SLOTS:
		push_error("InputService: slot %d is out of range (0 to %d)" % [slot, MAX_SLOTS - 1])
		return
	if device_id < KEYBOARD_DEVICE_ID:
		push_error("InputService: %d is not a device id (use unassign_slot to clear a slot)" % device_id)
		return
	if device_id == KEYBOARD_DEVICE_ID:
		for other: int in _slot_devices:
			if other != slot and _slot_devices[other] == KEYBOARD_DEVICE_ID:
				push_warning("InputService: slots %d and %d both use the keyboard; they will share keys" % [other, slot])
	var was_disconnected := _clear_disconnected(slot)
	_slot_devices[slot] = device_id
	_apply_slots()
	if was_disconnected:
		_bus().input_slot_reconnected.emit(slot, device_id)


func unassign_slot(slot: int) -> void:
	_slot_devices.erase(slot)
	_clear_disconnected(slot)
	_apply_slots()


## Handles a gamepad plug or unplug (connected to Input.joy_connection_changed;
## public so tests can drive disconnect, reconnect and id reuse directly).
func handle_joy_connection_changed(device_id: int, connected: bool) -> void:
	if device_id < 0:
		return
	if not connected:
		var detached: Array[int] = []
		for slot: int in _slot_devices:
			if _slot_devices[slot] == device_id:
				detached.append(slot)
		if detached.is_empty():
			return
		for slot in detached:
			_slot_devices.erase(slot)
			if not _disconnected_slots.has(slot):
				_disconnected_slots.append(slot)
			_disconnected_last_device[slot] = device_id
		_apply_slots()
		for slot in detached:
			_bus().input_slot_disconnected.emit(slot, device_id)
		return
	if not auto_reconnect_slots or _disconnected_slots.is_empty():
		return
	for slot: int in _slot_devices:
		if _slot_devices[slot] == device_id:
			return
	var target_slot := _pick_reconnect_slot(device_id)
	assign_device(target_slot, device_id)


## True while a slot's assigned pad is unplugged and the slot is reserved
## waiting for a pad to reconnect (or manual reassignment).
func is_slot_disconnected(slot: int) -> bool:
	return _disconnected_slots.has(slot)


## Reserved slots currently waiting for a pad to reconnect, in disconnect order.
func get_disconnected_slots() -> Array[int]:
	return _disconnected_slots.duplicate()


## Action name for a player slot: the plain name for slot 0, "p2_" + name for
## slot 1, and so on. The player controller's action_prefix is slot_prefix().
func action_name(slot: int, action: StringName) -> StringName:
	return StringName(slot_prefix(slot) + str(action))


static func slot_prefix(slot: int) -> String:
	return "" if slot <= 0 else "p%d_" % (slot + 1)


## Prompt family (xbox, playstation, steam_deck) of the pad in a slot, or
## keyboard for a keyboard slot. A slot with no device follows the last device used.
func get_slot_device_type(slot: int) -> StringName:
	if not _slot_devices.has(slot):
		return _last_device
	var device_id: int = _slot_devices[slot]
	if device_id == KEYBOARD_DEVICE_ID:
		return DEVICE_KEYBOARD
	return device_type_from_name(Input.get_joy_name(device_id))


## The slot's device id, or NO_DEVICE if it has none.
func get_slot_device(slot: int) -> int:
	return _slot_devices.get(slot, NO_DEVICE)


func has_slot_device(slot: int) -> bool:
	return _slot_devices.has(slot)


## Which slot owns the device that produced this event, or -1 if none does.
func get_slot_for_event(event: InputEvent) -> int:
	for slot: int in _slot_devices:
		if is_event_for_slot(event, slot):
			return slot
	return -1


## True if the event came from the slot's device. A slot with no device takes any,
## unless the slot is reserved waiting for a disconnected pad to return.
func is_event_for_slot(event: InputEvent, slot: int) -> bool:
	if is_slot_disconnected(slot):
		return false
	if not _slot_devices.has(slot):
		return true
	var device_id: int = _slot_devices[slot]
	if device_id == KEYBOARD_DEVICE_ID:
		return event is InputEventKey or event is InputEventMouse
	return (event is InputEventJoypadButton or event is InputEventJoypadMotion) and event.device == device_id


# --- Glyphs ---


## Style the prompts should use now: "keyboard" while the keyboard was used last,
## otherwise the controller style (the setting, or the last pad's type on auto).
func get_glyph_style() -> StringName:
	if _last_device == DEVICE_KEYBOARD:
		return DEVICE_KEYBOARD
	return get_controller_style()


## Controller prompt style: the forced one from settings, or the last pad's type.
func get_controller_style() -> StringName:
	var forced := StringName(str(_settings().get_value(SETTINGS_SECTION, PROMPT_STYLE_KEY)))
	return _last_controller_type if forced == STYLE_AUTO else forced


## Id of the first binding's glyph for the style now showing, such as
## "keyboard/shift" or "playstation/trigger_right". The UI maps ids to
## textures (none exist yet) and falls back to get_prompt_label().
func get_glyph_id(action: StringName) -> StringName:
	var style := get_glyph_style()
	var bindings := get_bindings(action, KEYBOARD if style == DEVICE_KEYBOARD else CONTROLLER)
	return &"" if bindings.is_empty() else glyph_id_for(bindings[0], style)


## Short text for a prompt when there is no glyph art: "Shift", "RT", "Cross".
func get_prompt_label(action: StringName) -> String:
	var style := get_glyph_style()
	var kind := KEYBOARD if style == DEVICE_KEYBOARD else CONTROLLER
	var bindings := get_bindings(action, kind)
	if bindings.is_empty():
		return ""
	return label_for(bindings[0], style)


static func glyph_id_for(binding: String, style: StringName) -> StringName:
	var parts := binding.split(":")
	if parts.size() < 2:
		return &""
	return StringName("%s/%s" % [style, parts[1].trim_suffix("+").trim_suffix("-").to_lower()])


static func label_for(binding: String, style: StringName) -> String:
	var parts := binding.split(":")
	if parts.size() < 2:
		return ""
	var name := parts[1].trim_suffix("+").trim_suffix("-")
	if style == DEVICE_KEYBOARD or not CONTROLLER_LABELS.has(style):
		return name
	return (CONTROLLER_LABELS[style] as Dictionary).get(StringName(name), name)


# --- Binding text and events ---


## Device kind a binding event belongs on: KEYBOARD for key and mouse, CONTROLLER
## for gamepad, empty for anything else.
static func kind_of_event(event: InputEvent) -> StringName:
	if event is InputEventKey or event is InputEventMouseButton:
		return KEYBOARD
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return CONTROLLER
	return &""


## Binding text to an InputEvent for the InputMap, or null if it is not valid.
static func binding_to_event(binding: String) -> InputEvent:
	var parts := binding.split(":", true, 1)
	if parts.size() != 2 or parts[1] == "":
		return null
	var value := parts[1]
	match parts[0]:
		"key":
			var code := OS.find_keycode_from_string(value)
			if code == KEY_NONE:
				return null
			var key := InputEventKey.new()
			key.physical_keycode = code
			key.device = -1
			return key
		"mouse":
			if not value.is_valid_int() or int(value) < 1 or int(value) > MOUSE_BUTTON_XBUTTON2:
				return null
			var mouse := InputEventMouseButton.new()
			mouse.button_index = int(value) as MouseButton
			mouse.device = -1
			return mouse
		"joy_button":
			if not JOY_BUTTONS.has(StringName(value)):
				return null
			var button := InputEventJoypadButton.new()
			button.button_index = JOY_BUTTONS[StringName(value)]
			button.device = -1
			return button
		"joy_axis":
			var sign := value.right(1)
			var axis_name := StringName(value.left(-1))
			if (sign != "+" and sign != "-") or not JOY_AXES.has(axis_name):
				return null
			var motion := InputEventJoypadMotion.new()
			motion.axis = JOY_AXES[axis_name]
			motion.axis_value = 1.0 if sign == "+" else -1.0
			motion.device = -1
			return motion
	return null


## Binding text for an event the player pressed, or "" if it cannot be bound
## (mouse motion, a stick that is barely tilted, a button the table does not know).
static func event_to_binding(event: InputEvent) -> String:
	if event is InputEventKey:
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		return "" if code == KEY_NONE else "key:" + OS.get_keycode_string(code)
	if event is InputEventMouseButton:
		return "mouse:%d" % event.button_index
	if event is InputEventJoypadButton:
		var name: Variant = JOY_BUTTONS.find_key(event.button_index)
		return "" if name == null else "joy_button:" + str(name)
	if event is InputEventJoypadMotion:
		var axis_name: Variant = JOY_AXES.find_key(event.axis)
		if axis_name == null or absf(event.axis_value) < AXIS_ACTIVITY:
			return ""
		return "joy_axis:%s%s" % [axis_name, "+" if event.axis_value > 0.0 else "-"]
	return ""


# --- Internals ---


func _bus() -> EventsBus:
	return events if events != null else Events


func _settings() -> GameSettingsScript:
	return settings if settings != null else GameSettings


func _valid(action: StringName, kind: StringName) -> bool:
	return _defaults.has(action) and (kind == KEYBOARD or kind == CONTROLLER)


func _clear_override(action: StringName, kind: StringName) -> void:
	if _overrides.has(action):
		(_overrides[action] as Dictionary).erase(kind)
		if (_overrides[action] as Dictionary).is_empty():
			_overrides.erase(action)


func _changed(action: StringName) -> void:
	_apply_action(action)
	_save_overrides()
	_bus().input_binding_changed.emit(action)


func _set_last_device(type: StringName, device_id: int) -> void:
	if type != DEVICE_KEYBOARD:
		_last_controller_type = type
	if type == _last_device and device_id == _last_device_id:
		return
	_last_device = type
	_last_device_id = device_id
	_bus().input_device_changed.emit(type, device_id)


func _load_defaults() -> void:
	_defaults.clear()
	var res: InputDefaults = null
	if ResourceLoader.exists(defaults_path):
		res = load(defaults_path) as InputDefaults
	if res == null:
		push_error("InputService: missing or invalid defaults at %s" % defaults_path)
		return
	for action: StringName in res.actions:
		var entry: Dictionary = res.actions[action]
		var clean := {}
		for kind: StringName in [KEYBOARD, CONTROLLER]:
			var list := PackedStringArray(entry.get(kind, PackedStringArray()))
			for binding in list:
				var event := binding_to_event(binding)
				if event == null or kind_of_event(event) != kind:
					push_error("InputService: default %s/%s has a bad binding '%s'" % [action, kind, binding])
			clean[kind] = list
		clean["deadzone"] = clampf(float(entry.get("deadzone", 0.5)), 0.0, 1.0)
		_defaults[action] = clean


## Rebuilds one action in the InputMap, for slot 0 and every assigned or
## reserved (disconnected) slot.
func _apply_action(action: StringName) -> void:
	if not register_in_input_map or not _defaults.has(action):
		return
	_apply_slot_action(action, 0)
	for slot: int in _slot_devices:
		if slot > 0:
			_apply_slot_action(action, slot)
	for slot in _disconnected_slots:
		if slot > 0:
			_apply_slot_action(action, slot)


## Rebuilds the plain or per-slot copy of one action. A slot with a device only
## gets that device's kind of binding, with the pad's id on the events. A
## reserved (disconnected) slot keeps the action registered with no events so
## polling never errors and a reused device id cannot hijack it.
func _apply_slot_action(action: StringName, slot: int) -> void:
	var name := action_name(slot, action)
	if InputMap.has_action(name):
		InputMap.action_erase_events(name)
	else:
		InputMap.add_action(name, _defaults[action]["deadzone"])
	if not _registered.has(name):
		_registered.append(name)
	if is_slot_disconnected(slot):
		return
	var device_id: int = _slot_devices.get(slot, NO_DEVICE)
	for kind: StringName in [KEYBOARD, CONTROLLER]:
		if device_id == KEYBOARD_DEVICE_ID and kind != KEYBOARD:
			continue
		if device_id >= 0 and kind != CONTROLLER:
			continue
		for binding in get_bindings(action, kind):
			var event := binding_to_event(binding)
			if event != null:
				if device_id >= 0:
					event.device = device_id
				InputMap.action_add_event(name, event)


func _clear_disconnected(slot: int) -> bool:
	_disconnected_last_device.erase(slot)
	var idx := _disconnected_slots.find(slot)
	if idx == -1:
		return false
	_disconnected_slots.remove_at(idx)
	return true


func _pick_reconnect_slot(device_id: int) -> int:
	for slot in _disconnected_slots:
		if int(_disconnected_last_device.get(slot, NO_DEVICE)) == device_id:
			return slot
	return _disconnected_slots[0]


## A slot's device changed: rebuild every action so each slot hears only its own device.
func _apply_slots() -> void:
	if not register_in_input_map or _defaults.is_empty():
		return
	unregister_actions()
	for action: StringName in _defaults:
		_apply_action(action)


func _save_overrides() -> void:
	var out := {}
	for action: StringName in _overrides:
		out[str(action)] = {}
		for kind: StringName in _overrides[action]:
			out[str(action)][str(kind)] = Array(_overrides[action][kind])
	var text := "" if out.is_empty() else JSON.stringify(out, "", true)
	_writing = true
	_settings().set_value(SETTINGS_SECTION, BINDINGS_KEY, text)
	_writing = false


## Reads saved overrides. Unknown actions, bad bindings and empty lists are
## dropped, so an old or edited file never breaks the controls.
func _parse_overrides(text: String) -> Dictionary:
	var out := {}
	if text == "":
		return out
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_warning("InputService: saved bindings are not readable, using defaults")
		return out
	for action_name: Variant in parsed:
		var action := StringName(str(action_name))
		if not _defaults.has(action) or not parsed[action_name] is Dictionary:
			continue
		for kind_name: Variant in parsed[action_name]:
			var kind := StringName(str(kind_name))
			var list: Variant = parsed[action_name][kind_name]
			if not _valid(action, kind) or not list is Array or (list as Array).is_empty():
				continue
			var bindings := PackedStringArray()
			var ok := true
			for item: Variant in list:
				var event := binding_to_event(str(item))
				ok = ok and item is String and event != null and kind_of_event(event) == kind
				bindings.append(str(item))
			if not ok:
				continue
			if bindings == get_default_bindings(action, kind):
				continue
			if not out.has(action):
				out[action] = {}
			out[action][kind] = bindings
	return out


func _on_setting_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if _writing or section != SETTINGS_SECTION:
		return
	if key == BINDINGS_KEY:
		reload_bindings()
