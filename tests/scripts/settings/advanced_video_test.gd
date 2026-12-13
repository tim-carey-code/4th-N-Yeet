# Tests for Advanced Video settings (53 live options), applier, and menu (#692).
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


func test_default_settings_include_at_least_50_advanced_video_options() -> void:
	assert_int(AdvancedVideoApplier.SETTING_DEFS.size()).is_greater_equal(50)
	var gs := _make_settings()
	for def: Dictionary in AdvancedVideoApplier.SETTING_DEFS:
		var key: StringName = def["key"]
		assert_bool(gs.has_setting(AdvancedVideoApplier.SECTION, key)) \
				.override_failure_message("Missing default for %s" % key).is_true()


func test_applier_updates_environment_sun_camera_and_resets() -> void:
	var gs := _make_settings()
	var root: Node3D = auto_free(Node3D.new())
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	var sun := DirectionalLight3D.new()
	var cam := Camera3D.new()
	cam.set_script(load("res://scripts/match/match_camera.gd"))
	root.add_child(world)
	root.add_child(sun)
	root.add_child(cam)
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


func test_options_menu_opens_advanced_video_screen_and_steps_values() -> void:
	var gs := _make_settings()
	var opts: OptionsMenu = auto_free(OptionsMenu.new())
	opts.settings = gs
	add_child(opts)

	var adv: AdvancedVideoMenu = opts.open_advanced_video()
	assert_object(adv).is_not_null()
	assert_int(adv.row_count()).is_equal(AdvancedVideoApplier.SETTING_DEFS.size())

	var next_fov: Variant = adv.step_setting(&"camera_fov", 1)
	assert_int(int(next_fov)).is_equal(65)
	assert_int(int(gs.get_value(AdvancedVideoApplier.SECTION, &"camera_fov"))).is_equal(65)
