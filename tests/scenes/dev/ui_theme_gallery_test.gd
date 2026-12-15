# gdUnit4 test for the Molten Steel theme gallery dev scene (issue #794).
extends GdUnitTestSuite

const GALLERY := preload("res://scenes/dev/ui_theme_gallery.tscn")


func test_gallery_builds_with_focus_on_the_first_button() -> void:
	var gallery := auto_free(GALLERY.instantiate()) as Control
	add_child(gallery)
	await await_idle_frame()
	var focus := gallery.get_viewport().gui_get_focus_owner() as Button
	assert_object(focus).is_not_null()
	assert_str(focus.text).is_equal("PLAY NOW")
	assert_object(focus.get_theme_stylebox(&"focus")).is_instanceof(SteelPlateStyle)
