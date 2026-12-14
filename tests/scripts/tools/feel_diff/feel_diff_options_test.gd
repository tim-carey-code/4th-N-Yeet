# Tests for the feel-diff command-line options and the path guard (issue #618).
extends GdUnitTestSuite

const DRILLS: Array[StringName] = [&"top_speed", &"stop"]
const ROOT := "/work/game"


func _parse(args: Array) -> FeelDiffOptions:
	return FeelDiffOptions.parse(PackedStringArray(args), DRILLS)


func test_defaults_and_flags() -> void:
	var o := _parse(["--against", "ref.csv", "--exact", "--strict", "--show-reference",
		"--drill", "stop", "--arena", "7v7", "--preset", "high", "--label", "my branch", "--out", "reports/x"])
	assert_str(o.error).is_empty()
	assert_str(o.ours).is_equal("reports/drills")
	assert_bool(o.exact and o.strict and o.show_reference).is_true()
	assert_str(String(o.drill)).is_equal("stop")
	assert_str(o.arena).is_equal("7v7")
	assert_str(o.preset).is_equal("high")
	assert_str(o.label).is_equal("my branch")
	assert_str(o.out).is_equal("reports/x")


func test_bad_options() -> void:
	assert_str(_parse([]).error).is_not_empty()
	assert_str(_parse(["--against"]).error).is_not_empty()
	assert_str(_parse(["--against", "a", "--bogus"]).error).is_not_empty()
	assert_str(_parse(["--against", "a", "--drill", "nope"]).error).is_not_empty()
	assert_str(_parse(["--against", "a", "--arena", "9v9"]).error).is_not_empty()
	assert_str(_parse(["--against", "a", "--preset", "max"]).error).is_not_empty()


func test_write_template_needs_no_against() -> void:
	var o := _parse(["--write-template", "reports/ref.csv"])
	assert_str(o.error).is_empty()
	assert_str(o.write_template).is_equal("reports/ref.csv")


func test_guard_allows_ignored_folders_and_outside_paths() -> void:
	assert_str(FeelDiffPaths.guard_error("reports/ref.csv", ROOT, "--against")).is_empty()
	assert_str(FeelDiffPaths.guard_error("_local_ref/a/ref.csv", ROOT, "--against")).is_empty()
	assert_str(FeelDiffPaths.guard_error("/work/game/_local_ref/ref.csv", ROOT, "--against")).is_empty()
	assert_str(FeelDiffPaths.guard_error("/home/me/notes/ref.csv", ROOT, "--against")).is_empty()
	assert_str(FeelDiffPaths.guard_error("../notes/ref.csv", ROOT, "--against")).is_empty()
	assert_str(FeelDiffPaths.guard_error("/work/game2/ref.csv", ROOT, "--against")).is_empty()


func test_guard_blocks_tracked_paths() -> void:
	assert_str(FeelDiffPaths.guard_error("data/ref.csv", ROOT, "--against")).contains("--against")
	assert_str(FeelDiffPaths.guard_error("ref.csv", ROOT, "--write-template")).is_not_empty()
	assert_str(FeelDiffPaths.guard_error("/work/game/docs/ref.csv", ROOT, "--against")).is_not_empty()
	assert_str(FeelDiffPaths.guard_error("res://data/ref.csv".replace("res://", "/work/game/"), ROOT, "--against")).is_not_empty()
	assert_str(FeelDiffPaths.guard_error(ROOT, ROOT, "--against")).is_not_empty()


func test_guard_cannot_be_walked_around_with_dotdot() -> void:
	assert_str(FeelDiffPaths.guard_error("reports/../data/ref.csv", ROOT, "--against")).is_not_empty()
	assert_str(FeelDiffPaths.guard_error("_local_ref/../../x/ref.csv", ROOT, "--against")).is_empty()
	assert_str(FeelDiffPaths.guard_error("reportsx/ref.csv", ROOT, "--against")).is_not_empty()
