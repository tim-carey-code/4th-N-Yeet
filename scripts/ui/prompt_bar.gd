# The Molten Steel button prompt bar (#796, art bible section 6: "Button prompts sit
# in a bottom bar on every screen"). A full-width bar on the theme's PromptBar plate
# along the bottom of the screen, holding round button chips with a word beside
# each: (A) CALL IT  (Y) COACH PICK.
#
# Each prompt names either an InputService action (its bound button is shown, so a
# rebind or a PlayStation pad shows the right button) or a fixed pad button
# (&"a", &"b", &"x", &"y", &"left_shoulder", ...) for menu keys that are not
# InputService actions. Words are translation keys.
#
#   var bar := PromptBar.new()
#   add_child(bar)
#   bar.set_prompts([PromptBar.button(&"a", &"HUD_PROMPT_SELECT"),
#                    PromptBar.action(&"pause", &"HUD_PROMPT_RESUME")])
class_name PromptBar
extends PanelContainer

## Face button colours on a controller (the shape of the letter carries the meaning;
## colour only helps).
const BUTTON_COLORS := {
	&"a": Color(0.24, 0.73, 0.31),
	&"b": Color(0.9, 0.28, 0.3),
	&"x": Color(0.23, 0.51, 0.96),
	&"y": Color(0.96, 0.77, 0.08),
}
## What a fixed pad button reads as on a keyboard. A pad button with no keyboard
## twin is left out of the bar on a keyboard.
const KEYBOARD_NAMES := {
	&"a": "Enter", &"b": "Esc", &"start": "Esc",
}
const STEEL := Color(0.169, 0.184, 0.2)
const RIM := Color(0.655, 0.678, 0.698)

## Text size of the words, in pixels at 720 p height (scaled by apply_size()).
@export var font_px: int = 17
## Gap between two prompts, in pixels at 720 p height.
@export var gap_px: int = 30
## True: the bar pins itself across the bottom of its parent. False: a container
## (a panel's column) places it.
@export var docked: bool = true

var _row: HBoxContainer
var _prompts: Array[Dictionary] = []
var _k := 1.0
## False: no plate of its own (a bar inside another bar or a button).
var plate := true


## A prompt for a fixed pad button (&"a", &"b", &"x", &"y", &"left_shoulder", ...).
## `key_label` names the keyboard key for a pad button with no keyboard twin in
## KEYBOARD_NAMES (the X / Y menu shortcuts, #795). `fixed_label` shows the same
## text on every device (such as "‹ ›" for left and right).
static func button(pad_button: StringName, text_key: StringName, key_label := "", fixed_label := "") -> Dictionary:
	var p := {"button": pad_button, "text": text_key}
	if key_label != "":
		p["key"] = key_label
	if fixed_label != "":
		p["label"] = fixed_label
	return p


## A prompt for an InputService action: shows whatever button it is bound to.
static func action(action_name: StringName, text_key: StringName) -> Dictionary:
	return {"action": action_name, "text": text_key}


func _init() -> void:
	name = &"PromptBar"
	theme_type_variation = MoltenSteel.PROMPT_BAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	_row.name = &"Row"
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_row)


func _ready() -> void:
	if not plate:
		add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_dock()
	var events := get_node_or_null(^"/root/Events")
	if events != null and events.has_signal(&"input_binding_changed"):
		events.input_binding_changed.connect(func(_a: StringName) -> void: _rebuild())
	_rebuild()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _row != null:
		_rebuild()


## Replaces the prompts (see button() and action()).
func set_prompts(prompts: Array) -> void:
	_prompts.clear()
	for p: Dictionary in prompts:
		_prompts.append(p)
	_rebuild()


## The words shown, in order, for tests ("CALL IT", ...).
func get_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for chip in _row.get_children():
		out.append((chip.get_node(^"Text") as Label).text)
	return out


## The button labels shown, in order, for tests ("A", "Enter", ...).
func get_buttons() -> PackedStringArray:
	var out := PackedStringArray()
	for chip in _row.get_children():
		out.append((chip.get_node(^"Glyph") as PromptGlyph).label)
	return out


## Sizes the bar for a scale of `k` (screen height / 720).
func apply_size(k: float) -> void:
	_k = k
	_rebuild()
	_dock()


func _dock() -> void:
	if not docked:
		return
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN


func _rebuild() -> void:
	if _row == null:
		return
	for c in _row.get_children():
		_row.remove_child(c)
		c.queue_free()
	_row.add_theme_constant_override(&"separation", roundi(gap_px * _k))
	var px := maxi(9, roundi(font_px * _k))
	for p: Dictionary in _prompts:
		var id := _button_id(p)
		var button_label := _button_label(p, id)
		if button_label == "":
			continue
		var chip := HBoxContainer.new()
		chip.name = "Prompt%d" % _row.get_child_count()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_constant_override(&"separation", roundi(8 * _k))
		var glyph := PromptGlyph.new()
		glyph.name = &"Glyph"
		glyph.label = button_label
		glyph.ring = BUTTON_COLORS.get(id, RIM)
		glyph.font_px = maxi(9, roundi(px * 0.8))
		glyph.custom_minimum_size = Vector2(px * 1.6, px * 1.6)
		chip.add_child(glyph)
		var text := Label.new()
		text.name = &"Text"
		text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		text.theme_type_variation = MoltenSteel.PROMPT
		text.text = tr(p.get("text", &"")).to_upper()
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.add_theme_font_size_override(&"font_size", px)
		chip.add_child(text)
		_row.add_child(chip)


func _input_service() -> Node:
	return get_node_or_null(^"/root/InputService") if is_inside_tree() else null


func _on_keyboard() -> bool:
	var service := _input_service()
	return service != null and service.has_method(&"get_glyph_style") \
		and service.get_glyph_style() == &"keyboard"


## The pad button a prompt shows (&"a", ...), or &"" for a key.
func _button_id(p: Dictionary) -> StringName:
	if p.has("button"):
		return p["button"]
	var service := _input_service()
	if service != null and service.has_method(&"get_glyph_id"):
		var gid := String(service.get_glyph_id(p.get("action", &"")))
		if gid.contains("/"):
			return StringName(gid.get_slice("/", 1))
	return &""


func _button_label(p: Dictionary, id: StringName) -> String:
	var service := _input_service()
	if p.has("action"):
		if service != null and service.has_method(&"get_prompt_label"):
			var l: String = service.get_prompt_label(p["action"])
			if l != "":
				return l
		return String(p["action"]).to_upper()
	if p.has("label"):
		return p["label"]
	if _on_keyboard():
		return p.get("key", KEYBOARD_NAMES.get(id, ""))
	if service != null and service.has_method(&"get_glyph_style"):
		var style: StringName = service.get_glyph_style()
		var labels: Dictionary = service.CONTROLLER_LABELS.get(style, {})
		if labels.has(id):
			return labels[id]
	return String(id).to_upper()


## A round steel button chip with the button's name on it and a coloured ring.
class PromptGlyph:
	extends Control

	var label := ""
	var ring := RIM
	var font_px := 14

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font := get_theme_font(&"font", &"PromptLabel")
		var fs := font_px if label.length() <= 2 else maxi(8, roundi(font_px * 0.7))
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var r := size.y * 0.5
		# A pill when the name is long (Enter, Menu), a circle otherwise.
		var half := maxf(0.0, (w + r) * 0.5 - r)
		var c := size * 0.5
		var a := c - Vector2(half, 0)
		var b := c + Vector2(half, 0)
		for p: Vector2 in [a, b]:
			draw_circle(p, r, ring)
			draw_circle(p, r - maxf(2.0, r * 0.16), STEEL)
		if half > 0.0:
			draw_rect(Rect2(a.x, c.y - r, half * 2.0, r * 2.0), ring)
			var inset := maxf(2.0, r * 0.16)
			draw_rect(Rect2(a.x, c.y - r + inset, half * 2.0, (r - inset) * 2.0), STEEL)
		draw_string(font, Vector2(c.x - w * 0.5, c.y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			ring.lightened(0.35))

	func _get_minimum_size() -> Vector2:
		var font := get_theme_font(&"font", &"PromptLabel")
		var fs := font_px if label.length() <= 2 else maxi(8, roundi(font_px * 0.7))
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		return Vector2(maxf(custom_minimum_size.x, w + custom_minimum_size.y * 0.7), custom_minimum_size.y)
