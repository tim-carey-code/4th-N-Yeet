# Colours, fonts and sizes of the Molten Steel UI look (issue #794, art bible
# section 6). Values live in data/ui/molten_steel_tokens.tres. The theme
# resource assets/ui/theme/molten_steel_theme.tres is built from them by
# tools/ui/build_molten_steel_theme.gd; re-run it after changing a value here.
class_name MoltenSteelTokens
extends Resource

@export_group("Colours")
## Screen backgrounds behind the plates.
@export var soot: Color = Color("#0D0E10")
## Steel plate gradient, top to bottom.
@export var steel_top: Color = Color("#4A5057")
@export var steel_mid: Color = Color("#2B2F33")
@export var steel_bottom: Color = Color("#1E2124")
## Unfocused text and rivet heads.
@export var rivet_silver: Color = Color("#A7ADB2")
## Text on focused, hovered and headline items.
@export var chrome_white: Color = Color("#F4F6F8")
## Chrome plate for pressed and selected items (white on top, then these).
@export var chrome_mid: Color = Color("#B9BFC5")
@export var chrome_bottom: Color = Color("#8A9197")
## Molten focus bar gradient, top to bottom, and its bright edge.
@export var molten_top: Color = Color("#FF9A3C")
@export var molten_mid: Color = Color("#E8590C")
@export var molten_bottom: Color = Color("#9C2E00")
@export var molten_edge: Color = Color("#FFD9A0")
## Molten accent for the play clock, Yeet Meter, hot routes and alerts.
@export var molten: Color = Color("#FF6A13")
@export var molten_amber: Color = Color("#FFB000")
## Teal glow Bandits-owned screens may use instead of molten.
@export var teal_top: Color = Color("#3FD3DE")
@export var teal_mid: Color = Color("#0FA3B1")
@export var teal_bottom: Color = Color("#06545B")
@export var teal_edge: Color = Color("#B8F4F8")
## Dark rim around every plate.
@export var edge_dark: Color = Color("#08090A")

@export_group("Shapes")
## Corner cut on plates and buttons, in pixels at 800 p.
@export var chamfer_px: float = 10.0
## Forward slant of buttons: tan(8 degrees).
@export var slant: float = 0.14
@export var edge_px: float = 2.0
@export var bevel_px: float = 2.0
@export var rivet_px: float = 3.0
## Glow around the focused item, in pixels.
@export var focus_glow_px: float = 10.0
## Team stripe under team plates, in pixels.
@export var team_stripe_px: float = 5.0
## Space inside buttons (x: left and right, y: top and bottom), in pixels.
@export var button_padding_px: Vector2 = Vector2(16, 4)
## Side padding of buttons on screens that size their own buttons
## (MoltenSteel.style_button), in pixels. No top or bottom padding there.
@export var screen_button_side_px: float = 8.0
## Space inside panels, in pixels.
@export var panel_padding_px: Vector2 = Vector2(20, 16)

@export_group("Type")
## Default size for text the screens do not size themselves, in pixels.
@export var base_font_px: int = 18
## Oswald weight for small text and prompts (500 = Medium).
@export var body_weight: int = 500
## Extra space between letters of prompts and small caps text, in pixels.
@export var prompt_tracking_px: int = 2
## Outline around headline text, in pixels.
@export var headline_outline_px: int = 6
## Molten halo behind headline text, in pixels.
@export var headline_glow_px: int = 10
