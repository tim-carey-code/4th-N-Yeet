# The big-play banner (issue #171, docs/gdd/11): one line of big text such as
# TOUCHDOWN or WALL CATCH, centered below the scoreboard and above the play
# picker. MatchJuice shows and hides it; the text is a hud.csv key, never a
# literal. Sizes come from data/match/presentation_juice.tres and scale with the
# window height (720 p = 1:1).
class_name BigPlayBanner
extends Control

var tuning: PresentationJuiceTuning = preload("res://data/match/presentation_juice.tres")

var _label: Label
var _key: StringName = &""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label = Label.new()
	_label.name = "Text"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	visible = false
	get_viewport().size_changed.connect(_layout)
	_layout()


## Shows the text for a hud.csv key (for example &"HUD_BANNER_TOUCHDOWN").
func show_banner(key: StringName) -> void:
	_key = key
	_label.text = tr(key)
	visible = true
	_layout()


func hide_banner() -> void:
	visible = false


func current_text() -> String:
	return _label.text if _label != null else ""


## Where the text sits, in this control's own pixels.
func text_rect() -> Rect2:
	var size := _label.get_combined_minimum_size()
	return Rect2(_label.position, size)


func _layout() -> void:
	if _label == null or tuning == null:
		return
	var h := maxf(get_viewport_rect().size.y, 1.0)
	var k := h / 720.0
	_label.add_theme_font_size_override(&"font_size", maxi(9, roundi(tuning.banner_font_size * k)))
	_label.add_theme_constant_override(&"outline_size", roundi(tuning.banner_outline_px * k))
	_label.add_theme_color_override(&"font_color", tuning.banner_color)
	_label.add_theme_color_override(&"font_outline_color", tuning.banner_outline_color)
	var size := _label.get_combined_minimum_size()
	var w := get_viewport_rect().size.x
	_label.size = size
	_label.position = Vector2((w - size.x) * 0.5, h * tuning.banner_y_frac - size.y * 0.5)
