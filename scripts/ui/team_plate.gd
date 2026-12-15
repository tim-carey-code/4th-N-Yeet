# A riveted Molten Steel team plate (issue #795): team name in its colour, the
# logo (or the abbreviation when a team has no logo yet), an info line such as
# "HOME · 74 OVR" and a molten YOU tag on the side the player controls. The
# team colour runs as a stripe under the plate (art bible section 6).
class_name TeamPlate
extends PanelContainer

var team: TeamUniforms
var kit: UniformColors
var _box: VBoxContainer
var _name: Label
var _logo: TextureRect
var _abbrev: Label
var _info: Label
var _you: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_box)
	_you = _label(MoltenSteel.MOLTEN)
	_you.name = &"You"
	_name = _label(&"")
	_name.name = &"TeamName"
	_name.add_theme_font_override(&"font", load(MoltenSteelThemeBuilder.RUSSO_ONE) as Font)
	_logo = TextureRect.new()
	_logo.name = &"Logo"
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_logo)
	_abbrev = _label(MoltenSteel.SCORE)
	_abbrev.name = &"Abbreviation"
	_abbrev.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_abbrev.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info = _label(MoltenSteel.PROMPT)
	_info.name = &"Info"
	_box.move_child(_you, 0)


## Shows `p_team` in `p_kit`. `you` lights the YOU tag.
func set_team(p_team: TeamUniforms, p_kit: UniformColors, info: String, you: bool) -> void:
	team = p_team
	kit = p_kit
	# Plates carry the team's own colours (its home set), whatever kit it wears today.
	var identity: UniformColors = p_team.home if p_team != null and p_team.home != null else p_kit
	var color := team_text_color(identity)
	_name.text = p_team.team_name.to_upper() if p_team != null else "-"
	_name.add_theme_color_override(&"font_color", color)
	var logo: Texture2D = p_team.logo if p_team != null else null
	_logo.texture = logo
	_logo.visible = logo != null
	_abbrev.visible = logo == null
	_abbrev.text = p_team.abbreviation if p_team != null else ""
	_abbrev.add_theme_color_override(&"font_color", color)
	_info.text = info
	_you.text = String(TranslationServer.translate(&"HUD_MENU_YOU"))
	_you.modulate.a = 1.0 if you else 0.0
	add_theme_stylebox_override(&"panel", MoltenSteel.team_plate_style(color))


func get_name_label() -> Label:
	return _name


func get_info_label() -> Label:
	return _info


func is_you() -> bool:
	return _you.modulate.a > 0.5


## Sizes the plate: outer size, logo height and the three font sizes.
func apply_sizes(plate_size: Vector2, logo_px: float, name_px: int, info_px: int, min_px: int) -> void:
	custom_minimum_size = plate_size
	_logo.custom_minimum_size = Vector2(logo_px, logo_px)
	_name.add_theme_font_size_override(&"font_size", name_px)
	_abbrev.add_theme_font_size_override(&"font_size", maxi(min_px, roundi(logo_px * 0.45)))
	_abbrev.custom_minimum_size.y = logo_px
	_info.add_theme_font_size_override(&"font_size", info_px)
	_you.add_theme_font_size_override(&"font_size", info_px)
	_box.add_theme_constant_override(&"separation", roundi(info_px * 0.4))


## The kit colour that reads best as text on dark steel: the brighter of the
## primary and secondary.
static func team_text_color(p_kit: UniformColors) -> Color:
	if p_kit == null:
		return Color.WHITE
	var a := p_kit.primary
	var b := p_kit.secondary
	var pick := a if a.get_luminance() >= b.get_luminance() else b
	return pick if pick.get_luminance() > 0.25 else pick.lightened(0.45)


func _label(variation: StringName) -> Label:
	var l := Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(l)
	return l
