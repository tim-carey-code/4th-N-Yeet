# Sizes, motion and backdrop numbers for the front-end screens rebuilt on the
# Molten Steel look (issue #795): the main menu, its live 3D backdrop and the
# Exhibition setup. Values live in data/ui/front_end_tuning.tres. Pixel sizes
# are tuned at 800 px tall (Steam Deck 1280x800) and scale with the window.
class_name FrontEndTuning
extends Resource

const REFERENCE_SIZE_PX := Vector2(1280.0, 800.0)

@export_group("Main menu layout")
## The big chrome "4TH N YEET" title.
@export var title_font_px: int = 104
## The amber tag strip under the title.
@export var tag_font_px: int = 20
## PLAY NOW, the one big primary button.
@export var primary_button_size_px: Vector2 = Vector2(560.0, 78.0)
@export var primary_font_px: int = 44
## Every other main menu button.
@export var button_size_px: Vector2 = Vector2(500.0, 52.0)
@export var button_font_px: int = 30
## The smaller QUIT and BACK buttons at the end of a list.
@export var small_button_size_px: Vector2 = Vector2(320.0, 44.0)
@export var small_font_px: int = 22
## Gap between buttons in a list.
@export var list_gap_px: int = 10
## The team plates either side of the list.
@export var plate_size_px: Vector2 = Vector2(250.0, 290.0)
@export var plate_logo_px: int = 150
@export var plate_name_font_px: int = 30
@export var plate_info_font_px: int = 18
## Bottom prompt bar text.
@export var prompt_font_px: int = 20
## Screen edge margin.
@export var edge_margin_px: int = 28
## Smallest text anywhere (Steam Deck rule: 9 px).
@export var min_font_px: int = 12

@export_group("Exhibition layout")
@export var exh_title_font_px: int = 56
## Big rows: teams, side, difficulty and the extras behind MORE OPTIONS.
@export var exh_row_size_px: Vector2 = Vector2(620.0, 54.0)
@export var exh_row_font_px: int = 26
## KICK OFF.
@export var exh_kickoff_size_px: Vector2 = Vector2(620.0, 74.0)
@export var exh_kickoff_font_px: int = 40
## Face-off plates at the top.
@export var exh_plate_size_px: Vector2 = Vector2(300.0, 210.0)
@export var exh_plate_logo_px: int = 110
@export var exh_stat_font_px: int = 18
@export var exh_stat_bar_px: Vector2 = Vector2(96.0, 14.0)

@export_group("Backdrop")
## How dark the shade over the 3D backdrop is at the top and bottom (0..1),
## so chrome text and plates stay readable.
@export var shade_edge_alpha: float = 0.78
## How dark it is in the middle band.
@export var shade_mid_alpha: float = 0.38
## Extra shade while a setup screen (Exhibition, Settings) is on top.
@export var overlay_shade_alpha: float = 0.55
## The camera swings back and forth around the two players.
@export var camera_radius_m: float = 12.0
@export var camera_height_m: float = 2.2
@export var camera_look_height_m: float = 4.0
@export var camera_fov_deg: float = 42.0
## Centre of the swing, in degrees from straight side-on.
@export var camera_base_angle_deg: float = 0.0
## Half the swing, in degrees.
@export var camera_swing_deg: float = 24.0
## Seconds for one full swing there and back.
@export var camera_swing_period_s: float = 26.0
## Slow push in and out, in metres, on its own period.
@export var camera_breathe_m: float = 0.8
@export var camera_breathe_period_s: float = 9.0
## The two players face off this far apart, at midfield.
@export var players_spread_m: float = 2.4
## How far each player turns toward the camera side, in degrees.
@export var players_turn_deg: float = 28.0
## The idle clip both players loop.
@export var idle_clip: StringName = &"Idle_A"

@export_group("Embers")
## Molten embers drifting up across the menu.
@export var ember_amount: int = 70
@export var ember_lifetime_s: float = 5.5
@export var ember_speed_px: Vector2 = Vector2(30.0, 90.0)
@export var ember_size_px: Vector2 = Vector2(2.0, 5.0)
@export var ember_color: Color = Color(1.0, 0.55, 0.12, 0.9)

@export_group("Shortcuts")
## Keyboard keys for the pad X and Y shortcuts (Randomize, Swap teams, More options).
@export var key_x: Key = KEY_R
@export var key_y: Key = KEY_TAB


## Scale for a window size: 1.0 at 1280x800, smaller or bigger by the tighter axis.
static func scale_for(size: Vector2) -> float:
	return minf(maxf(size.y, 1.0) / REFERENCE_SIZE_PX.y, maxf(size.x, 1.0) / REFERENCE_SIZE_PX.x)


func font(px: int, k: float) -> int:
	return maxi(min_font_px, roundi(px * k))
