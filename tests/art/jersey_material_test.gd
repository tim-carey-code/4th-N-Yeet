# Checks for the jersey colour-mask shader (issue #127): team colours load from
# data/teams/, the material carries them, and the mask has the channels the
# shader expects.
class_name JerseyMaterialTest
extends GdUnitTestSuite

const TEAM_DIR := "res://data/teams"
const PLAYER := "res://assets/characters/base_player.glb"


func _uniform_paths() -> Array[String]:
	var paths: Array[String] = []
	for file_name in DirAccess.get_files_at(TEAM_DIR):
		if file_name.begins_with("uniform_") and file_name.ends_with(".tres"):
			paths.append("%s/%s" % [TEAM_DIR, file_name])
	return paths


func test_team_uniforms_load_from_data() -> void:
	var paths := _uniform_paths()
	assert_int(paths.size()).is_greater_equal(4)
	for path in paths:
		var colors := load(path) as UniformColors
		assert_object(colors).is_not_null()
		assert_str(colors.label).is_not_empty()
		assert_float(colors.primary.a).is_equal(1.0)


func test_home_kits_differ_between_teams() -> void:
	var wreckers := load("%s/uniform_wreckers_home.tres" % TEAM_DIR) as UniformColors
	var bandits := load("%s/uniform_bandits_home.tres" % TEAM_DIR) as UniformColors
	assert_bool(wreckers.primary.is_equal_approx(bandits.primary)).is_false()
	assert_bool(wreckers.secondary.is_equal_approx(bandits.secondary)).is_false()
	assert_bool(wreckers.trim.is_equal_approx(bandits.trim)).is_false()


func test_material_carries_the_team_colours() -> void:
	var colors := load("%s/uniform_bandits_home.tres" % TEAM_DIR) as UniformColors
	var material := JerseyMaterial.build(colors)
	assert_object(material.shader).is_not_null()
	assert_that(material.get_shader_parameter("primary_color")).is_equal(colors.primary)
	assert_that(material.get_shader_parameter("secondary_color")).is_equal(colors.secondary)
	assert_that(material.get_shader_parameter("trim_color")).is_equal(colors.trim)
	assert_object(material.get_shader_parameter("mask_texture")).is_not_null()


func test_two_teams_get_separate_materials() -> void:
	var a := JerseyMaterial.build(load("%s/uniform_wreckers_home.tres" % TEAM_DIR))
	var b := JerseyMaterial.build(load("%s/uniform_bandits_home.tres" % TEAM_DIR))
	assert_bool(a == b).is_false()
	assert_bool(a.shader == b.shader).is_true()
	assert_bool(a.get_shader_parameter("primary_color") == b.get_shader_parameter("primary_color")).is_false()


func test_apply_tints_only_the_body_mesh() -> void:
	var player := auto_free(load(PLAYER).instantiate()) as Node3D
	add_child(player)
	var colors := load("%s/uniform_wreckers_home.tres" % TEAM_DIR) as UniformColors
	var material := JerseyMaterial.apply(player, colors)
	assert_object(material).is_not_null()
	var body := player.find_child("BodyMesh", true, false) as MeshInstance3D
	var head := player.find_child("HeadMesh", true, false) as MeshInstance3D
	assert_object(body.material_override).is_same(material)
	assert_object(head.material_override).is_null()


func test_apply_without_a_body_mesh_returns_null() -> void:
	var empty := auto_free(Node3D.new()) as Node3D
	var colors := load("%s/uniform_wreckers_home.tres" % TEAM_DIR) as UniformColors
	assert_object(JerseyMaterial.apply(empty, colors)).is_null()


func test_mask_covers_each_region_and_leaves_skin_alone() -> void:
	var image := JerseyMaterial.MASK.get_image()
	if image.is_compressed():
		image.decompress()
	var primary := 0
	var secondary := 0
	var trim := 0
	var none := 0
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			var c := image.get_pixel(x, y)
			if c.r > 0.5:
				primary += 1
			elif c.g > 0.5:
				secondary += 1
			elif c.b > 0.5:
				trim += 1
			else:
				none += 1
	assert_int(primary).is_greater(0)
	assert_int(secondary).is_greater(0)
	assert_int(trim).is_greater(0)
	# Skin, hair and unused atlas space must stay untouched: the bulky body's texture is
	# a tight atlas (tank, shorts and shoes are about half of it), so require a big share.
	assert_int(none).is_greater((primary + secondary + trim) / 2)
