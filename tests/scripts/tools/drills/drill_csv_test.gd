# Tests for the drill CSV writer (issue #616): fixed columns, fixed number
# format, byte-identical output for the same rows.
extends GdUnitTestSuite


func _build() -> DrillCsv:
	var csv := DrillCsv.new()
	csv.add_row(&"cut_90", "7v7", &"mid", 1, 1, &"frames_to_heading", 14.0, &"frames")
	csv.add_row(&"cut_90", "7v7", &"mid", 1, 1, &"min_speed", 3.82, &"m/s")
	return csv


func test_header_and_rows() -> void:
	var lines := _build().to_text().split("\n")
	assert_str(lines[0]).is_equal("drill,arena,preset,rep,seed,metric,value,unit")
	assert_str(lines[1]).is_equal("cut_90,7v7,mid,1,1,frames_to_heading,14,frames")
	assert_str(lines[2]).is_equal("cut_90,7v7,mid,1,1,min_speed,3.82,m/s")
	assert_int(_build().row_count()).is_equal(2)


func test_text_ends_with_one_newline() -> void:
	var text := _build().to_text()
	assert_bool(text.ends_with("\n")).is_true()
	assert_bool(text.ends_with("\n\n")).is_false()


func test_same_rows_give_identical_text() -> void:
	assert_str(_build().to_text()).is_equal(_build().to_text())


func test_value_formatting() -> void:
	assert_str(DrillCsv.format_value(14.0)).is_equal("14")
	assert_str(DrillCsv.format_value(-3.0)).is_equal("-3")
	assert_str(DrillCsv.format_value(6.1)).is_equal("6.1")
	assert_str(DrillCsv.format_value(0.123456)).is_equal("0.1235")
	assert_str(DrillCsv.format_value(NAN)).is_equal("")


func test_fields_with_commas_or_quotes_are_quoted() -> void:
	assert_str(DrillCsv.escape("a,b")).is_equal("\"a,b\"")
	assert_str(DrillCsv.escape("say \"hi\"")).is_equal("\"say \"\"hi\"\"\"")
	assert_str(DrillCsv.escape("plain")).is_equal("plain")


func test_save_writes_the_file_and_makes_the_folder() -> void:
	var dir := "user://drill_csv_test_%d" % Time.get_ticks_usec()
	var path := dir + "/out/cut_90.csv"
	assert_int(_build().save(path)).is_equal(OK)
	assert_str(FileAccess.get_file_as_string(path)).is_equal(_build().to_text())
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir + "/out")
	DirAccess.remove_absolute(dir)
