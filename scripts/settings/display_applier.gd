class_name DisplayApplier
extends RefCounted
## Puts the "video" settings onto the game window (issue #447).
##
## GameSettings calls apply() at launch and whenever a video setting changes.
## Window mode and V-sync map straight to DisplayServer. The resolution is the
## size of the window in windowed mode; the two fullscreen modes always use the
## whole screen, so the resolution is ignored there. A headless run has no
## window, so apply() does nothing (tests exercise the pure helpers instead).

const SECTION := &"video"
const MODE_WINDOWED := &"windowed"
const MODE_BORDERLESS := &"borderless"
const MODE_FULLSCREEN := &"fullscreen"
## The smallest window a resolution may produce; guards a bad saved value.
const MIN_SIZE := Vector2i(640, 360)


## "1280x800" -> Vector2i(1280, 800). Anything unreadable gives Vector2i.ZERO.
static func parse_resolution(text: String) -> Vector2i:
	var parts := text.split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


## True when a window of this size fits a screen of that size. A screen size of
## zero (unknown, as in headless runs) fits everything.
static func fits_screen(size: Vector2i, screen: Vector2i) -> bool:
	return screen == Vector2i.ZERO or (size.x <= screen.x and size.y <= screen.y)


## The Godot window mode for one of the three mode names.
static func window_mode_for(mode: StringName) -> DisplayServer.WindowMode:
	match mode:
		MODE_FULLSCREEN:
			return DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		MODE_BORDERLESS:
			return DisplayServer.WINDOW_MODE_FULLSCREEN
		_:
			return DisplayServer.WINDOW_MODE_WINDOWED


## Applies the current video settings from a GameSettings-like node.
static func apply(settings: Node) -> void:
	if DisplayServer.get_name() == "headless" or settings == null:
		return
	apply_values(
		settings.get_value(SECTION, &"window_mode"),
		settings.get_value(SECTION, &"resolution"),
		settings.get_value(SECTION, &"vsync"))


static func apply_values(mode: StringName, resolution: String, vsync: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var target := window_mode_for(mode)
	DisplayServer.window_set_mode(target)
	if target != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var size := parse_resolution(resolution)
	if size.x < MIN_SIZE.x or size.y < MIN_SIZE.y:
		return
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	size = Vector2i(mini(size.x, usable.size.x), mini(size.y, usable.size.y))
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)
