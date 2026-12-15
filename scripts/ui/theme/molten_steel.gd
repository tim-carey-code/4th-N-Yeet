# Shared entry point to the Molten Steel UI look (issue #794, art bible section 6).
#
# The theme itself is the project theme (project.godot gui/theme/custom), so a
# plain Button, PanelContainer, Slider or TabBar already looks right. Use these
# helpers only when a screen needs its own copy of a style (to scale padding or
# corners with the window) or a team plate:
#
#   MoltenSteel.style_button(btn)              # per-button copies of the theme's button styles
#   _panel.add_theme_stylebox_override(&"panel", MoltenSteel.panel_style())
#   MoltenSteel.team_plate_style(kit.primary)  # steel plate with the team stripe under it
#   label.theme_type_variation = MoltenSteel.HEADLINE   # chrome headline with a molten halo
#
# Motion and sound live in the UiFx autoload (scripts/autoload/ui_fx.gd).
class_name MoltenSteel
extends RefCounted

const THEME := preload("res://assets/ui/theme/molten_steel_theme.tres")
const TOKENS := preload("res://data/ui/molten_steel_tokens.tres")

## Theme type variations a control can opt into with theme_type_variation.
const HEADLINE := &"HeadlineLabel"
const SCORE := &"ScoreLabel"
const MOLTEN := &"MoltenLabel"
const PROMPT := &"PromptLabel"
const PLAIN_PANEL := &"PlainPanel"
const PROMPT_BAR := &"PromptBar"
const TEAL_BUTTON := &"TealButton"

const BUTTON_STATES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]


## Gives `btn` its own copies of the theme's button styles, so the screen can
## change their padding or chamfer without touching every other button. Also
## drops any font colour override, so focus turns the text chrome white.
## The copies have no top or bottom padding and a small side padding (just
## past the slant), so a screen that sizes its own buttons keeps its layout.
static func style_button(btn: Button, variation: StringName = &"") -> void:
	for state in BUTTON_STATES:
		var sb := _button_style(state, variation)
		if sb != null:
			var copy := sb.duplicate(true) as StyleBox
			set_padding(copy, TOKENS.screen_button_side_px, 0.0)
			btn.add_theme_stylebox_override(state, copy)
	btn.remove_theme_color_override(&"font_color")


## Tints the resting plate of a button styled with style_button(), for a
## button that must stand out before it has focus (the coach's pick).
static func tint_button(btn: Button, color: Color) -> void:
	var sb := btn.get_theme_stylebox(&"normal") as SteelPlateStyle
	if sb == null or not btn.has_theme_stylebox_override(&"normal"):
		return
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([color.lightened(0.2), color, color.darkened(0.45)])
	sb.fill = g


## A copy of the theme's panel plate (riveted unless `rivets` is false).
static func panel_style(rivets: bool = true) -> SteelPlateStyle:
	var type := &"PanelContainer" if rivets else PLAIN_PANEL
	return THEME.get_stylebox(&"panel", type).duplicate(true) as SteelPlateStyle


## A riveted plate with the team's colour as a stripe under it (art bible
## section 6: "Team blocks carry their team colour as a stripe under the plate").
static func team_plate_style(team_color: Color) -> SteelPlateStyle:
	var s := panel_style(true)
	s.stripe_color = team_color
	s.stripe_px = TOKENS.team_stripe_px
	return s


## Sets every content margin of `sb` (a copy made by the helpers above).
static func set_padding(sb: StyleBox, x: float, y: float) -> void:
	sb.content_margin_left = x
	sb.content_margin_right = x
	sb.content_margin_top = y
	sb.content_margin_bottom = y


static func _button_style(state: StringName, variation: StringName) -> StyleBox:
	if variation != &"" and THEME.has_stylebox(state, variation):
		return THEME.get_stylebox(state, variation)
	return THEME.get_stylebox(state, &"Button")
