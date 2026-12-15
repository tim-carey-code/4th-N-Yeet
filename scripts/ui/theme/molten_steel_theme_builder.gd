# Builds the project-wide Molten Steel Theme from MoltenSteelTokens (issue #794).
# The built theme is saved to assets/ui/theme/molten_steel_theme.tres by
# tools/ui/build_molten_steel_theme.gd and set as the project theme
# (project.godot gui/theme/custom). tests/scripts/ui/theme/ checks that the
# saved file still matches a fresh build, so re-run the tool after any change.
class_name MoltenSteelThemeBuilder
extends RefCounted

const RUSSO_ONE := "res://assets/ui/fonts/RussoOne-Regular.ttf"
const BLACK_OPS_ONE := "res://assets/ui/fonts/BlackOpsOne-Regular.ttf"
const OSWALD := "res://assets/ui/fonts/Oswald-Variable.ttf"

## Every control type whose focus look the theme sets. A focusable control
## type missing from this list would fall back to the engine's thin default
## outline, which is hard to see from the couch.
const BUTTON_TYPES: Array[StringName] = [&"Button", &"OptionButton", &"MenuButton", &"CheckBox", &"CheckButton", &"LinkButton"]
const OUTLINE_FOCUS_TYPES: Array[StringName] = [&"LineEdit", &"TextEdit", &"HSlider", &"VSlider", &"ItemList", &"Tree",
		&"ScrollContainer", &"SpinBox", &"ColorPickerButton"]

var t: MoltenSteelTokens


static func build(tokens: MoltenSteelTokens) -> Theme:
	var b := MoltenSteelThemeBuilder.new()
	b.t = tokens
	return b._build()


func _build() -> Theme:
	var th := Theme.new()
	var russo := load(RUSSO_ONE) as Font
	var black_ops := load(BLACK_OPS_ONE) as Font
	var body := _oswald(0)
	var prompt := _oswald(t.prompt_tracking_px)
	th.default_font = body
	th.default_font_size = t.base_font_px

	# --- Buttons ---
	for type in BUTTON_TYPES:
		if type == &"LinkButton":
			th.set_stylebox(&"focus", type, _outline_focus(t.molten_top, t.molten_mid))
			continue
		th.set_font(&"font", type, russo)
		th.set_stylebox(&"normal", type, _button(_steel(), false))
		th.set_stylebox(&"hover", type, _button(_steel_hot(), false))
		# Pressed and toggled-on items are a chrome plate, so a selected filter
		# never reads as the molten focus bar.
		th.set_stylebox(&"pressed", type, _button(_chrome(), false))
		th.set_stylebox(&"hover_pressed", type, _button(_chrome(), false))
		th.set_stylebox(&"disabled", type, _button(_steel_faded(), false))
		th.set_stylebox(&"focus", type, _focus_bar(t.molten_top, t.molten_mid, t.molten_bottom, t.molten_edge, t.molten))
		_button_colors(th, type)
	# Check boxes sit on the plate around them: no plate of their own until
	# they take focus, and ticking one does not turn it chrome.
	for type: StringName in [&"CheckBox", &"CheckButton"]:
		for state: StringName in [&"normal", &"pressed", &"disabled"]:
			th.set_stylebox(state, type, _bare())
		for state: StringName in [&"hover", &"hover_pressed"]:
			th.set_stylebox(state, type, _button(_steel_hot(), false))
		th.set_color(&"font_pressed_color", type, t.rivet_silver)
		th.set_color(&"font_hover_pressed_color", type, t.chrome_white)
	# Bandits-owned screens may swap the molten glow for teal (art bible section 6).
	th.set_type_variation(&"TealButton", &"Button")
	th.set_stylebox(&"focus", &"TealButton", _focus_bar(t.teal_top, t.teal_mid, t.teal_bottom, t.teal_edge, t.teal_mid))

	# --- Tabs ---
	for type: StringName in [&"TabBar", &"TabContainer"]:
		th.set_font(&"font", type, russo)
		th.set_stylebox(&"tab_unselected", type, _button(_steel(), false))
		th.set_stylebox(&"tab_hovered", type, _button(_steel_hot(), false))
		th.set_stylebox(&"tab_selected", type, _button(_chrome(), false))
		th.set_stylebox(&"tab_disabled", type, _button(_steel_faded(), false))
		th.set_stylebox(&"tab_focus", type, _outline_focus(t.molten_top, t.molten))
		th.set_color(&"font_unselected_color", type, t.rivet_silver)
		th.set_color(&"font_hovered_color", type, t.chrome_white)
		th.set_color(&"font_selected_color", type, t.soot)
		th.set_color(&"font_disabled_color", type, _alpha(t.rivet_silver, 0.4))
	th.set_stylebox(&"panel", &"TabContainer", _panel(true))

	# --- Text fields, sliders, lists ---
	for type: StringName in [&"LineEdit", &"TextEdit"]:
		th.set_stylebox(&"normal", type, _well())
		th.set_stylebox(&"read_only", type, _well())
		th.set_stylebox(&"focus", type, _outline_focus(t.molten_top, t.molten))
		th.set_color(&"font_color", type, t.chrome_white)
		th.set_color(&"caret_color", type, t.molten_amber)
		th.set_color(&"selection_color", type, _alpha(t.molten, 0.45))
	for type: StringName in [&"HSlider", &"VSlider"]:
		var track := _well()
		track.content_margin_top = 4
		track.content_margin_bottom = 4
		track.content_margin_left = 4
		track.content_margin_right = 4
		th.set_stylebox(&"slider", type, track)
		var area := _plain(_molten(0.0))
		area.content_margin_top = 4
		area.content_margin_bottom = 4
		th.set_stylebox(&"grabber_area", type, area)
		var area_hot := _plain(_molten(0.12))
		area_hot.content_margin_top = 4
		area_hot.content_margin_bottom = 4
		th.set_stylebox(&"grabber_area_highlight", type, area_hot)
		th.set_stylebox(&"focus", type, _outline_focus(t.molten_top, t.molten))
	th.set_stylebox(&"background", &"ProgressBar", _well())
	th.set_stylebox(&"fill", &"ProgressBar", _plain(_molten(0.0)))
	th.set_color(&"font_color", &"ProgressBar", t.chrome_white)
	for type: StringName in [&"ItemList", &"Tree"]:
		th.set_stylebox(&"panel", type, _well())
		th.set_stylebox(&"focus", type, _outline_focus(t.molten_top, t.molten))
		th.set_stylebox(&"selected", type, _plain(_steel_hot()))
		th.set_stylebox(&"selected_focus", type, _plain(_molten(0.0)))
		th.set_stylebox(&"hovered", type, _plain(_steel()))
		th.set_stylebox(&"cursor", type, _outline_focus(t.molten_top, t.molten))
		th.set_stylebox(&"cursor_unfocused", type, _outline_focus(_alpha(t.molten_top, 0.4), _alpha(t.molten, 0.0)))
		th.set_color(&"font_color", type, t.rivet_silver)
		th.set_color(&"font_selected_color", type, t.chrome_white)
		th.set_color(&"font_hovered_color", type, t.chrome_white)
	th.set_stylebox(&"focus", &"ScrollContainer", _outline_focus(t.molten_top, t.molten))
	th.set_stylebox(&"focus", &"SpinBox", _outline_focus(t.molten_top, t.molten))
	th.set_stylebox(&"focus", &"ColorPickerButton", _focus_bar(t.molten_top, t.molten_mid, t.molten_bottom, t.molten_edge, t.molten))
	for type: StringName in [&"VScrollBar", &"HScrollBar"]:
		th.set_stylebox(&"scroll", type, _plain(_grad(t.soot, t.soot, t.soot)))
		th.set_stylebox(&"grabber", type, _plain(_steel()))
		th.set_stylebox(&"grabber_highlight", type, _plain(_molten(0.0)))
		th.set_stylebox(&"grabber_pressed", type, _plain(_molten(-0.15)))

	# --- Popups and panels ---
	var popup := _panel(false)
	popup.content_margin_top = 6
	popup.content_margin_bottom = 6
	th.set_stylebox(&"panel", &"PopupMenu", popup)
	th.set_stylebox(&"hover", &"PopupMenu", _plain(_molten(0.0)))
	th.set_font(&"font", &"PopupMenu", russo)
	th.set_color(&"font_color", &"PopupMenu", t.rivet_silver)
	th.set_color(&"font_hover_color", &"PopupMenu", t.chrome_white)
	th.set_stylebox(&"panel", &"PanelContainer", _panel(true))
	th.set_stylebox(&"panel", &"Panel", _panel(true))
	th.set_stylebox(&"panel", &"TooltipPanel", _panel(false))
	th.set_color(&"font_color", &"TooltipLabel", t.chrome_white)
	th.set_type_variation(&"PlainPanel", &"PanelContainer")
	th.set_stylebox(&"panel", &"PlainPanel", _panel(false))
	# Bottom bar that holds the button prompts on every screen.
	th.set_type_variation(&"PromptBar", &"PanelContainer")
	var bar := SteelPlateStyle.new()
	bar.fill = _grad(Color("#1E2124"), Color("#141618"), t.soot)
	bar.edge_px = 0.0
	bar.chamfer_px = 0.0
	bar.bevel_color = _alpha(t.rivet_silver, 0.25)
	bar.bevel_px = 2.0
	_pad(bar, Vector2(28, 10))
	th.set_stylebox(&"panel", &"PromptBar", bar)

	# --- Labels ---
	th.set_color(&"font_color", &"Label", t.rivet_silver)
	th.set_type_variation(&"HeadlineLabel", &"Label")
	th.set_font(&"font", &"HeadlineLabel", russo)
	th.set_color(&"font_color", &"HeadlineLabel", t.chrome_white)
	th.set_color(&"font_outline_color", &"HeadlineLabel", t.soot)
	th.set_constant(&"outline_size", &"HeadlineLabel", t.headline_outline_px)
	th.set_color(&"font_shadow_color", &"HeadlineLabel", _alpha(t.molten, 0.55))
	th.set_constant(&"shadow_outline_size", &"HeadlineLabel", t.headline_glow_px)
	th.set_constant(&"shadow_offset_x", &"HeadlineLabel", 0)
	th.set_constant(&"shadow_offset_y", &"HeadlineLabel", 0)
	th.set_type_variation(&"ScoreLabel", &"Label")
	th.set_font(&"font", &"ScoreLabel", black_ops)
	th.set_color(&"font_color", &"ScoreLabel", t.chrome_white)
	th.set_color(&"font_outline_color", &"ScoreLabel", t.soot)
	th.set_constant(&"outline_size", &"ScoreLabel", 4)
	th.set_type_variation(&"MoltenLabel", &"Label")
	th.set_font(&"font", &"MoltenLabel", russo)
	th.set_color(&"font_color", &"MoltenLabel", t.molten_amber)
	th.set_type_variation(&"PromptLabel", &"Label")
	th.set_font(&"font", &"PromptLabel", prompt)
	th.set_color(&"font_color", &"PromptLabel", t.chrome_white)
	return th


func _button_colors(th: Theme, type: StringName) -> void:
	th.set_color(&"font_color", type, t.rivet_silver)
	th.set_color(&"font_hover_color", type, t.chrome_white)
	th.set_color(&"font_focus_color", type, t.chrome_white)
	th.set_color(&"font_pressed_color", type, t.soot)
	th.set_color(&"font_hover_pressed_color", type, t.soot)
	th.set_color(&"font_disabled_color", type, _alpha(t.rivet_silver, 0.4))
	th.set_color(&"font_outline_color", type, _alpha(t.molten_bottom.darkened(0.5), 0.9))
	th.set_constant(&"outline_size", type, 0)


# --- Style boxes ---

func _base(fill: Gradient, slanted: bool) -> SteelPlateStyle:
	var s := SteelPlateStyle.new()
	s.fill = fill
	s.edge_color = t.edge_dark
	s.edge_px = t.edge_px
	s.bevel_px = t.bevel_px
	s.chamfer_px = t.chamfer_px
	s.slant = t.slant if slanted else 0.0
	s.rivet_color = t.rivet_silver
	s.rivet_px = t.rivet_px
	return s


func _button(fill: Gradient, rivets: bool) -> SteelPlateStyle:
	var s := _base(fill, true)
	s.rivets = rivets
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_offset = Vector2(3, 4)
	_pad(s, t.button_padding_px)
	return s


## The focused item: the loudest thing on screen, a glowing molten bar.
func _focus_bar(top: Color, mid: Color, bottom: Color, edge: Color, glow: Color) -> SteelPlateStyle:
	var s := _base(_grad(top, mid, bottom), true)
	s.edge_color = edge
	s.bevel_color = Color(1, 1, 1, 0.45)
	s.glow_color = _alpha(glow, 0.7)
	s.glow_px = t.focus_glow_px
	_pad(s, t.button_padding_px)
	return s


## Focus for controls whose content would be hidden by a solid bar: a bright
## rim and glow only.
func _outline_focus(edge: Color, glow: Color) -> SteelPlateStyle:
	var s := _base(null, false)
	s.edge_color = edge
	s.edge_px = 3.0
	s.bevel_px = 0.0
	s.glow_color = _alpha(glow, 0.55 * glow.a)
	s.glow_px = t.focus_glow_px * 0.6
	return s


func _panel(rivets: bool) -> SteelPlateStyle:
	var s := _base(_grad(_alpha(t.steel_mid, 0.97), _alpha(t.steel_bottom, 0.97), _alpha(t.soot, 0.97)), false)
	s.rivets = rivets
	s.chamfer_px = t.chamfer_px * 1.6
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_offset = Vector2(0, 6)
	_pad(s, t.panel_padding_px)
	return s


## Recessed dark plate for text fields, tracks and lists.
func _well() -> SteelPlateStyle:
	var s := _base(_grad(Color("#08090A"), Color("#121416"), Color("#1A1D20")), false)
	s.edge_color = t.steel_mid
	s.edge_px = 1.0
	s.bevel_px = 0.0
	s.chamfer_px = t.chamfer_px * 0.5
	_pad(s, Vector2(10, 6))
	return s


func _plain(fill: Gradient) -> SteelPlateStyle:
	var s := _base(fill, false)
	s.edge_px = 0.0
	s.bevel_px = 0.0
	s.chamfer_px = t.chamfer_px * 0.4
	return s


## Nothing drawn, only the button padding.
func _bare() -> SteelPlateStyle:
	var s := _base(null, true)
	s.edge_px = 0.0
	s.bevel_px = 0.0
	_pad(s, t.button_padding_px)
	return s


func _pad(s: StyleBox, pad: Vector2) -> void:
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y


# --- Gradients and colours ---

func _grad(top: Color, mid: Color, bottom: Color) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([top, mid, bottom])
	return g


func _steel() -> Gradient:
	return _grad(t.steel_top, t.steel_mid, t.steel_bottom)


func _steel_hot() -> Gradient:
	return _grad(t.steel_top.lightened(0.15), t.steel_mid.lightened(0.12), t.steel_bottom.lightened(0.08))


func _chrome() -> Gradient:
	return _grad(t.chrome_white, t.chrome_mid, t.chrome_bottom)


func _steel_faded() -> Gradient:
	return _grad(_alpha(t.steel_top, 0.45), _alpha(t.steel_mid, 0.45), _alpha(t.steel_bottom, 0.45))


## Molten gradient; `shift` > 0 lightens it, < 0 darkens it.
func _molten(shift: float) -> Gradient:
	if shift >= 0.0:
		return _grad(t.molten_top.lightened(shift), t.molten_mid.lightened(shift), t.molten_bottom.lightened(shift))
	return _grad(t.molten_top.darkened(-shift), t.molten_mid.darkened(-shift), t.molten_bottom.darkened(-shift))


func _oswald(tracking_px: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load(OSWALD) as Font
	var ts := TextServerManager.get_primary_interface()
	f.variation_opentype = {ts.name_to_tag("wght"): t.body_weight}
	f.spacing_glyph = tracking_px
	return f


static func _alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)
