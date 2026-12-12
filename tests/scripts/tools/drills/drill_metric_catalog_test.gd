# Tests for the shared drill metric list (issue #616): data/drills/drill_metrics.tres
# loads, is valid, covers the 17 v1 drills, and uses generic names only.
extends GdUnitTestSuite

const CATALOG_PATH := "res://data/drills/drill_metrics.tres"
const DRILLS: Array[StringName] = [
	&"top_speed", &"stop", &"cut_45", &"cut_90", &"cut_180", &"juke", &"spin",
	&"stiff_arm", &"hurdle", &"dive", &"wall_run", &"wall_jump", &"wall_catch",
	&"tackle_front", &"tackle_side", &"tackle_back", &"pursuit_angle",
]


func test_catalog_loads_and_validates() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	assert_object(catalog).is_not_null()
	assert_array(catalog.validate()).is_empty()


func test_has_the_seventeen_v1_drills_in_order() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	assert_array(catalog.drill_ids()).is_equal(DRILLS)


func test_every_drill_has_metrics() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	for id in DRILLS:
		assert_bool(catalog.metrics_for(id).is_empty()).is_false()


func test_find_returns_spec_with_unit() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	var spec := catalog.find(&"cut_90", &"frames_to_heading")
	assert_object(spec).is_not_null()
	assert_str(String(spec.unit)).is_equal("frames")
	assert_str(spec.key()).is_equal("cut_90/frames_to_heading")
	assert_object(catalog.find(&"cut_90", &"nope")).is_null()


func test_validate_flags_duplicates_and_bad_units() -> void:
	var catalog := DrillMetricCatalog.new()
	for unit in [&"frames", &"furlongs"]:
		var spec := DrillMetricSpec.new()
		spec.drill = &"a"
		spec.metric = &"b"
		spec.unit = unit
		catalog.metrics.append(spec)
	var errors := catalog.validate()
	assert_int(errors.size()).is_equal(2)
