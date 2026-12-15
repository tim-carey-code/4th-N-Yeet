# Tests that the callout translation table (translations/callouts.csv, issue #790) is
# registered and loads. Style callout words go through these keys.
extends GdUnitTestSuite

const TABLE := "res://translations/callouts.en.translation"


func test_table_is_registered() -> void:
	var tables: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray())
	assert_bool(tables.has(TABLE)).is_true()


func test_every_key_is_hud_callout_prefixed_and_translated() -> void:
	var lines := FileAccess.get_file_as_string("res://translations/callouts.csv").strip_edges().split("\n")
	assert_str(lines[0]).is_equal("keys,en")
	assert_int(lines.size()).is_greater(1)
	var table: Translation = load(TABLE)
	assert_str(table.locale).is_equal("en")
	for i in range(1, lines.size()):
		var key := lines[i].get_slice(",", 0)
		assert_str(key).starts_with("HUD_CALLOUT_")
		assert_str(String(table.get_message(StringName(key)))).is_not_empty()
