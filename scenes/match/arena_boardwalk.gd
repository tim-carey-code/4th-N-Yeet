# Boardwalk buildings and props behind the end apron (issue #448): a weathered
# brick warehouse, the Neon Raccoon arcade storefront, a hot dog stand, a ticket
# booth and an arcade cabinet, one set at each end, all facing the field.
#
# Built by ArenaDressing._build(). Visual only: no collision shapes, no bodies,
# and everything sits behind the back of the street apron, outside the walls and
# out of the gameplay camera's way. Every model faces +Z, base on Y = 0, origin
# at the bottom centre (tools/python/bake_prop.py).
#
# Cost: 10 model instances (about 44k triangles in total, one draw each for the
# few surfaces) plus one MultiMesh of warm string-light bulbs. No real lights
# (Steam Deck, Compatibility renderer): the bulbs are unshaded emissive spheres.
#
# Every number marked GUESS is a tuning value for the Art Director to adjust by eye.
class_name ArenaBoardwalk
extends Node3D

const DIR := "res://assets/arenas/"
## Model name, then its baked size in meters (X, Y, Z), for tests and placement.
const SIZES := {
	"weathered_building": Vector3(16.0, 11.0, 15.0),
	"neon_racoon_arcade": Vector3(12.0, 7.2, 10.2),
	"hot_dog_stand": Vector3(4.0, 2.44, 3.09),
	"neon_ticket_booth": Vector3(3.0, 3.17, 3.13),
	"arcade_console": Vector3(2.22, 4.5, 2.71),
}
## Triangle budgets the baked models were made to (checked by tests).
const MAX_TRIS := {
	"weathered_building": 6000,
	"neon_racoon_arcade": 6000,
	"hot_dog_stand": 3500,
	"neon_ticket_booth": 3500,
	"arcade_console": 3000,
}

## Gap between the back of the street apron and the small props, and the row of
## buildings behind them, in meters. GUESS.
const SMALL_GAP_M := 0.8
const BUILDING_GAP_M := 5.5
## The small props stand on a deck as high as the loading docks, so they show
## above the crowd line instead of hiding behind the stands. Depth in meters. GUESS.
const DECK_DEPTH_M := 4.4
const DECK_MARGIN_M := 0.6
const DECK_COLOR := Color(0.16, 0.17, 0.19)
## Sideways gap between the hoop gate's edge and the nearest prop, in meters. GUESS.
const BOARD_CLEAR_M := 2.0

## String lights: warm bulbs hung in a shallow curve along a front eave, in the
## model's own space (measured on the baked models). GUESS tuning.
const BULB_RADIUS_M := 0.07
const BULB_COUNT := 9
const BULB_SAG_M := 0.12
const BULB_COLOR := Color(1.0, 0.72, 0.32)
const BULB_ENERGY := 2.5
## model name -> [x_from, x_to, y, z]
const LIGHT_STRINGS := {
	"hot_dog_stand": [-1.2, 1.8, 1.7, 1.02],
	"neon_ticket_booth": [-1.2, 1.2, 1.9, 1.5],
}

## Where each model went, as [name, world Transform3D]. Kept for tests.
var placements: Array = []
## World position of every bulb, kept for tests (a headless MultiMesh keeps none).
var bulb_positions: Array[Vector3] = []

var _board_half_w := 7.0
var _deck_h := 0.0
## Deck boxes as [center, size], kept for tests.
var decks: Array = []


## `half` is half the playing area (X, Z), `stands_back_m` the distance from the
## play area's edge to the back of the stands, `board_width_m` the hoop gate's
## width and `stands_h_m` the height of the loading docks.
static func create(half: Vector2, stands_back_m: float, board_width_m: float, stands_h_m: float) -> ArenaBoardwalk:
	var b := ArenaBoardwalk.new()
	b.name = "Boardwalk"
	b._board_half_w = board_width_m / 2.0
	b._deck_h = stands_h_m
	b._build(half, stands_back_m)
	return b


func _build(half: Vector2, stands_back_m: float) -> void:
	var bulbs: Array[Transform3D] = []
	var back := half.y + stands_back_m
	for sign_z: float in [-1.0, 1.0]:
		# Mirror the layout at the far end so the two ends are not identical.
		var side := -sign_z
		var yaw := 0.0 if sign_z < 0.0 else PI
		var small_z := sign_z * (back + SMALL_GAP_M + 1.55)
		var near_x := _board_half_w + BOARD_CLEAR_M
		# Small props flank the hoop gate: hot dog stand and cabinet on one side, ticket booth on the other.
		_place("hot_dog_stand", Vector3(side * (near_x + SIZES["hot_dog_stand"].x / 2.0), _deck_h, small_z), yaw, bulbs)
		_place("arcade_console", Vector3(side * (near_x + SIZES["hot_dog_stand"].x + 1.0 + SIZES["arcade_console"].x / 2.0), _deck_h, small_z), yaw, bulbs)
		_place("neon_ticket_booth", Vector3(-side * (near_x + SIZES["neon_ticket_booth"].x / 2.0), _deck_h, small_z), yaw, bulbs)
		var cluster := SIZES["hot_dog_stand"].x + 1.0 + SIZES["arcade_console"].x
		_deck(back, sign_z, side * near_x, side * (near_x + cluster))
		_deck(back, sign_z, -side * near_x, -side * (near_x + SIZES["neon_ticket_booth"].x))
		# Big buildings in a row behind them, one on each side of the hoop gate.
		var row_z := back + BUILDING_GAP_M
		_place("weathered_building", Vector3(side * (near_x + SIZES["weathered_building"].x / 2.0), 0, sign_z * (row_z + SIZES["weathered_building"].z / 2.0)), yaw, bulbs)
		_place("neon_racoon_arcade", Vector3(-side * (near_x + SIZES["neon_racoon_arcade"].x / 2.0), 0, sign_z * (row_z + SIZES["neon_racoon_arcade"].z / 2.0)), yaw, bulbs)
	_build_bulbs(bulbs)


## A flat block behind the end apron, flush with the top tier, between world X `x0` and `x1`.
func _deck(back: float, sign_z: float, x0: float, x1: float) -> void:
	var lo := minf(x0, x1) - DECK_MARGIN_M
	var hi := maxf(x0, x1) + DECK_MARGIN_M
	var size := Vector3(hi - lo, _deck_h, DECK_DEPTH_M)
	var center := Vector3((lo + hi) / 2.0, _deck_h / 2.0, sign_z * (back + DECK_DEPTH_M / 2.0))
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = DECK_COLOR
	var mi := MeshInstance3D.new()
	mi.name = "Deck_%d" % decks.size()
	mi.mesh = box
	mi.material_override = mat
	mi.position = center
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	decks.append([center, size])


func _place(model: String, pos: Vector3, yaw: float, bulbs: Array[Transform3D]) -> void:
	var scene := load("%s%s.glb" % [DIR, model]) as PackedScene
	if scene == null:
		push_warning("ArenaBoardwalk: missing %s" % model)
		return
	var node := scene.instantiate() as Node3D
	node.name = "%s_%d" % [model.to_pascal_case(), placements.size()]
	node.position = pos
	node.rotation.y = yaw
	add_child(node)
	placements.append([model, node.transform])
	if LIGHT_STRINGS.has(model):
		var s: Array = LIGHT_STRINGS[model]
		for i in BULB_COUNT:
			var t := float(i) / float(BULB_COUNT - 1)
			var local := Vector3(lerpf(s[0], s[1], t), s[2] - BULB_SAG_M * 4.0 * t * (1.0 - t), s[3])
			bulbs.append(Transform3D(Basis.IDENTITY, node.transform * local))


## One MultiMesh for every bulb: a single draw call, no lights, no shadows.
func _build_bulbs(bulbs: Array[Transform3D]) -> void:
	if bulbs.is_empty():
		return
	var sphere := SphereMesh.new()
	sphere.radius = BULB_RADIUS_M
	sphere.height = BULB_RADIUS_M * 2.0
	sphere.radial_segments = 6
	sphere.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = BULB_COLOR
	mat.emission_enabled = true
	mat.emission = BULB_COLOR
	mat.emission_energy_multiplier = BULB_ENERGY
	sphere.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere
	mm.instance_count = bulbs.size()
	for i in bulbs.size():
		mm.set_instance_transform(i, bulbs[i])
		bulb_positions.append(bulbs[i].origin)
	var node := MultiMeshInstance3D.new()
	node.name = "Bulbs"
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
