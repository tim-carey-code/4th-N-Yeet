# Walls and lighting look (issue #799, Haymaker). Visual only: nothing here
# changes a wall's size, height, collision shape or physics layer, so wall moves
# and the wall tuning are untouched. Field and ArenaDressing read one of these
# (data/arenas/arena_look.tres).
#
# Each wall surface type gets its own read from the camera, because the type
# changes gameplay (art bible section 5):
# - CONCRETE: chunky brick with mortar, plaster wear, grime and graffiti murals.
# - PADDED: painted steel frame holding padded cushions, rivets, chipped paint
#   and a hazard band at the foot.
# - CHAINLINK: see-through diamond wire between galvanized posts and rails.
class_name ArenaLook
extends Resource

@export_group("Brick (concrete walls)")
@export var brick_a: Color = Color(0.55, 0.16, 0.1)
@export var brick_b: Color = Color(0.72, 0.3, 0.14)
@export var mortar_color: Color = Color(0.3, 0.28, 0.26)
@export var plaster_color: Color = Color(0.78, 0.74, 0.66)
## Brick width and height in meters. Chunky on purpose, so they read from the camera.
@export var brick_size_m: Vector2 = Vector2(0.6, 0.24)

@export_group("Padded steel (padded walls)")
@export var pad_a: Color = Color(0.95, 0.4, 0.06)
@export var pad_b: Color = Color(0.1, 0.17, 0.28)
@export var steel_color: Color = Color(0.22, 0.23, 0.25)
@export var bare_steel_color: Color = Color(0.6, 0.61, 0.63)
@export var hazard_color: Color = Color(1.0, 0.78, 0.05)
## One cushion and its steel post, in meters.
@export var pad_width_m: float = 2.4

@export_group("Chain-link")
@export var wire_color: Color = Color(0.66, 0.7, 0.74)
## Diamond size and wire thickness in meters, oversized so the mesh reads far away.
@export var link_size_m: float = 0.14
@export var wire_width_m: float = 0.018
@export var post_spacing_m: float = 3.0
## Visible thickness of a chain-link fence. Its collision box keeps
## Field.WALL_THICKNESS_M.
@export var chainlink_mesh_thickness_m: float = 0.04

@export_group("Wear")
## 0 = clean, 1 = wrecked. Drives plaster patches, chips, grime and streaks.
@export_range(0.0, 1.0) var wear: float = 0.6
@export var grime_color: Color = Color(0.07, 0.06, 0.05)

@export_group("Murals (concrete walls)")
## Mural height as a share of the wall height.
@export_range(0.1, 1.0) var mural_height_share: float = 0.75
## Center-to-center distance between murals along a wall, in meters.
@export var mural_pitch_m: float = 9.0
## Murals stay this far from a corner, in meters.
@export var mural_corner_gap_m: float = 2.5

@export_group("Floodlights")
## Energy of each tower's spot light.
@export var floodlight_energy: float = 2.6
@export var floodlight_color: Color = Color(1.0, 0.92, 0.78)
## Lamp-bank flare card on each tower: size in meters and HDR brightness, so it
## blooms.
@export var flare_size_m: Vector2 = Vector2(7.0, 3.5)
@export var flare_energy: float = 4.0
@export var flare_color: Color = Color(1.0, 0.86, 0.62)


## The default look every arena uses today.
static func default_look() -> ArenaLook:
	return load("res://data/arenas/arena_look.tres") as ArenaLook
