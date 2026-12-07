# Tests for the Events signal bus autoload (scripts/autoload/events.gd).
extends GdUnitTestSuite


func test_events_is_an_autoload() -> void:
	assert_object(get_tree().root.get_node_or_null("Events")).is_not_null()


func test_settings_signals_exist() -> void:
	assert_bool(Events.has_signal("setting_changed")).is_true()
	assert_bool(Events.has_signal("settings_reloaded")).is_true()


func test_events_loads_before_game_settings() -> void:
	# GameSettings emits on Events in _ready, so Events must be first.
	var root := get_tree().root
	assert_int(root.get_node("Events").get_index()).is_less(root.get_node("GameSettings").get_index())


func test_save_signals_exist() -> void:
	assert_bool(Events.has_signal("save_completed")).is_true()
	assert_bool(Events.has_signal("save_failed")).is_true()
