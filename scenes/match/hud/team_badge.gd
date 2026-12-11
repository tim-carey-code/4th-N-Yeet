# A team's mark on the scoreboard bar (#528). Shows the team's logo; a team with no
# logo gets a rounded badge in its home colour with its three-letter tag; with no
# team at all (tests, sandbox) it shows the translated HOME or AWAY word.
class_name TeamBadge
extends Control

## The translation key used when there is no team.
@export var fallback_key: StringName = &"HUD_HOME"
@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")

var team: TeamUniforms = null:
	set(value):
		team = value
		refresh()

var _logo: TextureRect
var _plate: Panel
var _label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = Panel.new()
	_plate.name = "Plate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_plate)
	_logo = TextureRect.new()
	_logo.name = "Logo"
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_logo)
	_label = Label.new()
	_label.name = "Tag"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # translated in refresh()
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.add_theme_color_override(&"font_color", tuning.text_color)
	_label.add_theme_color_override(&"font_outline_color", tuning.outline_color)
	add_child(_label)
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		refresh()


## Sizes the badge to a square of this many pixels.
func apply_size(px: float, outline_px: int) -> void:
	custom_minimum_size = Vector2(px, px)
	if _label != null:
		_label.add_theme_font_size_override(&"font_size", maxi(1, roundi(px * 0.3)))
		_label.add_theme_constant_override(&"outline_size", outline_px)
		var box := _plate.get_theme_stylebox(&"panel") as StyleBoxFlat
		if box != null:
			box.set_corner_radius_all(roundi(px * 0.22))


## True when the badge is showing a logo image.
func shows_logo() -> bool:
	return _logo != null and _logo.visible


## The words on the badge, "" when it shows a logo.
func tag_text() -> String:
	return _label.text if _label != null and _label.visible else ""


## The plate colour behind the tag (transparent when a logo shows).
func plate_color() -> Color:
	if _plate == null or not _plate.visible:
		return Color.TRANSPARENT
	return (_plate.get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color


func refresh() -> void:
	if _plate == null:
		return
	var has_logo := team != null and team.logo != null
	_logo.texture = team.logo if has_logo else null
	_logo.visible = has_logo
	_plate.visible = not has_logo
	_label.visible = not has_logo
	if has_logo:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = _plate_color_for(team)
	box.set_corner_radius_all(roundi(maxf(custom_minimum_size.x, 1.0) * 0.22))
	_plate.add_theme_stylebox_override(&"panel", box)
	_label.text = team.abbreviation if team != null and not team.abbreviation.is_empty() else tr(fallback_key)


func _plate_color_for(t: TeamUniforms) -> Color:
	if t != null and t.home != null:
		return t.home.primary
	return tuning.panel_color
