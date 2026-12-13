# Tests for Advanced Video settings (51 live options), applier, and menu (#692).
class_name AdvancedVideoTest
extends GdUnitTestSuite

const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const EventsScript := preload("res://scripts/autoload/events.gd")


func _make_settings() -> Node:
	var bus: Node = auto_free(EventsScript.new())
	var gs: Node = auto_free(GameSettingsScript.new())
	gs.events = bus
	gs.settings_path = "user://advanced_video_test_%d.cfg" % randi()
	gs.save_delay = 0.0
	gs.load_settings()
	return gs


func _make_scene_root() -> Dictionary:
	var root: Node3D = auto_free(Node3D.new())
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	var sun := DirectionalLight3D.new()
	var cam := Camera3D.new()
	cam.set_script(load("res://scripts/match/match_camera.gd"))
	root.add_child(world)
	root.add_child(sun)
	root.add_child(cam)
	return {"root": root, "world": world, "sun": sun, "cam": cam}


func test_default_settings_include_at_least_50_advanced_video_options() -> void:
	assert_int(AdvancedVideoApplier.SETTING_DEFS.size()).is_greater_equal(50)
	var gs := _make_settings()
	for def: Dictionary in AdvancedVideoApplier.SETTING_DEFS:
		var key: StringName = def["key"]
		assert_bool(gs.has_setting(AdvancedVideoApplier.SECTION, key)) \
				.override_failure_message("Missing default for %s" % key).is_true()


func test_vsync_mode_and_debug_draw_removed_and_video_vsync_preserved() -> void:
	var gs := _make_settings()
	assert_bool(gs.has_setting(AdvancedVideoApplier.SECTION, &"vsync_mode")).is_false()
	assert_bool(gs.has_setting(AdvancedVideoApplier.SECTION, &"debug_draw")).is_false()
	gs.set_value(&"video", &"vsync", false)
	AdvancedVideoApplier.apply(gs)
	assert_bool(bool(gs.get_value(&"video", &"vsync"))).is_false()


func test_applier_updates_environment_sun_camera_and_resets() -> void:
	var gs := _make_settings()
	var scene := _make_scene_root()
	var root: Node3D = scene["root"]
	var world: WorldEnvironment = scene["world"]
	var sun: DirectionalLight3D = scene["sun"]
	var cam: Camera3D = scene["cam"]
	add_child(root)

	gs.set_value(AdvancedVideoApplier.SECTION, &"lighting_preset", &"golden_hour")
	gs.set_value(AdvancedVideoApplier.SECTION, &"ssao_enabled", true)
	gs.set_value(AdvancedVideoApplier.SECTION, &"ssil_enabled", true)
	gs.set_value(AdvancedVideoApplier.SECTION, &"sdfgi_enabled", true)
	gs.set_value(AdvancedVideoApplier.SECTION, &"ssr_enabled", true)
	gs.set_value(AdvancedVideoApplier.SECTION, &"glow_enabled", true)
	gs.set_value(AdvancedVideoApplier.SECTION, &"color_adjustments", true)
	gs.set_value(AdvancedVideoApplier.SECTION, &"volumetric_fog", true)
	gs.set_value(AdvancedVideoApplier.SECTION, &"camera_fov", 75)
	gs.set_value(AdvancedVideoApplier.SECTION, &"sun_elevation_deg", 30)
	gs.set_value(AdvancedVideoApplier.SECTION, &"sun_energy", 2.0)

	AdvancedVideoApplier.apply(gs, root)

	assert_bool(world.environment.ssao_enabled).is_true()
	assert_bool(world.environment.ssil_enabled).is_true()
	assert_bool(world.environment.sdfgi_enabled).is_true()
	assert_bool(world.environment.ssr_enabled).is_true()
	assert_bool(world.environment.glow_enabled).is_true()
	assert_bool(world.environment.adjustment_enabled).is_true()
	assert_bool(world.environment.volumetric_fog_enabled).is_true()
	assert_float(cam.fov).is_equal_approx(75.0, 0.01)
	assert_float(sun.rotation_degrees.x).is_equal_approx(-30.0, 0.01)
	assert_float(sun.light_energy).is_greater(2.0)

	AdvancedVideoApplier.reset_all(gs)
	AdvancedVideoApplier.apply(gs, root)
	assert_bool(world.environment.ssao_enabled).is_false()
	assert_float(cam.fov).is_equal_approx(60.0, 0.01)


func test_camera_fov_persists_across_step_camera_frames() -> void:
	var gs := _make_settings()
	var scene := _make_scene_root()
	var root: Node3D = scene["root"]
	var cam: MatchCamera = scene["cam"] as MatchCamera
	add_child(root)

	gs.set_value(AdvancedVideoApplier.SECTION, &"camera_fov", 90)
	AdvancedVideoApplier.apply(gs, root)
	for _i in 180:
		cam.step_camera(1.0 / 60.0)
	assert_float(cam.fov).is_equal_approx(90.0, 0.05)

	AdvancedVideoApplier.reset_all(gs)
	AdvancedVideoApplier.apply(gs, root)
	for _i in 180:
		cam.step_camera(1.0 / 60.0)
	assert_float(cam.fov).is_equal_approx(60.0, 0.05)


func test_defaults_preserve_arena_lighting_and_weather_dimming() -> void:
	var gs := _make_settings()
	var scene := _make_scene_root()
	var root: Node3D = scene["root"]
	var world: WorldEnvironment = scene["world"]
	var sun: DirectionalLight3D = scene["sun"]

	var arena_ambient := Color(0.22, 0.33, 0.44)
	var arena_sun_color := Color(0.95, 0.85, 0.7)
	var arena_sun_rot := Vector3(-62.0, 125.0, 0.0)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = arena_ambient
	world.environment.ambient_light_energy = 0.65
	sun.light_color = arena_sun_color
	sun.light_energy = 0.72
	sun.rotation_degrees = arena_sun_rot
	add_child(root)

	AdvancedVideoApplier.apply(gs, root)

	assert_int(world.environment.ambient_light_source).is_equal(Environment.AMBIENT_SOURCE_COLOR)
	assert_bool(world.environment.ambient_light_color.is_equal_approx(arena_ambient)).is_true()
	assert_float(world.environment.ambient_light_energy).is_equal_approx(0.65, 0.001)
	assert_bool(sun.light_color.is_equal_approx(arena_sun_color)).is_true()
	assert_float(sun.light_energy).is_equal_approx(0.72, 0.001)
	assert_bool(sun.rotation_degrees.is_equal_approx(arena_sun_rot)).is_true()


func test_default_lighting_preset_restores_original_colors() -> void:
	var gs := _make_settings()
	var scene := _make_scene_root()
	var root: Node3D = scene["root"]
	var world: WorldEnvironment = scene["world"]
	var sun: DirectionalLight3D = scene["sun"]

	var orig_ambient := Color(0.62, 0.55, 0.68)
	var orig_sun := Color(1.0, 0.86, 0.72)
	world.environment.ambient_light_color = orig_ambient
	world.environment.ambient_light_energy = 0.8
	sun.light_color = orig_sun
	sun.light_energy = 1.1
	add_child(root)

	gs.set_value(AdvancedVideoApplier.SECTION, &"lighting_preset", &"golden_hour")
	AdvancedVideoApplier.apply(gs, root)
	assert_bool(sun.light_color.is_equal_approx(orig_sun)).is_false()
	assert_bool(world.environment.ambient_light_color.is_equal_approx(orig_ambient)).is_false()

	gs.set_value(AdvancedVideoApplier.SECTION, &"lighting_preset", &"default")
	AdvancedVideoApplier.apply(gs, root)
	assert_bool(sun.light_color.is_equal_approx(orig_sun)).is_true()
	assert_float(sun.light_energy).is_equal_approx(1.1, 0.001)
	assert_bool(world.environment.ambient_light_color.is_equal_approx(orig_ambient)).is_true()
	assert_float(world.environment.ambient_light_energy).is_equal_approx(0.8, 0.001)


func test_physics_interpolation_toggles_scene_tree() -> void:
	var gs := _make_settings()
	assert_bool(bool(gs.get_value(AdvancedVideoApplier.SECTION, &"physics_interp"))).is_true()
	var tree := get_tree()
	var saved := tree.physics_interpolation

	gs.set_value(AdvancedVideoApplier.SECTION, &"physics_interp", false)
	AdvancedVideoApplier.apply(gs)
	assert_bool(tree.physics_interpolation).is_false()

	gs.set_value(AdvancedVideoApplier.SECTION, &"physics_interp", true)
	AdvancedVideoApplier.apply(gs)
	assert_bool(tree.physics_interpolation).is_true()
	tree.physics_interpolation = saved


func test_options_menu_focus_chain_and_hiding_frees_advanced_video() -> void:
	var gs := _make_settings()
	var opts: OptionsMenu = auto_free(OptionsMenu.new())
	opts.settings = gs
	add_child(opts)
	opts.open()
	opts.switch_tab(&"video")

	var focusables := opts.get_focusables()
	var adv_btn := opts.get_advanced_video_button()
	var vsync_row := opts.get_row(&"vsync")
	var back_btn := opts.get_back_button()
	var vsync_idx := focusables.find(vsync_row)
	var adv_idx := focusables.find(adv_btn)
	var back_idx := focusables.find(back_btn)
	assert_int(adv_idx).is_equal(vsync_idx + 1)
	assert_int(back_idx).is_equal(adv_idx + 1)
	assert_object(vsync_row.get_node_or_null(vsync_row.get_focus_neighbor(SIDE_BOTTOM))).is_same(adv_btn)
	assert_object(adv_btn.get_node_or_null(adv_btn.get_focus_neighbor(SIDE_BOTTOM))).is_same(back_btn)

	var adv: AdvancedVideoMenu = opts.open_advanced_video()
	assert_bool(is_instance_valid(adv)).is_true()
	assert_int(adv.row_count()).is_equal(AdvancedVideoApplier.SETTING_DEFS.size())

	# Simulate Match.resume_game() hiding OptionsMenu while AdvancedVideoMenu is open.
	opts.close_advanced_video()
	opts.visible = false
	assert_bool(adv.is_queued_for_deletion()).is_true()


func test_backward_stepping_fsr_clamp_and_translation_keys() -> void:
	var gs := _make_settings()
	var opts: OptionsMenu = auto_free(OptionsMenu.new())
	opts.settings = gs
	add_child(opts)

	var adv: AdvancedVideoMenu = opts.open_advanced_video()
	assert_int(int(adv.step_setting(&"camera_fov", 1))).is_equal(65)
	# Clicking '<' button steps backward cleanly.
	adv.get_prev_button(&"camera_fov").pressed.emit()
	assert_int(int(gs.get_value(AdvancedVideoApplier.SECTION, &"camera_fov"))).is_equal(60)

	# FSR + render_scale > 1.0 clamps to 1.0 without error.
	gs.set_value(AdvancedVideoApplier.SECTION, &"upscaling_mode", &"fsr")
	gs.set_value(AdvancedVideoApplier.SECTION, &"render_scale", 1.5)
	AdvancedVideoApplier.apply(gs)
	assert_float(get_viewport().scaling_3d_scale).is_equal_approx(1.0, 0.001)
	AdvancedVideoApplier.reset_all(gs)
	AdvancedVideoApplier.apply(gs)

	# Every category and option translation key resolves in TranslationServer.
	for def: Dictionary in AdvancedVideoApplier.SETTING_DEFS:
		var cat_key: StringName = def["category_key"]
		var lbl_key: StringName = def["label_key"]
		assert_str(String(TranslationServer.translate(cat_key))).is_not_equal(String(cat_key))
		assert_str(String(TranslationServer.translate(lbl_key))).is_not_equal(String(lbl_key))
