# Tests for the feel-diff comparison maths (issue #618). Invented numbers only.
extends GdUnitTestSuite

const CATALOG := "res://data/drills/drill_metrics.tres"
const TABLE := "res://data/drills/feel_diff_tolerances.tres"
const OURS_HEAD := "drill,arena,preset,rep,seed,metric,value,unit\n"
const REF_HEAD := "drill,metric,mean,arena,preset\n"


func _catalog() -> DrillMetricCatalog:
	return load(CATALOG) as DrillMetricCatalog


func _run(ours: String, ref: String, strict: bool = false, table: FeelDiffToleranceTable = null) -> Array[Dictionary]:
	var c := _catalog()
	var g: Array[Dictionary] = FeelDiffLoader.load_ours(OURS_HEAD + ours, c)["groups"]
	var r: Array[Dictionary] = FeelDiffLoader.load_reference(REF_HEAD + ref, c)["rows"]
	return FeelDiffCompare.compare_all(g, r, c, table if table != null else load(TABLE), strict)


func _status(ours: String, ref: String) -> String:
	return _run(ours, ref)[0]["status"]


func test_percentage_band_and_edge() -> void:
	var o := "top_speed,7v7,mid,1,1,peak_speed,%s,m/s\n"
	assert_str(_status(o % "10.4", "top_speed,peak_speed,10,*,*\n")).is_equal("PASS")
	assert_str(_status(o % "10.5", "top_speed,peak_speed,10,*,*\n")).is_equal("PASS")
	assert_str(_status(o % "10.6", "top_speed,peak_speed,10,*,*\n")).is_equal("FAIL")


func test_floor_keeps_small_values_from_a_tiny_band() -> void:
	var o := "top_speed,7v7,mid,1,1,peak_speed,%s,m/s\n"
	assert_str(_status(o % "0.14", "top_speed,peak_speed,0.1,*,*\n")).is_equal("PASS")
	assert_str(_status(o % "0.2", "top_speed,peak_speed,0.1,*,*\n")).is_equal("FAIL")


func test_direction_and_bucket() -> void:
	var row := _run("top_speed,7v7,mid,1,1,peak_speed,12,m/s\n", "top_speed,peak_speed,10,*,*\n")[0]
	assert_str(row["direction"]).is_equal("higher")
	assert_str(row["bucket"]).is_equal("2 to 5x")
	var low := _run("top_speed,7v7,mid,1,1,peak_speed,7,m/s\n", "top_speed,peak_speed,10,*,*\n")[0]
	assert_str(low["direction"]).is_equal("lower")
	assert_str(FeelDiffCompare.bucket(0.6, 0.5)).is_equal("within 2x")
	assert_str(FeelDiffCompare.bucket(9.0, 0.5)).is_equal("over 5x")
	assert_str(FeelDiffCompare.bucket(1.0, 0.0)).is_equal("over 5x")


func test_frames_one_frame_band() -> void:
	var o := "top_speed,7v7,mid,1,1,frames_to_90pct,%s,frames\n"
	assert_str(_status(o % "21", "top_speed,frames_to_90pct,20,*,*\n")).is_equal("PASS")
	assert_str(_status(o % "22", "top_speed,frames_to_90pct,20,*,*\n")).is_equal("FAIL")


func test_never_handling() -> void:
	var never := "top_speed,7v7,mid,1,1,frames_to_90pct,-1,frames\n"
	assert_str(_status(never, "top_speed,frames_to_90pct,-1,*,*\n")).is_equal("PASS")
	assert_str(_status(never, "top_speed,frames_to_90pct,20,*,*\n")).is_equal("FAIL")
	assert_str(_status("top_speed,7v7,mid,1,1,frames_to_90pct,20,frames\n", "top_speed,frames_to_90pct,-1,*,*\n")).is_equal("FAIL")
	var mix := never + "top_speed,7v7,mid,2,2,frames_to_90pct,20,frames\n"
	var row := _run(mix, "top_speed,frames_to_90pct,20,*,*\n")[0]
	assert_str(row["status"]).is_equal("FAIL")
	assert_str(row["note"]).is_equal("1 of 2 never")


func test_enum_match() -> void:
	var o := "tackle_front,7v7,mid,1,1,hit_tier,2,enum\n"
	assert_str(_status(o, "tackle_front,hit_tier,HEAVY,*,*\n")).is_equal("PASS")
	var row := _run(o, "tackle_front,hit_tier,LIGHT,*,*\n")[0]
	assert_str(row["status"]).is_equal("FAIL")
	assert_str(row["note"]).is_equal("HEAVY 1/1")


func test_skip_and_flag() -> void:
	var table := load(TABLE).duplicate(true) as FeelDiffToleranceTable
	var o := FeelDiffTolerance.new()
	o.drill = &"top_speed"
	o.metric = &"peak_speed"
	o.mode = "skip"
	o.note = "known wrong"
	table.overrides.append(o)
	var rows := _run("top_speed,7v7,mid,1,1,peak_speed,99,m/s\n", "top_speed,peak_speed,10,*,*\n", false, table)
	assert_str(rows[0]["status"]).is_equal("SKIP")
	assert_str(rows[0]["note"]).is_equal("known wrong")
	var flags := "pursuit_angle,7v7,mid,1,1,missed,1,flag\npursuit_angle,7v7,mid,2,2,missed,0,flag\n"
	assert_str(_status(flags, "pursuit_angle,missed,0.5,*,*\n")).is_equal("PASS")


func test_wildcard_precedence() -> void:
	var ref := "top_speed,peak_speed,1,*,*\ntop_speed,peak_speed,2,7v7,*\ntop_speed,peak_speed,3,*,mid\ntop_speed,peak_speed,4,7v7,mid\n"
	var c := _catalog()
	var rows: Array[Dictionary] = FeelDiffLoader.load_reference(REF_HEAD + ref, c)["rows"]
	assert_float(FeelDiffCompare.find_reference(rows, "7v7", "mid")["mean"]).is_equal(4.0)
	assert_float(FeelDiffCompare.find_reference(rows, "11v11", "mid")["mean"]).is_equal(3.0)
	assert_float(FeelDiffCompare.find_reference(rows, "7v7", "low")["mean"]).is_equal(2.0)
	assert_float(FeelDiffCompare.find_reference(rows, "11v11", "low")["mean"]).is_equal(1.0)
	assert_bool(FeelDiffCompare.find_reference([], "7v7", "low").is_empty()).is_true()


func test_missing_and_no_ref_and_strict() -> void:
	var rows := _run("top_speed,7v7,mid,1,1,peak_speed,10,m/s\n", "stop,frames_to_stopped,5,*,*\n")
	var statuses := []
	for r in rows:
		statuses.append(r["status"])
	assert_array(statuses).is_equal(["NO_REF", "MISSING"])
	assert_int(FeelDiffCompare.exit_code(rows, false)).is_equal(0)
	assert_int(FeelDiffCompare.exit_code(rows, true)).is_equal(2)


func test_exit_codes() -> void:
	var pass_rows := _run("top_speed,7v7,mid,1,1,peak_speed,10,m/s\n", "top_speed,peak_speed,10,*,*\n")
	assert_int(FeelDiffCompare.exit_code(pass_rows)).is_equal(0)
	var fail_rows := _run("top_speed,7v7,mid,1,1,peak_speed,20,m/s\n", "top_speed,peak_speed,10,*,*\n")
	assert_int(FeelDiffCompare.exit_code(fail_rows)).is_equal(2)
	var err: Array[Dictionary] = [{"status": "ERROR"}, {"status": "FAIL"}]
	assert_int(FeelDiffCompare.exit_code(err)).is_equal(1)
	assert_int(FeelDiffCompare.counts(fail_rows)["FAIL"]).is_equal(1)


func test_results_come_out_in_catalog_arena_preset_order() -> void:
	var ours := "top_speed,11v11,low,1,1,peak_speed,10,m/s\ntop_speed,7v7,high,1,1,peak_speed,10,m/s\ntop_speed,7v7,low,1,1,peak_speed,10,m/s\n"
	var rows := _run(ours, "")
	var keys := []
	for r in rows:
		keys.append("%s %s" % [r["arena"], r["preset"]])
	assert_array(keys).is_equal(["7v7 low", "7v7 high", "11v11 low"])


func test_baseline_same_run_passes_exactly_and_min_max_change_fails() -> void:
	var c := _catalog()
	var a := "top_speed,7v7,mid,1,1,peak_speed,10,m/s\ntop_speed,7v7,mid,2,2,peak_speed,12,m/s\n"
	var b := "top_speed,7v7,mid,1,1,peak_speed,9,m/s\ntop_speed,7v7,mid,2,2,peak_speed,13,m/s\n"
	var ga: Array[Dictionary] = FeelDiffLoader.load_ours(OURS_HEAD + a, c)["groups"]
	var gb: Array[Dictionary] = FeelDiffLoader.load_ours(OURS_HEAD + b, c)["groups"]
	var exact := FeelDiffToleranceTable.exact()
	var same := FeelDiffCompare.compare_all(ga, FeelDiffLoader.rows_from_groups(ga), c, exact)
	assert_str(same[0]["status"]).is_equal("PASS")
	var moved := FeelDiffCompare.compare_all(gb, FeelDiffLoader.rows_from_groups(ga), c, exact)
	assert_str(moved[0]["status"]).is_equal("FAIL")
	assert_str(moved[0]["note"]).is_equal("min or max moved")
	var never_same := "top_speed,7v7,mid,1,1,frames_to_90pct,-1,frames\ntop_speed,7v7,mid,2,2,frames_to_90pct,20,frames\n"
	var gn: Array[Dictionary] = FeelDiffLoader.load_ours(OURS_HEAD + never_same, c)["groups"]
	assert_str(FeelDiffCompare.compare_all(gn, FeelDiffLoader.rows_from_groups(gn), c, exact)[0]["status"]).is_equal("PASS")


func test_baseline_mixed_never_with_different_rep_counts_fails() -> void:
	var c := _catalog()
	var two := OURS_HEAD + "top_speed,7v7,mid,1,1,frames_to_90pct,-1,frames\ntop_speed,7v7,mid,2,2,frames_to_90pct,20,frames\n"
	var four := two + "top_speed,7v7,mid,3,3,frames_to_90pct,-1,frames\ntop_speed,7v7,mid,4,4,frames_to_90pct,20,frames\n"
	var g2: Array[Dictionary] = FeelDiffLoader.load_ours(two, c)["groups"]
	var g4: Array[Dictionary] = FeelDiffLoader.load_ours(four, c)["groups"]
	var rows := FeelDiffCompare.compare_all(g4, FeelDiffLoader.rows_from_groups(g2), c, FeelDiffToleranceTable.exact())
	assert_str(rows[0]["status"]).is_equal("FAIL")


func test_two_reference_rows_for_one_metric_are_each_used_once() -> void:
	var ref := "top_speed,peak_speed,10,7v7,*\ntop_speed,peak_speed,20,11v11,*\n"
	var ours := "top_speed,7v7,mid,1,1,peak_speed,10,m/s\n"
	var rows := _run(ours, ref)
	var statuses := []
	for r in rows:
		statuses.append(r["status"])
	assert_array(statuses).is_equal(["PASS", "MISSING"])
