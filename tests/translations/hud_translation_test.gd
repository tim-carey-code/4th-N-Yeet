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


func test_every_key_is_hud_prefixed_and_translated() -> void:
	# The imported table is compressed and doesn't list its keys, so read the CSV.
	var lines := FileAccess.get_file_as_string("res://translations/hud.csv").strip_edges().split("\n")
	assert_str(lines[0]).is_equal("keys,en")
	assert_int(lines.size()).is_greater(1)
	var table: Translation = load(HUD_TABLE)
	for i in range(1, lines.size()):
		var key := lines[i].get_slice(",", 0)
		assert_str(key).starts_with("HUD_")
		assert_str(String(table.get_message(StringName(key)))).is_not_empty()
