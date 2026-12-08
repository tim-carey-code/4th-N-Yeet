# Gear meshes (issue #126): named pieces on the shared skeleton, inside budget.
class_name GearTest
extends GdUnitTestSuite

const PLAYER := preload("res://assets/characters/base_player.glb")
const COLORS := preload("res://data/teams/uniform_wreckers_home.tres")
const MAX_GEAR_TRIANGLES := 5000


func test_equip_puts_every_piece_on_the_character_skeleton() -> void:
	var player: Node = auto_free(PLAYER.instantiate())
	var added := Gear.equip(player, COLORS)
	assert_array(added.keys()).contains_exactly_in_any_order(
		["Gear_Jersey", "Gear_Helmet", "Gear_Cleats"])
	var skeleton: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
	var triangles := 0
	for mesh: MeshInstance3D in added.values():
		assert_object(mesh.get_parent()).is_same(skeleton)
		for bind in mesh.skin.get_bind_count():
			assert_int(skeleton.find_bone(mesh.skin.get_bind_name(bind))).is_greater_equal(0)
		for surface in mesh.mesh.get_surface_count():
			triangles += mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX].size() / 3
	assert_int(triangles).is_less_equal(MAX_GEAR_TRIANGLES)


func test_helmet_hides_hair_and_can_be_left_off() -> void:
	var bare: Node = auto_free(PLAYER.instantiate())
	Gear.equip(bare, COLORS, ["Gear_Jersey"])
	assert_bool(bare.find_child("HairMesh", true, false).visible).is_true()
	var helmeted: Node = auto_free(PLAYER.instantiate())
	Gear.equip(helmeted, COLORS, ["Gear_Helmet"])
	assert_bool(helmeted.find_child("HairMesh", true, false).visible).is_false()
