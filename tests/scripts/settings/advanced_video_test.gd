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
	# Back to the shipped defaults: SSAO off, glow on, 60 degree default field of view.
	assert_bool(world.environment.ssao_enabled).is_false()
	assert_bool(world.environment.glow_enabled).is_true()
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
	# Default sun elevation/azimuth (-1/-1) preserves the arena's sun angle.
	assert_bool(sun.rotation_degrees.is_equal_approx(arena_sun_rot)).is_true()
	gs.set_value(AdvancedVideoApplier.SECTION, &"sun_elevation_deg", 75)
	AdvancedVideoApplier.apply(gs, root)
	assert_bool(sun.rotation_degrees.is_equal_approx(Vector3(-75.0, 125.0, 0.0))).is_true()
	gs.set_value(AdvancedVideoApplier.SECTION, &"sun_elevation_deg", -1)
	AdvancedVideoApplier.apply(gs, root)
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
	assert_int(int(adv.step_setting(&"camera_fov", 1))).is_equal(45)
	# Stepping back through the slider's index lands on the previous allowed value.
	assert_int(int(adv.step_setting(&"camera_fov", -1))).is_equal(0)
	assert_int(int(gs.get_value(AdvancedVideoApplier.SECTION, &"camera_fov"))).is_equal(0)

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


func test_safe_out_of_the_box_defaults() -> void:
	var gs := _make_settings()
	assert_int(int(gs.get_value(AdvancedVideoApplier.SECTION, &"camera_fov"))).is_equal(0)
	assert_str(String(gs.get_value(AdvancedVideoApplier.SECTION, &"fps_overlay"))).is_equal("off")
	assert_int(int(gs.get_value(AdvancedVideoApplier.SECTION, &"max_fps"))).is_equal(0)
	assert_bool(bool(gs.get_value(AdvancedVideoApplier.SECTION, &"ssao_enabled"))).is_false()
	assert_str(String(gs.get_value(AdvancedVideoApplier.SECTION, &"ssao_quality"))).is_equal("medium")
	assert_bool(bool(gs.get_value(AdvancedVideoApplier.SECTION, &"glow_enabled"))).is_true()
	assert_str(String(gs.get_value(AdvancedVideoApplier.SECTION, &"msaa_3d"))).is_equal("off")
	assert_str(String(gs.get_value(AdvancedVideoApplier.SECTION, &"screen_space_aa"))).is_equal("fxaa")
	assert_str(String(gs.get_value(AdvancedVideoApplier.SECTION, &"shadow_quality"))).is_equal("soft_low")
	assert_bool(bool(gs.get_value(AdvancedVideoApplier.SECTION, &"debanding"))).is_true()
	assert_bool(bool(gs.get_value(AdvancedVideoApplier.SECTION, &"sdfgi_enabled"))).is_false()
	assert_bool(bool(gs.get_value(AdvancedVideoApplier.SECTION, &"ssr_enabled"))).is_false()
	assert_bool(bool(gs.get_value(AdvancedVideoApplier.SECTION, &"volumetric_fog"))).is_false()
	assert_str(String(gs.get_value(AdvancedVideoApplier.SECTION, &"upscaling_mode"))).is_equal("bilinear")
	assert_int(int(gs.get_value(AdvancedVideoApplier.SECTION, &"sun_elevation_deg"))).is_equal(-1)
	assert_int(int(gs.get_value(AdvancedVideoApplier.SECTION, &"sun_azimuth_deg"))).is_equal(-1)


func test_weather_lighting_does_not_leak_between_environments() -> void:
	var gs := _make_settings()
	var shared_env := Environment.new()
	shared_env.ambient_light_energy = 1.0

	# Match 1: rainy (duplicated Environment dimmed to 0.7)
	var root1: Node3D = auto_free(Node3D.new())
	var world1 := WorldEnvironment.new()
	world1.environment = shared_env.duplicate() as Environment
	world1.environment.ambient_light_energy = 0.7
	root1.add_child(world1)
	add_child(root1)
	AdvancedVideoApplier.apply(gs, root1)
	assert_float(world1.environment.ambient_light_energy).is_equal_approx(0.7, 0.001)

	# Match 2: clear (duplicated Environment from shared_env stays 1.0)
	var root2: Node3D = auto_free(Node3D.new())
	var world2 := WorldEnvironment.new()
	world2.environment = shared_env.duplicate() as Environment
	root2.add_child(world2)
	add_child(root2)
	AdvancedVideoApplier.apply(gs, root2)
	assert_float(world2.environment.ambient_light_energy).is_equal_approx(1.0, 0.001)


func test_focus_stays_trapped_inside_advanced_video_menu() -> void:
	var gs := _make_settings()
	var opts: OptionsMenu = auto_free(OptionsMenu.new())
	opts.settings = gs
	add_child(opts)
	opts.open()
	var adv: AdvancedVideoMenu = opts.open_advanced_video()
	var first := adv.get_control(&"quality_preset")
	var top_neighbor := first.get_node_or_null(first.get_focus_neighbor(SIDE_TOP))
	assert_object(top_neighbor).is_not_null()
	assert_bool(adv.is_ancestor_of(top_neighbor)).is_true()
	var left_neighbor := first.get_node_or_null(first.get_focus_neighbor(SIDE_LEFT))
	assert_object(left_neighbor).is_same(first)


func test_sun_azimuth_only_preserves_arena_elevation_and_45_is_explicit() -> void:
	var gs := _make_settings()
	var scene := _make_scene_root()
	var root: Node3D = scene["root"]
	var sun: DirectionalLight3D = scene["sun"]
	sun.rotation_degrees = Vector3(-62.0, 125.0, 0.0)
	add_child(root)

	gs.set_value(AdvancedVideoApplier.SECTION, &"sun_azimuth_deg", 180)
	AdvancedVideoApplier.apply(gs, root)
	assert_float(sun.rotation_degrees.x).is_equal_approx(-62.0, 0.01)
	assert_float(sun.rotation_degrees.y).is_equal_approx(180.0, 0.01)

	gs.set_value(AdvancedVideoApplier.SECTION, &"sun_elevation_deg", 45)
	gs.set_value(AdvancedVideoApplier.SECTION, &"sun_azimuth_deg", 45)
	AdvancedVideoApplier.apply(gs, root)
	assert_float(sun.rotation_degrees.x).is_equal_approx(-45.0, 0.01)
	assert_float(sun.rotation_degrees.y).is_equal_approx(45.0, 0.01)


func test_uncapped_default_and_dropdown_choice_labels() -> void:
	var gs := _make_settings()
	var opts: OptionsMenu = auto_free(OptionsMenu.new())
	opts.settings = gs
	add_child(opts)
	var adv: AdvancedVideoMenu = opts.open_advanced_video()
	assert_str(adv._value_labels[&"max_fps"].text).is_equal("Uncapped")
	assert_str(adv._value_labels[&"camera_fov"].text).is_equal("Default")
	var fps_choice := adv.get_control(&"fps_overlay") as OptionButton
	assert_str(fps_choice.get_item_text(2)).is_equal("FPS + ms")


func _open_advanced_menu(gs: Node) -> AdvancedVideoMenu:
	var opts: OptionsMenu = auto_free(OptionsMenu.new())
	opts.settings = gs
	add_child(opts)
	opts.open()
	opts.switch_tab(&"video")
	return opts.open_advanced_video()


## The screen fills the window and its list has room to show rows (it once
## collapsed to its minimum size in the top-left corner).
func test_advanced_menu_fills_the_window_and_the_list_has_height() -> void:
	var adv := _open_advanced_menu(_make_settings())
	await await_idle_frame()
	await await_idle_frame()
	var window := get_viewport().get_visible_rect().size
	assert_vector(adv.size).is_equal_approx(window, Vector2(1, 1))
	var focus := adv.get_control(&"camera_fov")
	assert_float(focus.get_global_rect().size.y).is_greater(0.0)
	assert_float(focus.get_global_rect().position.x).is_greater(0.0)


func test_advanced_menu_has_one_right_kind_of_control_for_every_option() -> void:
	var gs := _make_settings()
	var adv := _open_advanced_menu(gs)
	assert_int(adv.row_count()).is_equal(AdvancedVideoApplier.SETTING_DEFS.size())
	for def: Dictionary in AdvancedVideoApplier.SETTING_DEFS:
		var key: StringName = def["key"]
		var cur: Variant = gs.get_value(AdvancedVideoApplier.SECTION, key)
		var control := adv.get_control(key)
		assert_object(control).override_failure_message("no control for %s" % key).is_not_null()
		if cur is bool:
			assert_object(control).is_instanceof(CheckButton)
			assert_int(adv.kind_of(key)).is_equal(AdvancedVideoMenu.Kind.TOGGLE)
		elif cur is String or cur is StringName:
			assert_object(control).is_instanceof(OptionButton)
			assert_int(adv.kind_of(key)).is_equal(AdvancedVideoMenu.Kind.CHOICE)
		else:
			assert_object(control).is_instanceof(HSlider)
			assert_int(adv.kind_of(key)).is_equal(AdvancedVideoMenu.Kind.SLIDER)


func test_toggle_slider_and_dropdown_change_the_setting() -> void:
	var gs := _make_settings()
	var adv := _open_advanced_menu(gs)
	var section := AdvancedVideoApplier.SECTION

	var check := adv.get_control(&"ssao_enabled") as CheckButton
	assert_bool(check.button_pressed).is_false()
	check.button_pressed = true
	assert_bool(bool(gs.get_value(section, &"ssao_enabled"))).is_true()

	# The FOV slider walks the allowed list: 0 (Default), 45, 50, ... 95 (index 0 is 0).
	var slider := adv.get_control(&"camera_fov") as HSlider
	assert_float(slider.value).is_equal(0.0)
	slider.value = 8.0
	assert_int(int(gs.get_value(section, &"camera_fov"))).is_equal(80)

	var choice := adv.get_control(&"msaa_3d") as OptionButton
	choice.select(2)
	choice.item_selected.emit(2)
	assert_str(String(gs.get_value(section, &"msaa_3d"))).is_equal("4x")


func test_reset_defaults_puts_every_control_back() -> void:
	var gs := _make_settings()
	var adv := _open_advanced_menu(gs)
	(adv.get_control(&"taa") as CheckButton).button_pressed = true
	(adv.get_control(&"camera_fov") as HSlider).value = 10.0
	adv._on_reset()
	assert_bool((adv.get_control(&"taa") as CheckButton).button_pressed).is_false()
	assert_float((adv.get_control(&"camera_fov") as HSlider).value).is_equal(0.0)
	assert_int(int(gs.get_value(AdvancedVideoApplier.SECTION, &"camera_fov"))).is_equal(0)


func test_tonemap_white_slider_is_disabled_for_modes_that_ignore_it() -> void:
	var gs := _make_settings()
	var adv := _open_advanced_menu(gs)
	var white := adv.get_control(&"tonemap_white") as HSlider
	assert_bool(white.editable).is_true()
	adv.step_setting(&"tonemap_mode", 1)  # default -> linear (ignores white)
	assert_bool(white.editable).is_false()
	adv.step_setting(&"tonemap_mode", 1)  # linear -> reinhard (uses it)
	assert_bool(white.editable).is_true()


func test_quality_presets_apply_all_six_tiers_and_switch_to_custom_on_edit() -> void:
	var gs := _make_settings()
	var adv := _open_advanced_menu(gs)
	var section := AdvancedVideoApplier.SECTION
	assert_str(String(gs.get_value(section, &"quality_preset"))).is_equal("medium")

	# Non-preset user preference must be preserved when switching presets.
	gs.set_value(section, &"camera_fov", 75)

	var preset_choice := adv.get_control(&"quality_preset") as OptionButton
	preset_choice.select(0)  # very_low
	preset_choice.item_selected.emit(0)
	assert_str(String(gs.get_value(section, &"quality_preset"))).is_equal("very_low")
	assert_bool(bool(gs.get_value(section, &"shadows_enabled"))).is_false()
	assert_float(float(gs.get_value(section, &"render_scale"))).is_equal_approx(0.7, 0.01)
	assert_int(int(gs.get_value(section, &"camera_fov"))).is_equal(75)

	preset_choice.select(5)  # ultra
	preset_choice.item_selected.emit(5)
	assert_str(String(gs.get_value(section, &"quality_preset"))).is_equal("ultra")
	assert_bool(bool(gs.get_value(section, &"shadows_enabled"))).is_true()
	assert_bool(bool(gs.get_value(section, &"sdfgi_enabled"))).is_true()
	assert_bool(bool(gs.get_value(section, &"ssil_enabled"))).is_true()
	assert_bool(bool(gs.get_value(section, &"volumetric_fog"))).is_true()
	assert_str(String(gs.get_value(section, &"msaa_3d"))).is_equal("4x")
	assert_str(String(gs.get_value(section, &"anisotropic_filtering"))).is_equal("16x")
	assert_int(int(gs.get_value(section, &"camera_fov"))).is_equal(75)

	# Editing any preset-controlled option flips quality_preset to custom.
	var ssao := adv.get_control(&"ssao_enabled") as CheckButton
	ssao.button_pressed = false
	assert_str(String(gs.get_value(section, &"quality_preset"))).is_equal("custom")

	# Editing a non-preset option when on a named preset keeps the preset name.
	preset_choice.select(2)  # medium
	preset_choice.item_selected.emit(2)
	assert_str(String(gs.get_value(section, &"quality_preset"))).is_equal("medium")
	var fov_slider := adv.get_control(&"camera_fov") as HSlider
	fov_slider.value = 6.0
	assert_str(String(gs.get_value(section, &"quality_preset"))).is_equal("medium")
