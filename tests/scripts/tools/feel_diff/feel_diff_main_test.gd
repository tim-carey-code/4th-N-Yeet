# End-to-end tests of the feel-diff scene script (issue #618): files in, files
# out, exit codes. Fixtures live under user:// because the path guard refuses a
# reference inside the project. All numbers are invented.
extends GdUnitTestSuite

const OURS := "drill,arena,preset,rep,seed,metric,value,unit\n" \
	+ "top_speed,7v7,mid,1,1,peak_speed,13.1111,m/s\n" \
	+ "top_speed,7v7,mid,1,1,frames_to_90pct,20,frames\n"
const REF_OK := "drill,metric,mean\ntop_speed,peak_speed,13.1111\ntop_speed,frames_to_90pct,20\n"
const REF_OFF := "drill,metric,mean\ntop_speed,peak_speed,12.3456\ntop_speed,frames_to_90pct,20\n"

var _dir: String


func before_test() -> void:
	_dir = ProjectSettings.globalize_path("user://feel_diff_main_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_dir + "/ours")
	_write("ours/top_speed.csv", OURS)
	_write("ref_ok.csv", REF_OK)
	_write("ref_off.csv", REF_OFF)


func after_test() -> void:
	for sub in ["ours", "ours2", "out", ""]:
		var d: String = _dir if sub.is_empty() else _dir + "/" + sub
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d + "/" + f)
		DirAccess.remove_absolute(d)


func _write(rel: String, text: String) -> void:
	var f := FileAccess.open(_dir + "/" + rel, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _run(args: Array) -> int:
	var node: Node = auto_free(load("res://scripts/tools/feel_diff/feel_diff_main.gd").new())
	return node.run_from_args(PackedStringArray(args))


func _base(ref: String) -> Array:
	return ["--ours", _dir + "/ours", "--against", _dir + "/" + ref, "--out", _dir + "/out"]


func test_exit_0_when_everything_passes_and_reports_are_written() -> void:
	assert_int(_run(_base("ref_ok.csv"))).is_equal(0)
	assert_bool(FileAccess.file_exists(_dir + "/out/feel_diff.md")).is_true()
	assert_bool(FileAccess.file_exists(_dir + "/out/feel_diff.csv")).is_true()


func test_exit_2_on_a_fail_and_markdown_hides_the_reference() -> void:
	assert_int(_run(_base("ref_off.csv"))).is_equal(2)
	var md := FileAccess.get_file_as_string(_dir + "/out/feel_diff.md")
	assert_bool(md.contains("12.3456")).is_false()
	assert_str(FileAccess.get_file_as_string(_dir + "/out/feel_diff.csv")).contains("12.3456")


func test_show_reference_puts_the_value_in_markdown() -> void:
	assert_int(_run(_base("ref_off.csv") + ["--show-reference"])).is_equal(2)
	assert_str(FileAccess.get_file_as_string(_dir + "/out/feel_diff.md")).contains("12.3456")


func test_exit_1_on_bad_input() -> void:
	assert_int(_run(["--bogus"])).is_equal(1)
	assert_int(_run(_base("missing.csv"))).is_equal(1)
	_write("bad_name.csv", "drill,metric,mean\nnope,x,1\n")
	assert_int(_run(_base("bad_name.csv"))).is_equal(1)
	_write("neither.csv", "a,b\n1,2\n")
	assert_int(_run(_base("neither.csv"))).is_equal(1)
	assert_int(_run(["--ours", _dir + "/empty", "--against", _dir + "/ref_ok.csv", "--out", _dir + "/out"])).is_equal(1)


func test_exit_2_for_missing_only_with_strict() -> void:
	_write("ref_missing.csv", REF_OK + "stop,frames_to_stopped,5\n")
	assert_int(_run(_base("ref_missing.csv"))).is_equal(0)
	assert_int(_run(_base("ref_missing.csv") + ["--strict"])).is_equal(2)


func test_baseline_folder_against_itself_with_exact_passes() -> void:
	DirAccess.make_dir_recursive_absolute(_dir + "/ours2")
	_write("ours2/top_speed.csv", OURS)
	var args := ["--ours", _dir + "/ours", "--against", _dir + "/ours2", "--out", _dir + "/out", "--exact"]
	assert_int(_run(args)).is_equal(0)
	_write("ours2/top_speed.csv", OURS.replace("13.1111", "13.2"))
	assert_int(_run(args)).is_equal(2)
	assert_str(FileAccess.get_file_as_string(_dir + "/out/feel_diff.md")).contains("Mode: baseline")


func test_drill_filter() -> void:
	assert_int(_run(_base("ref_off.csv") + ["--drill", "stop"])).is_equal(1)


func test_reference_inside_the_project_is_refused() -> void:
	assert_int(_run(["--ours", _dir + "/ours", "--against", "data/ref.csv", "--out", _dir + "/out"])).is_equal(1)
	assert_int(_run(["--ours", _dir + "/ours", "--against", _dir + "/ref_ok.csv", "--out", "docs/out"])).is_equal(1)
	assert_int(_run(["--write-template", "docs/ref.csv"])).is_equal(1)


func test_write_template() -> void:
	var path := _dir + "/template.csv"
	assert_int(_run(["--write-template", path])).is_equal(0)
	var catalog := load("res://data/drills/drill_metrics.tres") as DrillMetricCatalog
	assert_str(FileAccess.get_file_as_string(path)).is_equal(FeelDiffTemplate.text(catalog))
	DirAccess.remove_absolute(path)
