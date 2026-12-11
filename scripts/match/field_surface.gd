# Neon Raccoon Boardwalk field look (issue #445): textured turf and end zones,
# the midfield raccoon logo and graffiti decals. Visual only, no collision; the
# gameplay field size comes from ArenaData and is never changed here.
# Textures: assets/arenas/field/ (AI-generated, prompts in art/prompts/arenas/field_surface.md).
class_name FieldSurface
extends RefCounted

const TURF_TEX := preload("res://assets/arenas/field/turf_teal.png")
const END_ZONE_TEX := preload("res://assets/arenas/field/endzone_tan.png")
const LOGO_TEX := preload("res://assets/arenas/field/raccoon_logo.png")
const GRAFFITI_TEXTURES: Array[Texture2D] = [
	preload("res://assets/arenas/field/graffiti_0.png"),
	preload("res://assets/arenas/field/graffiti_1.png"),
	preload("res://assets/arenas/field/graffiti_2.png"),
	preload("res://assets/arenas/field/graffiti_3.png"),
	preload("res://assets/arenas/field/graffiti_4.png"),
	preload("res://assets/arenas/field/graffiti_5.png"),
	preload("res://assets/arenas/field/graffiti_6.png"),
	preload("res://assets/arenas/field/graffiti_7.png"),
]

## One texture tile covers this many meters, so the stripes read as mown bands.
const TURF_TILE_M := 16.0
## Darkens the turf toward the concept's deep teal; the arena lights are warm.
const TURF_TINT := Color(0.6, 0.72, 0.7)
const END_ZONE_TILE_M := 12.0
## Logo diameter as a share of the field width.
const LOGO_WIDTH_SHARE := 0.32
const LOGO_LIFT_M := 0.006
const GRAFFITI_LIFT_M := 0.005
const GRAFFITI_ALPHA := 0.8


## Textured material for turf or end-zone planes; `size_m` sets the tiling.
static func tiled_material(tex: Texture2D, size_m: Vector2, tile_m: float, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.texture_repeat = true
	m.uv1_scale = Vector3(size_m.x / tile_m, size_m.y / tile_m, 1.0)
	m.albedo_color = tint
	return m


static func turf_material(size_m: Vector2) -> StandardMaterial3D:
	return tiled_material(TURF_TEX, size_m, TURF_TILE_M, TURF_TINT)


static func end_zone_material(size_m: Vector2) -> StandardMaterial3D:
	return tiled_material(END_ZONE_TEX, size_m, END_ZONE_TILE_M)


## Logo and graffiti, as a node under the field's Built root. Deterministic: the
## same arena always gets the same splashes.
static func build_decals(arena: ArenaData) -> Node3D:
	var root := Node3D.new()
	root.name = "SurfaceDecals"
	var field_w := arena.field_width_m()
	var logo_d := minf(field_w * LOGO_WIDTH_SHARE * 1.0, arena.field_length_m() * 0.4)
	root.add_child(_decal("RaccoonLogo", LOGO_TEX, Vector2(logo_d, logo_d),
		Vector3(0, LOGO_LIFT_M, 0), PI, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 445
	var half_len := arena.total_length_m() / 2.0
	var half_w := field_w / 2.0
	var count := 0
	for i in 10:
		# Alternate sides and hug the sidelines / end zones, away from the centre logo.
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * half_w * rng.randf_range(0.45, 0.85)
		var zone := (i % 5) / 4.0
		var z := (zone * 2.0 - 1.0) * (half_len - 4.0) + rng.randf_range(-2.0, 2.0)
		if absf(z) < logo_d * 0.5 + 3.0 and absf(x) < logo_d * 0.5 + 3.0:
			z = signf(z + 0.001) * (logo_d * 0.5 + 4.0)
		var s := rng.randf_range(0.2, 0.32) * field_w
		var tex := GRAFFITI_TEXTURES[i % GRAFFITI_TEXTURES.size()]
		var size := Vector2(s, s * tex.get_height() / tex.get_width())
		root.add_child(_decal("Graffiti_%d" % count, tex, size,
			Vector3(x, GRAFFITI_LIFT_M, z), rng.randf_range(-PI, PI), GRAFFITI_ALPHA))
		count += 1
	return root


static func _decal(node_name: String, tex: Texture2D, size: Vector2, pos: Vector3,
		yaw: float, alpha: float) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var pm := PlaneMesh.new()
	pm.size = size
	mesh.mesh = pm
	mesh.position = pos
	mesh.rotation.y = yaw
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(1, 1, 1, alpha)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material_override = m
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh
