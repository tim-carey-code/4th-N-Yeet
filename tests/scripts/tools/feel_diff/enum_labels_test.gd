# Enum labels in the metric list must match the game enums (issue #618).
extends GdUnitTestSuite

const CATALOG := "res://data/drills/drill_metrics.tres"


func test_labels_match_the_game_enums() -> void:
	var catalog := load(CATALOG) as DrillMetricCatalog
	var count := 0
	for spec in catalog.metrics:
		if spec.unit != &"enum":
			continue
		count += 1
		var expected: Array = HitTier.Tier.keys() if spec.metric == &"hit_tier" else Tackle.Outcome.keys()
		assert_array(Array(spec.enum_labels)).is_equal(expected)
	assert_int(count).is_equal(6)


func test_label_lookup() -> void:
	var catalog := load(CATALOG) as DrillMetricCatalog
	var spec := catalog.find(&"tackle_front", &"hit_tier")
	assert_str(spec.label_of(1)).is_equal("SOLID")
	assert_int(spec.value_of("HEAVY")).is_equal(2)
	assert_int(spec.value_of("nope")).is_equal(-1)
	assert_str(spec.label_of(-1)).is_equal("-1")


func test_only_enums_carry_labels() -> void:
	var catalog := load(CATALOG) as DrillMetricCatalog
	assert_array(catalog.validate()).is_empty()
