# Tests that the Franchise translation table (translations/franchise.csv,
# issue #195) is registered and loads, and that every key the menus build
# (phases, archetypes, ratings) exists.
extends GdUnitTestSuite

const TABLE := "res://translations/franchise.en.translation"


func test_franchise_table_is_registered() -> void:
	var tables: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray())
	assert_bool(tables.has(TABLE)).is_true()


func test_every_key_is_fr_prefixed_and_translated() -> void:
	var lines := FileAccess.get_file_as_string("res://translations/franchise.csv").strip_edges().split("\n")
	assert_str(lines[0]).is_equal("keys,en")
	var table: Translation = load(TABLE)
	assert_str(table.locale).is_equal("en")
	for i in range(1, lines.size()):
		var key := lines[i].get_slice(",", 0)
		assert_str(key).starts_with("FR_")
		assert_str(String(table.get_message(StringName(key)))).is_not_empty()


func test_built_keys_exist() -> void:
	var table: Translation = load(TABLE)
	var keys: Array[String] = []
	for phase in FranchiseState.Phase.keys():
		keys.append("FR_PHASE_%s" % phase)
	for phase in ["PRESEASON", "REGULAR", "PLAYOFFS", "OFFSEASON"]:
		keys.append("FR_ACT_ADVANCE_%s" % phase)
	for a in PlayerData.Archetype.size():
		keys.append("FR_ARCH_%d" % a)
	for r in PlayerData.RATING_NAMES:
		keys.append("FR_RATING_%s" % String(r).to_upper())
	for key in keys:
		assert_str(String(table.get_message(StringName(key)))).override_failure_message(key).is_not_empty()


func test_new_archetype_names_match_their_enum_ids() -> void:
	var table: Translation = load(TABLE)
	assert_str(String(table.get_message(&"FR_ARCH_%d" % PlayerData.Archetype.ANCHOR))).is_equal("Anchor")
	assert_str(String(table.get_message(&"FR_ARCH_%d" % PlayerData.Archetype.HYBRID))).is_equal("Hybrid")
