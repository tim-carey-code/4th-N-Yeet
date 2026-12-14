# Tests for the feel-diff CSV reader (issue #618).
extends GdUnitTestSuite


func test_parse_handles_comments_blanks_crlf_and_quotes() -> void:
	var text := "# a comment\r\na,b,c\r\n\r\n1,\"x,y\",\"say \"\"hi\"\"\"\r\n# another\r\n2,3,4"
	var rec := CsvTableReader.parse(text)
	assert_int(rec.size()).is_equal(3)
	assert_array(Array(rec[1])).is_equal(["1", "x,y", "say \"hi\""])
	assert_array(Array(rec[2])).is_equal(["2", "3", "4"])


func test_escape_round_trip() -> void:
	var csv := DrillCsv.new(PackedStringArray(["a", "b"]))
	csv.add_fields(PackedStringArray(["x,1", "q\"z"]))
	var rec := CsvTableReader.parse(csv.to_text())
	assert_array(Array(rec[1])).is_equal(["x,1", "q\"z"])


func test_bom_is_ignored() -> void:
	var rec := CsvTableReader.parse("﻿a,b\n1,2\n")
	assert_str(rec[0][0]).is_equal("a")


func test_to_table_keys_rows_by_header() -> void:
	var t := CsvTableReader.to_table(CsvTableReader.parse("a,b\n1,2\n"), PackedStringArray(["a"]))
	assert_array(t["errors"]).is_empty()
	assert_str(t["rows"][0]["b"]).is_equal("2")


func test_missing_column_and_short_row_are_errors() -> void:
	var t := CsvTableReader.to_table(CsvTableReader.parse("a,b\n1,2\n"), PackedStringArray(["c"]))
	assert_array(t["errors"]).contains(["missing column 'c'"])
	var s := CsvTableReader.to_table(CsvTableReader.parse("a,b\n1\n"), PackedStringArray(["a"]))
	assert_int(s["errors"].size()).is_equal(1)
	var e := CsvTableReader.to_table(CsvTableReader.parse(""), PackedStringArray())
	assert_int(e["errors"].size()).is_equal(1)
