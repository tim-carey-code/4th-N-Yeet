# Tests that the tutorial translation table (translations/tutorial.csv,
# issue #173) is registered and loads. Player-facing tutorial text goes
# through these keys.
extends GdUnitTestSuite

const TUTORIAL_TABLE := "res://translations/tutorial.en.translation"


func test_tutorial_table_is_registered() -> void:
	var tables: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray())
	assert_bool(tables.has(TUTORIAL_TABLE)).is_true()


func test_tutorial_table_loads_english_text() -> void:
	var table: Translation = load(TUTORIAL_TABLE)
	assert_object(table).is_not_null()
	assert_str(table.locale).is_equal("en")
	assert_str(String(table.get_message(&"TUT_TITLE"))).is_equal("TUTORIAL")
	assert_str(String(table.get_message(&"TUT_D1_SNAP"))).is_equal("Press {action} to snap the ball")


func test_every_key_is_tut_prefixed_and_translated() -> void:
	# The imported table is compressed and doesn't list its keys, so read the CSV.
	var lines := FileAccess.get_file_as_string("res://translations/tutorial.csv").strip_edges().split("\n")
	assert_str(lines[0]).is_equal("keys,en")
	assert_int(lines.size()).is_greater(1)
	var table: Translation = load(TUTORIAL_TABLE)
	for i in range(1, lines.size()):
		var key := lines[i].get_slice(",", 0)
		assert_str(key).starts_with("TUT_")
		assert_str(String(table.get_message(StringName(key)))).is_not_empty()
