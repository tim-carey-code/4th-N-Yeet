# Tests for DrillDefinition validation and the rating presets (issue #616).
extends GdUnitTestSuite

const CATALOG_PATH := "res://data/drills/drill_metrics.tres"
const PRESET_DIR := "res://data/drills/presets/"


func _drill(id: StringName = &"cut_90") -> DrillDefinition:
	var d := DrillDefinition.new()
	d.id = id
	d.bodies.append(DrillBodySpec.new())
	d.max_frames = 300
	return d


func _command(frame: int, body: int = 0, command: StringName = &"move") -> DrillCommand:
	var c := DrillCommand.new()
	c.frame = frame
	c.body = body
	c.command = command
	return c


func test_valid_drill_has_no_errors() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	var d := _drill()
	d.commands.append(_command(0))
	d.commands.append(_command(60))
	assert_array(d.validate(catalog)).is_empty()


func test_unknown_drill_id_is_flagged() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	assert_int(_drill(&"made_up").validate(catalog).size()).is_equal(1)


func test_wall_catch_options_need_a_full_setup() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	var d := _drill(&"wall_catch")
	d.bodies.append(DrillBodySpec.new())
	d.lob_frame = 60
	d.max_frames = 300
	# no height, no fixture tuning
	var errors := d.validate(catalog)
	assert_int(errors.size()).is_equal(2)
	d.lob_height_m = 3.3
	assert_int(d.validate(catalog).size()).is_equal(1)
	d.ball_tuning = BallTuning.new()
	assert_array(d.validate(catalog)).is_empty()
	# one body only: no passer
	d.bodies.clear()
	d.bodies.append(DrillBodySpec.new())
	assert_int(d.validate(catalog).size()).is_equal(1)


func test_wall_catch_option_without_a_lob_frame_is_flagged() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	var d := _drill()
	d.lob_height_m = 3.3
	assert_int(d.validate(catalog).size()).is_equal(1)
	d.lob_height_m = 0.0
	d.ball_tuning = BallTuning.new()
	assert_int(d.validate(catalog).size()).is_equal(1)
	d.ball_tuning = null
	d.end_when_wall_caught = true
	assert_int(d.validate(catalog).size()).is_equal(1)


func test_lob_past_max_frames_is_flagged() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	var d := _drill(&"wall_catch")
	d.bodies.append(DrillBodySpec.new())
	d.max_frames = 300
	d.lob_frame = 300
	d.lob_height_m = 3.3
	d.ball_tuning = BallTuning.new()
	assert_int(d.validate(catalog).size()).is_equal(1)


func test_body_count_limits() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	var none := _drill()
	none.bodies.clear()
	assert_int(none.validate(catalog).size()).is_equal(1)
	var many := _drill()
	for i in 3:
		many.bodies.append(DrillBodySpec.new())
	assert_int(many.validate(catalog).size()).is_equal(1)


func test_commands_must_be_in_frame_order_and_target_real_bodies() -> void:
	var catalog := load(CATALOG_PATH) as DrillMetricCatalog
	var d := _drill()
	d.commands.append(_command(60))
	d.commands.append(_command(10, 0))
	d.commands.append(_command(70, 5))
	d.commands.append(_command(80, 0, &"fly"))
	d.commands.append(_command(300))
	# out of order, missing body, unknown command, past max_frames
	assert_int(d.validate(catalog).size()).is_equal(4)


func test_three_presets_use_the_rating_mapping_endpoints() -> void:
	var expected := {"low": 40, "mid": 70, "high": 99}
	for id: String in expected:
		var preset := load(PRESET_DIR + id + ".tres") as DrillRatingPreset
		assert_object(preset).is_not_null()
		assert_array(preset.validate()).is_empty()
		assert_int(preset.rating).is_equal(expected[id])
		# The tackle contest inputs come from the preset's ratings (#670
		# cleanup): speed, agility and the four tackle ratings.
		for rating_name in [&"speed", &"agility", &"break_tackle", &"tackling",
				&"strength", &"hit_power"]:
			assert_bool(preset.rating_names.has(rating_name)) \
					.override_failure_message("%s does not name %s" % [id, rating_name]).is_true()
	assert_int(PlayerData.RATING_MIN).is_equal(40)
	assert_int(PlayerData.RATING_MAX).is_equal(99)


func test_preset_apply_sets_only_its_ratings() -> void:
	var preset := load(PRESET_DIR + "high.tres") as DrillRatingPreset
	var data := PlayerData.new()
	var catching_before := data.catching
	var awareness_before := data.awareness
	preset.apply_to(data)
	for rating_name in preset.rating_names:
		assert_int(data.get_rating(rating_name)).is_equal(99)
	assert_int(data.catching).is_equal(catching_before)
	assert_int(data.awareness).is_equal(awareness_before)


func test_preset_validate_flags_bad_values() -> void:
	var p := DrillRatingPreset.new()
	p.rating = 120
	p.rating_names = [&"nonsense"]
	assert_int(p.validate().size()).is_equal(3)
