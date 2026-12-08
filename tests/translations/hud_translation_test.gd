# Tests that the HUD translation table (translations/hud.csv, issue #27) is
# registered and loads. Player-facing HUD text goes through these keys.
extends GdUnitTestSuite

const HUD_TABLE := "res://translations/hud.en.translation"


func test_hud_table_is_registered() -> void:
	var tables: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray())
	assert_bool(tables.has(HUD_TABLE)).is_true()


func test_hud_table_loads_english_text() -> void:
	var table: Translation = load(HUD_TABLE)
	assert_object(table).is_not_null()
	assert_str(table.locale).is_equal("en")
	assert_str(String(table.get_message(&"HUD_HOME"))).is_equal("HOME")
	assert_str(String(table.get_message(&"HUD_DOWN_AND_DISTANCE"))).is_equal("{down} & {distance}")


func test_every_key_is_hud_prefixed() -> void:
	var table: Translation = load(HUD_TABLE)
	for key: StringName in table.get_message_list():
		assert_str(String(key)).starts_with("HUD_")
