# Tests for scripts/settings/display_applier.gd (issue #447): the pure helpers
# and the video defaults. The real window is never touched (headless).
extends GdUnitTestSuite

const DEFAULTS := "res://data/settings/default_settings.tres"


func test_parse_resolution() -> void:
	assert_vector(DisplayApplier.parse_resolution("1280x800")).is_equal(Vector2i(1280, 800))
	assert_vector(DisplayApplier.parse_resolution("1920x1080")).is_equal(Vector2i(1920, 1080))
	assert_vector(DisplayApplier.parse_resolution("bad")).is_equal(Vector2i.ZERO)
	assert_vector(DisplayApplier.parse_resolution("12x")).is_equal(Vector2i.ZERO)


func test_fits_screen() -> void:
	assert_bool(DisplayApplier.fits_screen(Vector2i(1280, 800), Vector2i(1280, 800))).is_true()
	assert_bool(DisplayApplier.fits_screen(Vector2i(1920, 1080), Vector2i(1280, 800))).is_false()
	assert_bool(DisplayApplier.fits_screen(Vector2i(3840, 2160), Vector2i.ZERO)).is_true()


func test_window_mode_mapping() -> void:
	assert_int(DisplayApplier.window_mode_for(&"windowed")).is_equal(DisplayServer.WINDOW_MODE_WINDOWED)
	assert_int(DisplayApplier.window_mode_for(&"borderless")).is_equal(DisplayServer.WINDOW_MODE_FULLSCREEN)
	assert_int(DisplayApplier.window_mode_for(&"fullscreen")).is_equal(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	assert_int(DisplayApplier.window_mode_for(&"junk")).is_equal(DisplayServer.WINDOW_MODE_WINDOWED)


func test_defaults_are_a_deck_sized_window_and_every_resolution_parses() -> void:
	var res := load(DEFAULTS) as SettingsDefaults
	var video: Dictionary = res.values[&"video"]
	assert_str(String(video[&"resolution"])).is_equal("1280x800")
	assert_str(String(video[&"window_mode"])).is_equal("windowed")
	assert_bool(video[&"vsync"]).is_true()
	for option: Variant in res.limits[&"video"][&"resolution"]["options"]:
		var size := DisplayApplier.parse_resolution(str(option))
		assert_bool(size.x >= DisplayApplier.MIN_SIZE.x and size.y >= DisplayApplier.MIN_SIZE.y).is_true()
