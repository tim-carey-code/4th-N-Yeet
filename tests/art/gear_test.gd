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


# --- Issue #196: dressing a match player ---

const CAPSULE := preload("res://scenes/match/player_capsule.tscn")
const BANDITS := preload("res://data/teams/uniform_bandits_home.tres")


func _capsule() -> PlayerController:
	var body := CAPSULE.instantiate() as PlayerController
	add_child(body)
	return auto_free(body)


func _gear_meshes(body: Node) -> Array:
	return body.find_children("Gear_*", "MeshInstance3D", true, false)


func test_dress_puts_the_team_gear_and_jersey_on_the_capsule_player() -> void:
	var body := _capsule()
	var added := Gear.dress(body, COLORS)
	assert_array(added.keys()).contains_exactly_in_any_order(["Gear_Jersey", "Gear_Helmet", "Gear_Cleats"])
	var skeleton: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	for mesh: MeshInstance3D in added.values():
		assert_object(mesh.get_parent()).is_same(skeleton)
		var material := mesh.material_override as ShaderMaterial
		assert_object(material).is_not_null()
		assert_object(material.get_shader_parameter("primary_color")).is_equal(COLORS.primary)
		assert_object(material.get_shader_parameter("secondary_color")).is_equal(COLORS.secondary)
		assert_object(material.get_shader_parameter("trim_color")).is_equal(COLORS.trim)
	var jersey := (body.find_child("BodyMesh", true, false) as MeshInstance3D).material_override as ShaderMaterial
	assert_object(jersey.get_shader_parameter("primary_color")).is_equal(COLORS.primary)
	assert_bool(body.find_child("HairMesh", true, false).visible).is_false()


func test_dress_adds_no_physics_nodes() -> void:
	var body := _capsule()
	var before := body.find_children("*", "CollisionObject3D", true, false).size() \
		+ body.find_children("*", "CollisionShape3D", true, false).size()
	Gear.dress(body, COLORS)
	var after := body.find_children("*", "CollisionObject3D", true, false).size() \
		+ body.find_children("*", "CollisionShape3D", true, false).size()
	assert_int(after).is_equal(before)


func test_dressing_twice_replaces_the_gear_instead_of_doubling_it() -> void:
	var body := _capsule()
	Gear.dress(body, COLORS)
	Gear.dress(body, BANDITS)
	var meshes := _gear_meshes(body)
	assert_int(meshes.size()).is_equal(3)
	for mesh: MeshInstance3D in meshes:
		assert_object((mesh.material_override as ShaderMaterial).get_shader_parameter("primary_color")) \
			.is_equal(BANDITS.primary)


func test_two_teams_get_their_own_gear_colours() -> void:
	var a := _capsule()
	var b := _capsule()
	Gear.dress(a, COLORS)
	Gear.dress(b, BANDITS)
	var helmet_a := a.find_child("Gear_Helmet", true, false) as MeshInstance3D
	var helmet_b := b.find_child("Gear_Helmet", true, false) as MeshInstance3D
	assert_object((helmet_a.material_override as ShaderMaterial).get_shader_parameter("primary_color")) \
		.is_not_equal((helmet_b.material_override as ShaderMaterial).get_shader_parameter("primary_color"))


func test_numbered_jerseys_share_the_skinned_mesh_and_keep_its_lods() -> void:
	var source: Node = auto_free(Gear.SCENE.instantiate())
	var original := source.find_child("Gear_Jersey", true, false) as MeshInstance3D
	var a: MeshInstance3D = Gear.dress(_capsule(), COLORS, 0)["Gear_Jersey"]
	var b: MeshInstance3D = Gear.dress(_capsule(), BANDITS, 99)["Gear_Jersey"]
	assert_object(a.mesh).is_same(b.mesh)
	assert_object(a.material_override).is_not_same(b.material_override)
	assert_int(a.mesh.get_surface_count()).is_equal(original.mesh.get_surface_count())
	for surface in a.mesh.get_surface_count():
		var arrays := a.mesh.surface_get_arrays(surface)
		var base := original.mesh.surface_get_arrays(surface)
		assert_object(arrays[Mesh.ARRAY_INDEX]).is_equal(base[Mesh.ARRAY_INDEX])
		assert_object(arrays[Mesh.ARRAY_BONES]).is_equal(base[Mesh.ARRAY_BONES])
		assert_int(arrays[Mesh.ARRAY_CUSTOM0].size()).is_equal(base[Mesh.ARRAY_VERTEX].size() * 3)
		var lods: Array = RenderingServer.mesh_get_surface(a.mesh.get_rid(), surface).get("lods", [])
		var source_lods: Array = RenderingServer.mesh_get_surface(
				original.mesh.get_rid(), surface).get("lods", [])
		assert_array(lods).is_equal(source_lods)
