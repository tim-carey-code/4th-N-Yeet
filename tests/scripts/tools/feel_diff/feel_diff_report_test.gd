# Tests for the feel-diff reports (issue #618). Every number is invented; the
# reference values are picked to look fake so a leak is easy to spot.
extends GdUnitTestSuite

const CATALOG := "res://data/drills/drill_metrics.tres"
const TABLE := "res://data/drills/feel_diff_tolerances.tres"
const OURS := "drill,arena,preset,rep,seed,metric,value,unit\n" \
	+ "top_speed,7v7,mid,1,1,peak_speed,13.1111,m/s\n" \
	+ "top_speed,7v7,mid,1,1,frames_to_90pct,20,frames\n" \
	+ "tackle_front,7v7,mid,1,1,hit_tier,0,enum\n"
const REF := "drill,metric,mean\n" \
	+ "top_speed,peak_speed,12.3456\n" \
	+ "top_speed,frames_to_90pct,20\n" \
	+ "tackle_front,hit_tier,HEAVY\n" \
	+ "stop,frames_to_stopped,77.7777\n"


func _results(ours: String = OURS, ref: String = REF) -> Array[Dictionary]:
	var c := load(CATALOG) as DrillMetricCatalog
	var g: Array[Dictionary] = FeelDiffLoader.load_ours(ours, c)["groups"]
	var r: Array[Dictionary] = FeelDiffLoader.load_reference(ref, c)["rows"]
	return FeelDiffCompare.compare_all(g, r, c, load(TABLE))


func _md(show: bool = false, mode: String = "reference") -> String:
	return FeelDiffReport.markdown(_results(), load(CATALOG), mode, show, "test label", false)


func test_redacted_markdown_never_holds_reference_values() -> void:
	var md := _md()
	for secret in ["12.3456", "77.7777", "HEAVY"]:
		assert_bool(md.contains(secret)).is_false()
	assert_str(md).contains("13.1111")
	assert_str(md).contains("higher")
	assert_str(md).contains("within 2x")
	assert_str(md).contains("Label: test label")
	assert_str(md).contains("**1 pass, 2 fail, 1 missing, 0 no reference, 0 skipped**")


func test_show_reference_and_baseline_reveal_values() -> void:
	assert_str(_md(true)).contains("12.3456")
	assert_str(_md(true)).contains("HEAVY")
	assert_str(_md(false, "baseline")).contains("12.3456")
	# A missing row still lists only names, never its number.
	assert_bool(_md(true).contains("77.7777")).is_false()


func test_csv_has_every_number_in_fixed_columns() -> void:
	var text := FeelDiffReport.csv_text(_results())
	var lines := text.split("\n")
	assert_str(lines[0]).is_equal(",".join(FeelDiffReport.CSV_COLUMNS))
	assert_str(text).contains("12.3456")
	assert_str(text).contains("77.7777")
	assert_int(lines.size()).is_equal(6)


func test_reports_are_byte_identical_for_the_same_inputs() -> void:
	assert_str(_md()).is_equal(_md())
	assert_str(FeelDiffReport.csv_text(_results())).is_equal(FeelDiffReport.csv_text(_results()))


func test_summary_line() -> void:
	assert_str(FeelDiffReport.summary_line(_results(), "reports/feel_diff/feel_diff.md")).is_equal(
		"feel-diff: 1 pass, 2 fail, 1 missing, 0 no reference -> reports/feel_diff/feel_diff.md")


func test_never_notes_do_not_leak_in_redacted_mode() -> void:
	var ours := "drill,arena,preset,rep,seed,metric,value,unit\ntop_speed,7v7,mid,1,1,frames_to_90pct,20,frames\n"
	var rows := _results(ours, "drill,metric,mean\ntop_speed,frames_to_90pct,-1\n")
	var md := FeelDiffReport.markdown(rows, load(CATALOG), "reference", false, "", false)
	assert_bool(md.contains("reference never happens")).is_false()
	assert_str(md).contains("never-happens differs")
