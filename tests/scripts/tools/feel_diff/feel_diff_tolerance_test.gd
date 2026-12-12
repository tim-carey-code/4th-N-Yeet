# Tests for the feel-diff tolerance table (issue #618). All numbers are invented.
extends GdUnitTestSuite

const CATALOG := "res://data/drills/drill_metrics.tres"
const TABLE := "res://data/drills/feel_diff_tolerances.tres"


func _catalog() -> DrillMetricCatalog:
	return load(CATALOG) as DrillMetricCatalog


func _tol(unit: StringName, abs_tol: float, pct: float = 0.0, mode: String = "delta") -> FeelDiffTolerance:
	var t := FeelDiffTolerance.new()
	t.unit = unit
	t.abs_tol = abs_tol
	t.pct_tol = pct
	t.mode = mode
	return t


func test_shipped_table_validates_against_the_real_catalog() -> void:
	var table := load(TABLE) as FeelDiffToleranceTable
	assert_object(table).is_not_null()
	assert_array(table.validate(_catalog())).is_empty()


func test_every_catalog_metric_resolves() -> void:
	var table := load(TABLE) as FeelDiffToleranceTable
	for spec in _catalog().metrics:
		assert_object(table.resolve(spec)).is_not_null()


func test_shipped_defaults_match_the_plan() -> void:
	var table := load(TABLE) as FeelDiffToleranceTable
	var by_unit := {}
	for t in table.unit_defaults:
		by_unit[t.unit] = t
	assert_float(by_unit[&"frames"].abs_tol).is_equal(1.0)
	assert_float(by_unit[&"m/s"].pct_tol).is_equal(5.0)
	assert_float(by_unit[&"m/s"].abs_tol).is_equal(0.05)
	assert_str(by_unit[&"enum"].mode).is_equal("match")


func test_band_is_percentage_with_a_floor() -> void:
	var t := _tol(&"m/s", 0.05, 5.0)
	assert_float(t.band(10.0)).is_equal_approx(0.5, 0.0001)
	assert_float(t.band(0.2)).is_equal_approx(0.05, 0.0001)


func test_describe() -> void:
	assert_str(_tol(&"frames", 1.0).describe(&"frames")).is_equal("1 frames")
	assert_str(_tol(&"m/s", 0.05, 5.0).describe(&"m/s")).is_equal("5% (min 0.05 m/s)")
	assert_str(_tol(&"enum", 0.0, 0.0, "match").describe(&"enum")).is_equal("match")


func test_override_beats_unit_default() -> void:
	var table := FeelDiffToleranceTable.new()
	table.unit_defaults.append(_tol(&"frames", 1.0))
	var o := _tol(&"", 4.0)
	o.drill = &"top_speed"
	o.metric = &"frames_to_90pct"
	table.overrides.append(o)
	var spec := _catalog().find(&"top_speed", &"frames_to_90pct")
	assert_float(table.resolve(spec).abs_tol).is_equal(4.0)
	var other := _catalog().find(&"top_speed", &"frames_to_50pct")
	assert_float(table.resolve(other).abs_tol).is_equal(1.0)


func test_bad_tables_report_their_problem() -> void:
	var table := load(TABLE).duplicate(true) as FeelDiffToleranceTable
	var bad := _tol(&"", 1.0)
	bad.drill = &"nope"
	bad.metric = &"nothing"
	table.overrides.append(bad)
	assert_bool(" ".join(table.validate(_catalog())).contains("nope/nothing is not in the metric list")).is_true()

	var neg := load(TABLE).duplicate(true) as FeelDiffToleranceTable
	neg.unit_defaults.append(_tol(&"m", -1.0))
	var errs := neg.validate(_catalog())
	assert_bool(" ".join(errs).contains("listed twice")).is_true()
	assert_bool(" ".join(errs).contains("negative")).is_true()

	var wrong := load(TABLE).duplicate(true) as FeelDiffToleranceTable
	wrong.unit_defaults[1].mode = "match"
	assert_bool(" ".join(wrong.validate(_catalog())).contains("match is for enums")).is_true()

	var missing := FeelDiffToleranceTable.new()
	assert_bool(" ".join(missing.validate(_catalog())).contains("no default for unit 'frames'")).is_true()


func test_exact_table_has_zero_bands_and_validates() -> void:
	var table := FeelDiffToleranceTable.exact()
	assert_array(table.validate(_catalog())).is_empty()
	var spec := _catalog().find(&"top_speed", &"peak_speed")
	assert_float(table.resolve(spec).band(12.3456)).is_equal(0.0)
