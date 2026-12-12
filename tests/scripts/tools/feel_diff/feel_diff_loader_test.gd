# Tests for loading our drill CSVs and reference CSVs (issue #618).
# Every number here is invented and picked to look fake.
extends GdUnitTestSuite

const CATALOG := "res://data/drills/drill_metrics.tres"
const OURS_HEAD := "drill,arena,preset,rep,seed,metric,value,unit\n"


func _catalog() -> DrillMetricCatalog:
	return load(CATALOG) as DrillMetricCatalog


func _ours(rows: String) -> Dictionary:
	return FeelDiffLoader.load_ours(OURS_HEAD + rows, _catalog())


func test_detect_kind() -> void:
	assert_str(FeelDiffLoader.detect_kind(PackedStringArray(DrillCsv.COLUMNS))).is_equal("ours")
	assert_str(FeelDiffLoader.detect_kind(FeelDiffTemplate.COLUMNS)).is_equal("reference")
	assert_str(FeelDiffLoader.detect_kind(PackedStringArray(["x"]))).is_equal("")


func test_aggregate_mean_min_max_n() -> void:
	var r := _ours("top_speed,7v7,mid,1,1,peak_speed,10.1,m/s\ntop_speed,7v7,mid,2,2,peak_speed,12.3,m/s\ntop_speed,7v7,mid,3,3,peak_speed,11.2,m/s\n")
	assert_array(r["errors"]).is_empty()
	var g: Dictionary = r["groups"][0]
	assert_int(g["n"]).is_equal(3)
	assert_float(g["mean"]).is_equal_approx(11.2, 0.0001)
	assert_float(g["min"]).is_equal_approx(10.1, 0.0001)
	assert_float(g["max"]).is_equal_approx(12.3, 0.0001)


func test_never_is_not_averaged_into_frames() -> void:
	var r := _ours("top_speed,7v7,mid,1,1,frames_to_90pct,20,frames\ntop_speed,7v7,mid,2,2,frames_to_90pct,-1,frames\ntop_speed,7v7,mid,3,3,frames_to_90pct,30,frames\n")
	var g: Dictionary = r["groups"][0]
	assert_int(g["never"]).is_equal(1)
	assert_float(g["mean"]).is_equal(25.0)
	var all := _ours("top_speed,7v7,mid,1,1,frames_to_90pct,-1,frames\n")
	assert_float(all["groups"][0]["mean"]).is_equal(-1.0)
	assert_int(all["groups"][0]["never"]).is_equal(1)


func test_minus_one_on_degrees_is_a_real_number() -> void:
	var r := _ours("cut_90,7v7,mid,1,1,contact_angle,-1,deg\n".replace("cut_90,7v7,mid,1,1,contact_angle", "tackle_front,7v7,mid,1,1,contact_angle"))
	assert_int(r["groups"][0]["never"]).is_equal(0)
	assert_float(r["groups"][0]["mean"]).is_equal(-1.0)


func test_enum_mode_ties_go_to_lower_value() -> void:
	var r := _ours("tackle_front,7v7,mid,1,1,hit_tier,2,enum\ntackle_front,7v7,mid,2,2,hit_tier,1,enum\n")
	assert_int(r["groups"][0]["mode"]).is_equal(1)
	var r2 := _ours("tackle_front,7v7,mid,1,1,hit_tier,2,enum\ntackle_front,7v7,mid,2,2,hit_tier,2,enum\ntackle_front,7v7,mid,3,3,hit_tier,1,enum\n")
	assert_int(r2["groups"][0]["mode"]).is_equal(2)
	assert_int(r2["groups"][0]["mode_n"]).is_equal(2)


func test_ours_errors() -> void:
	assert_int(_ours("nope,7v7,mid,1,1,x,1,m\n")["errors"].size()).is_equal(1)
	assert_int(_ours("top_speed,7v7,mid,1,1,peak_speed,1,m\n")["errors"].size()).is_equal(1)
	assert_int(_ours("top_speed,7v7,mid,1,1,peak_speed,abc,m/s\n")["errors"].size()).is_equal(1)
	assert_int(FeelDiffLoader.load_ours("a,b\n", _catalog())["errors"].size()).is_greater(0)


func test_merge_rejects_the_same_group_in_two_files() -> void:
	var a: Array[Dictionary] = _ours("top_speed,7v7,mid,1,1,peak_speed,10.1,m/s\n")["groups"]
	var b: Array[Dictionary] = _ours("top_speed,7v7,mid,1,1,peak_speed,10.1,m/s\n")["groups"]
	var errors := PackedStringArray()
	var all: Array[Dictionary] = []
	FeelDiffLoader.merge_groups(all, a, errors)
	FeelDiffLoader.merge_groups(all, b, errors)
	assert_int(all.size()).is_equal(1)
	assert_int(errors.size()).is_equal(1)


func test_reference_blank_mean_is_skipped_and_wildcards_default() -> void:
	var text := "drill,metric,mean\ntop_speed,peak_speed,12.3456\ntop_speed,metres_to_90pct,\n"
	var r := FeelDiffLoader.load_reference(text, _catalog())
	assert_array(r["errors"]).is_empty()
	assert_int(r["rows"].size()).is_equal(1)
	assert_str(r["rows"][0]["arena"]).is_equal("*")
	assert_str(r["rows"][0]["preset"]).is_equal("*")


func test_reference_enum_by_name_and_never() -> void:
	var text := "drill,metric,mean\ntackle_front,hit_tier,HEAVY\ntop_speed,frames_to_90pct,-1\n"
	var r := FeelDiffLoader.load_reference(text, _catalog())
	assert_array(r["errors"]).is_empty()
	assert_float(r["rows"][0]["mean"]).is_equal(2.0)
	assert_bool(r["rows"][1]["never"]).is_true()


func test_reference_errors() -> void:
	var c := _catalog()
	var h := "drill,metric,mean,arena,preset,unit\n"
	assert_int(FeelDiffLoader.load_reference(h + "nope,x,1,*,*,m\n", c)["errors"].size()).is_equal(1)
	assert_int(FeelDiffLoader.load_reference(h + "tackle_front,hit_tier,BOGUS,*,*,enum\n", c)["errors"].size()).is_equal(1)
	assert_int(FeelDiffLoader.load_reference(h + "top_speed,peak_speed,1,*,*,m\n", c)["errors"].size()).is_equal(1)
	assert_int(FeelDiffLoader.load_reference(h + "top_speed,peak_speed,abc,*,*,\n", c)["errors"].size()).is_equal(1)
	assert_int(FeelDiffLoader.load_reference(h + "top_speed,peak_speed,1,9v9,*,\n", c)["errors"].size()).is_equal(1)
	var dup := h + "top_speed,peak_speed,1,*,*,\ntop_speed,peak_speed,2,*,*,\n"
	assert_int(FeelDiffLoader.load_reference(dup, c)["errors"].size()).is_equal(1)
	assert_int(FeelDiffLoader.load_reference("drill,metric\n", c)["errors"].size()).is_greater(0)


func test_template_has_one_blank_row_per_metric_and_reads_back() -> void:
	var c := _catalog()
	var text := FeelDiffTemplate.text(c)
	var table := CsvTableReader.to_table(CsvTableReader.parse(text), FeelDiffLoader.REF_REQUIRED)
	assert_array(table["errors"]).is_empty()
	assert_int(table["rows"].size()).is_equal(c.metrics.size())
	assert_str(table["rows"][0]["mean"]).is_equal("")
	assert_str(FeelDiffLoader.detect_kind(table["header"])).is_equal("reference")
	var r := FeelDiffLoader.load_reference(text, c)
	assert_array(r["errors"]).is_empty()
	assert_int(r["rows"].size()).is_equal(0)
	assert_str(FeelDiffTemplate.text(c)).is_equal(text)


func test_baseline_rows_carry_min_max() -> void:
	var g: Array[Dictionary] = _ours("top_speed,7v7,mid,1,1,peak_speed,10.1,m/s\ntop_speed,7v7,mid,2,2,peak_speed,12.3,m/s\n")["groups"]
	var rows := FeelDiffLoader.rows_from_groups(g)
	assert_float(rows[0]["min"]).is_equal_approx(10.1, 0.0001)
	assert_str(rows[0]["arena"]).is_equal("7v7")
