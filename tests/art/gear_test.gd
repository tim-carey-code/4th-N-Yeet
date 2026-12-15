# Gear meshes (issue #126): named pieces on the shared skeleton, inside budget.
class_name GearTest
extends GdUnitTestSuite

const PLAYER := preload("res://assets/characters/base_player.glb")
const COLORS := preload("res://data/teams/uniform_wreckers_home.tres")
const MAX_GEAR_TRIANGLES := 5000


func test_equip_puts_every_piece_on_the_character_skeleton() -> void:
	var player: Node = auto_free(PLAYER.instantiate())
	var added := Gear.equip(player, COLORS)
	assert_array(added.keys()).contains_exactly(["Gear_Jersey"])
	var skeleton: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
	var triangles := 0
	for mesh: MeshInstance3D in added.values():
		assert_object(mesh.get_parent()).is_same(skeleton)
		for bind in mesh.skin.get_bind_count():
			assert_int(skeleton.find_bone(mesh.skin.get_bind_name(bind))).is_greater_equal(0)
		for surface in mesh.mesh.get_surface_count():
			triangles += mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX].size() / 3
	assert_int(triangles).is_less_equal(MAX_GEAR_TRIANGLES)


func test_nobody_wears_a_helmet_so_the_hair_stays_on_show() -> void:
	var player: Node = auto_free(PLAYER.instantiate())
	Gear.equip(player, COLORS)
	assert_bool(player.find_child("HairMesh", true, false).visible).is_true()
	assert_object(player.find_child("Gear_Helmet", true, false)).is_null()


# --- Issue #196: dressing a match player ---

const CAPSULE := preload("res://scenes/match/player_capsule.tscn")
const BANDITS := preload("res://data/teams/uniform_bandits_home.tres")


func _capsule() -> PlayerController:
	var body := CAPSULE.instantiate() as PlayerController
	add_child(body)
	return auto_free(body)


func _gear_meshes(body: Node) -> Array:
	return body.find_children("Gear_*", "MeshInstance3D", true, false)


func test_dress_colours_the_body_and_puts_the_fitted_jersey_on_it() -> void:
	var body := _capsule()
	var added := Gear.dress(body, COLORS, 23)
	# The bulky body (#793): a fitted tank, no helmet, no cleats.
	assert_array(added.keys()).contains_exactly(["Gear_Jersey"])
	assert_array(_gear_meshes(body)).has_size(1)
	var jersey_mesh := added["Gear_Jersey"] as MeshInstance3D
	var cloth := jersey_mesh.material_override as ShaderMaterial
	assert_object(cloth.get_shader_parameter("primary_color")).is_equal(COLORS.primary)
	assert_int(cloth.get_shader_parameter("jersey_number")).is_equal(23)
	assert_float(cloth.get_shader_parameter("print_top")).is_equal(Gear.PRINT_TOP)
	var jersey := (body.find_child("BodyMesh", true, false) as MeshInstance3D).material_override as ShaderMaterial
	assert_object(jersey.get_shader_parameter("primary_color")).is_equal(COLORS.primary)
	assert_object(jersey.get_shader_parameter("secondary_color")).is_equal(COLORS.secondary)
	assert_object(jersey.get_shader_parameter("trim_color")).is_equal(COLORS.trim)
	# no helmets: the hair stays on show
	assert_bool(body.find_child("HairMesh", true, false).visible).is_true()


func test_dress_adds_no_physics_nodes() -> void:
	var body := _capsule()
	var before := body.find_children("*", "CollisionObject3D", true, false).size() \
		+ body.find_children("*", "CollisionShape3D", true, false).size()
	Gear.dress(body, COLORS)
	var after := body.find_children("*", "CollisionObject3D", true, false).size() \
		+ body.find_children("*", "CollisionShape3D", true, false).size()
	assert_int(after).is_equal(before)


func test_dressing_twice_recolours_and_never_doubles_the_jersey() -> void:
	var body := _capsule()
	Gear.dress(body, COLORS)
	Gear.dress(body, BANDITS)
	assert_array(_gear_meshes(body)).has_size(1)
	var jersey := (body.find_child("BodyMesh", true, false) as MeshInstance3D).material_override as ShaderMaterial
	assert_object(jersey.get_shader_parameter("primary_color")).is_equal(BANDITS.primary)


func test_two_teams_get_their_own_body_colours() -> void:
	var a := _capsule()
	var b := _capsule()
	Gear.dress(a, COLORS)
	Gear.dress(b, BANDITS)
	var body_a := (a.find_child("BodyMesh", true, false) as MeshInstance3D).material_override as ShaderMaterial
	var body_b := (b.find_child("BodyMesh", true, false) as MeshInstance3D).material_override as ShaderMaterial
	assert_object(body_a.get_shader_parameter("primary_color")) \
		.is_not_equal(body_b.get_shader_parameter("primary_color"))


func test_numbered_jerseys_share_the_skinned_mesh_and_keep_its_lods() -> void:
	var source: Node = auto_free(Gear.SCENE.instantiate())
	var original := source.find_child("Gear_Jersey", true, false) as MeshInstance3D
	var a: MeshInstance3D = Gear.equip(_capsule(), COLORS, ["Gear_Jersey"])["Gear_Jersey"]
	var b: MeshInstance3D = Gear.equip(_capsule(), BANDITS, ["Gear_Jersey"])["Gear_Jersey"]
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
