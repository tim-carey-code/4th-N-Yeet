# Controls cheat sheet shown inside the pause menu (issue #297). Three columns
# (Offense, Defense, Other) of "action ... button" rows. The button text is read
# live from InputService.get_prompt_label(), so rebinds (#236) and the keyboard /
# Xbox / PlayStation / Deck glyph style are always current. Names come from the
# HUD_CTRL_* keys the options screen already uses; headings from hud.csv.
class_name PauseControlsPanel
extends HBoxContainer

## Action ids per column, in display order. They are InputService action names.
const OFFENSE: Array[StringName] = [
	&"pass_1", &"pass_2", &"pass_3", &"pass_4", &"pass_5", &"pump_fake", &"throw_away",
	&"lateral", &"juke_left", &"juke_right", &"spin", &"dive", &"stiff_arm", &"jump", &"turbo",
]
const DEFENSE: Array[StringName] = [
	&"switch_defender", &"tackle", &"dive_tackle", &"swat", &"strip", &"turbo",
]
const OTHER: Array[StringName] = [&"snap", &"audible", &"flip_play", &"yeet", &"style", &"pause"]

## InputService to read (tests inject one); null finds /root/InputService.
var input_service: Node = null
var font_px := 17
var _columns: Array[VBoxContainer] = []
var _heads: Array[Label] = []
## action -> value Label, per column index, for tests and refreshes.
var _values: Array[Dictionary] = []
var _names: Array[Dictionary] = []
var _events: Node = null


func _ready() -> void:
	add_theme_constant_override(&"separation", 28)
	var groups: Array = [OFFENSE, DEFENSE, OTHER]
	for g in groups.size():
		var col := VBoxContainer.new()
		col.name = &"Column%d" % (g + 1)
		add_child(col)
		_columns.append(col)
		var head := Label.new()
		head.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		col.add_child(head)
		_heads.append(head)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override(&"h_separation", 16)
		col.add_child(grid)
		_values.append({})
		_names.append({})
		for action: StringName in groups[g]:
			var n := Label.new()
			n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			n.name = String(action)
			var v := Label.new()
			v.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			v.name = String(action) + "_key"
			v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(n)
			grid.add_child(v)
			(_names[g] as Dictionary)[action] = n
			(_values[g] as Dictionary)[action] = v
	_events = get_node_or_null(^"/root/Events")
	if _events != null:
		for sig: StringName in [&"input_binding_changed", &"input_device_changed"]:
			if _events.has_signal(sig):
				_events.connect(sig, _on_input_changed)
	apply_font(font_px)
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _columns.is_empty():
		refresh()


func _on_input_changed(_a: Variant = null, _b: Variant = null) -> void:
	refresh()


## Re-reads every binding label and translated name.
func refresh() -> void:
	if _columns.is_empty():
		return
	var titles: Array[StringName] = [&"HUD_CTRL_SHEET_OFFENSE", &"HUD_CTRL_SHEET_DEFENSE", &"HUD_CTRL_SHEET_OTHER"]
	for g in titles.size():
		_heads[g].text = String(TranslationServer.translate(titles[g]))
		for action: StringName in _values[g]:
			(_names[g][action] as Label).text = String(TranslationServer.translate(StringName("HUD_CTRL_" + String(action).to_upper())))
			(_values[g][action] as Label).text = binding_text(action)


## The button text now bound to an action, or "-" when nothing is.
func binding_text(action: StringName) -> String:
	var service := input_service
	if service == null:
		service = get_node_or_null(^"/root/InputService")
	if service != null and service.has_method(&"get_prompt_label"):
		var label: String = service.call(&"get_prompt_label", action)
		if not label.is_empty():
			return label
	return "-"


## Text shown for an action in a column (tests): the binding label.
func value_text(action: StringName) -> String:
	for d: Dictionary in _values:
		if d.has(action):
			return (d[action] as Label).text
	return ""


func name_text(action: StringName) -> String:
	for d: Dictionary in _names:
		if d.has(action):
			return (d[action] as Label).text
	return ""


func heading_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for h in _heads:
		out.append(h.text)
	return out


func apply_font(px: int) -> void:
	font_px = px
	for h in _heads:
		h.add_theme_font_size_override(&"font_size", px)
		h.add_theme_color_override(&"font_color", Color(1.0, 0.85, 0.3))
	for g in _values.size():
		for lbl: Label in (_values[g] as Dictionary).values() + (_names[g] as Dictionary).values():
			lbl.add_theme_font_size_override(&"font_size", px)
