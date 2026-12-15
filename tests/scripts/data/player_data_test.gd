# Tests for PlayerData, OverallWeights, TeamRoster, RatingMapping and the starter
# rosters (issue #168).
extends GdUnitTestSuite

const WEIGHTS := "res://data/players/overall_weights.tres"
const MAPPING := "res://data/players/rating_mapping.tres"
const WRECKERS := "res://data/teams/roster_wreckers.tres"
const BANDITS := "res://data/teams/roster_bandits.tres"


func _player() -> PlayerData:
	var p := PlayerData.new()
	p.first_name = "Test"
	p.last_name = "Player"
	return p


func test_default_player_is_valid() -> void:
	assert_array(Array(_player().validate())).is_empty()


func test_validate_catches_out_of_range_values() -> void:
	var p := _player()
	p.speed = 100
	p.catching = 39
	p.jersey = 100
	p.height_in = 60
	p.weight_lb = 400
	p.age = 18
	p.offense_position = &"XX"
	p.first_name = ""
	var errors := p.validate()
	assert_int(errors.size()).is_equal(8)


func test_all_gdd_ratings_are_readable() -> void:
	var p := _player()
	for r in PlayerData.RATING_NAMES:
		assert_int(p.get_rating(r)).is_equal(60)
	# The GDD table lists 20 ratings (the issue title says 18); all 20 are kept.
	assert_int(PlayerData.RATING_NAMES.size()).is_equal(20)


func test_announcer_uses_nickname_when_set() -> void:
	var p := _player()
	assert_str(p.announcer_name()).is_equal("Player")
	p.nickname = "Ace"
	assert_str(p.announcer_name()).is_equal("Ace")


func test_weights_file_is_valid() -> void:
	var w := load(WEIGHTS) as OverallWeights
	assert_object(w).is_not_null()
	assert_array(Array(w.validate())).is_empty()


func test_weights_must_sum_to_one() -> void:
	var w := OverallWeights.new()
	w.weights = {&"WR": {&"speed": 0.5, &"catching": 0.4}}
	var errors := w.validate()
	var found := false
	for e in errors:
		if "WR: weights sum to" in e:
			found = true
	assert_bool(found).is_true()


func test_overall_wr_uses_gdd_example_weights() -> void:
	var w := load(WEIGHTS) as OverallWeights
	var p := _player()
	p.speed = 80
	p.catching = 90
	p.agility = 70
	p.jumping = 60
	p.elusiveness = 50
	p.awareness = 40
	# .25*80 + .25*90 + .15*70 + .15*60 + .1*50 + .1*40 = 20+22.5+10.5+9+5+4
	assert_int(p.overall(&"WR", w)).is_equal(71)


func test_overall_of_all_equal_ratings_is_that_rating() -> void:
	var w := load(WEIGHTS) as OverallWeights
	var p := _player()
	for pos in PlayerData.OFFENSE_POSITIONS + PlayerData.DEFENSE_POSITIONS:
		assert_int(p.overall(pos, w)).is_equal(60)


func test_overall_unknown_position_is_zero() -> void:
	assert_int(_player().overall(&"K", load(WEIGHTS) as OverallWeights)).is_equal(0)


func test_rosters_are_valid_with_ten_players_and_unique_jerseys() -> void:
	for path in [WRECKERS, BANDITS]:
		var r := load(path) as TeamRoster
		assert_object(r).is_not_null()
		assert_array(Array(r.validate(10))).is_empty()
		assert_int(r.starters(7).size()).is_equal(7)
		assert_int(r.bench(7).size()).is_equal(3)


func test_roster_names_and_jerseys_are_unique() -> void:
	var w := load(WRECKERS) as TeamRoster
	var b := load(BANDITS) as TeamRoster
	assert_str(w.team_name).is_equal("Wreckers")
	assert_str(b.team_name).is_equal("Bandits")
	var names := {}
	for p in w.players + b.players:
		assert_bool(names.has(p.display_name())).is_false()
		names[p.display_name()] = true


func test_starters_cover_every_formation_slot() -> void:
	for path in [WRECKERS, BANDITS]:
		var r := load(path) as TeamRoster
		var off: Array = []
		var def: Array = []
		for p in r.starters(7):
			off.append(str(p.offense_position))
			def.append(str(p.defense_position))
		off.sort()
		def.sort()
		assert_array(off).is_equal(["C", "G", "HB", "QB", "SL", "WR", "WR"])
		assert_array(def).is_equal(["CB", "CB", "DL", "DL", "LB", "LB", "S"])


func test_roster_rejects_duplicate_jersey() -> void:
	var r := TeamRoster.new()
	r.team_name = "X"
	var a := _player()
	var b := _player()
	b.last_name = "Other"
	r.players = [a, b]
	var errors := r.validate()
	var found := false
	for e in errors:
		if "jersey 0 used twice" in e:
			found = true
	assert_bool(found).is_true()


func test_roster_size_check_is_a_parameter() -> void:
	var r := TeamRoster.new()
	r.team_name = "X"
	assert_int(r.validate(10).size()).is_equal(1)
	assert_int(r.validate().size()).is_equal(0)


func test_archetypes_shape_ratings() -> void:
	var r := load(WRECKERS) as TeamRoster
	var flash := r.find_by_jersey(81)
	var brick := r.find_by_jersey(54)
	assert_int(flash.speed).is_greater(brick.speed)
	assert_int(brick.blocking).is_greater(flash.blocking)
	assert_object(r.find_by_jersey(99)).is_null()


func test_mapping_file_is_valid_and_matches_gdd_ranges() -> void:
	var m := load(MAPPING) as RatingMapping
	assert_array(Array(m.validate())).is_empty()
	var p := _player()
	p.speed = 40
	assert_float(m.top_speed_mps(p, 8.0)).is_equal_approx(6.65, 0.001)
	p.speed = 99
	assert_float(m.top_speed_mps(p, 8.0)).is_equal_approx(8.65, 0.001)


func test_no_player_keeps_defaults() -> void:
	var m := load(MAPPING) as RatingMapping
	var base := load("res://data/players/movement_tuning.tres") as MovementTuning
	assert_object(m.movement_tuning_for(base, null)).is_same(base)
	assert_float(m.top_speed_mps(null, 8.0)).is_equal(8.0)
	assert_float(m.time_to_top_speed_s(null, 1.2)).is_equal(1.2)
	var t := m.tackle_participant_for(null, 5.0, 95.0)
	assert_float(t.mass_kg).is_equal(95.0)
	assert_float(t.tackling).is_equal(50.0)


func test_movement_tuning_copy_leaves_shared_resource_alone() -> void:
	var m := load(MAPPING) as RatingMapping
	var base := load("res://data/players/movement_tuning.tres") as MovementTuning
	var p := _player()
	p.speed = 99
	p.acceleration = 99
	p.weight_lb = 220
	var t := m.movement_tuning_for(base, p)
	assert_float(t.top_speed_mps).is_equal_approx(8.65, 0.001)
	assert_float(t.time_to_top_speed_s).is_equal_approx(0.25, 0.001)
	assert_float(base.top_speed_mps).is_equal_approx(8.0, 0.001)
	assert_float(t.turbo_multiplier).is_equal(base.turbo_multiplier)


func test_heavier_players_accelerate_slower() -> void:
	var m := load(MAPPING) as RatingMapping
	var light := _player()
	light.weight_lb = 180
	var heavy := _player()
	heavy.weight_lb = 320
	assert_float(m.time_to_top_speed_s(heavy, 1.2)).is_greater(m.time_to_top_speed_s(light, 1.2))


func test_tackle_participant_uses_weight_and_ratings() -> void:
	var m := load(MAPPING) as RatingMapping
	var p := _player()
	p.weight_lb = 220
	p.tackling = 90
	p.hit_power = 80
	p.strength = 70
	p.break_tackle = 60
	var t := m.tackle_participant_for(p, 7.0)
	assert_float(t.mass_kg).is_equal_approx(99.79, 0.01)
	assert_float(t.tackling).is_equal(90.0)
	assert_float(t.hit_power).is_equal(80.0)
	assert_float(t.strength).is_equal(70.0)
	assert_float(t.break_tackle).is_equal(60.0)
	assert_float(t.speed_mps).is_equal(7.0)


func test_catcher_gets_catching_rating() -> void:
	var m := load(MAPPING) as RatingMapping
	var c := auto_free(BallCatcher.new()) as BallCatcher
	var p := _player()
	p.catching = 88
	m.apply_to_catcher(c, p)
	assert_int(c.catching).is_equal(88)
	m.apply_to_catcher(c, null)
	assert_int(c.catching).is_equal(88)


func test_controller_without_player_data_keeps_default_tuning() -> void:
	var c := auto_free(PlayerController.new()) as PlayerController
	assert_object(c.player_data).is_null()
	assert_object(c.tuning).is_same(PlayerController.DEFAULT_TUNING)


func test_controller_with_player_data_gets_its_own_tuning() -> void:
	var c := PlayerController.new()
	var p := _player()
	p.speed = 99
	c.player_data = p
	add_child(c)
	assert_float(c.tuning.top_speed_mps).is_equal_approx(8.65, 0.001)
	assert_float(PlayerController.DEFAULT_TUNING.top_speed_mps).is_equal_approx(8.0, 0.001)
	c.queue_free()


## #793: one bulky body, so weight sets how wide it stands (width only, clamped).
func test_heavier_players_stand_wider_inside_the_clamp() -> void:
	var m := load(MAPPING) as RatingMapping
	var skill := _player()
	skill.weight_lb = 190
	var lineman := _player()
	lineman.weight_lb = 320
	var absurd := _player()
	absurd.weight_lb = 400
	assert_float(m.build_width_for(null)).is_equal(1.0)
	assert_float(m.build_width_for(lineman)).is_greater(m.build_width_for(skill))
	assert_float(m.build_width_for(absurd)).is_less_equal(m.build_width_max)
	assert_float(m.build_width_for(skill)).is_greater_equal(m.build_width_min)


func test_the_visual_takes_its_width_from_the_player_weight() -> void:
	var body := auto_free(load("res://scenes/match/player_capsule.tscn").instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	var lineman := _player()
	lineman.weight_lb = 320
	body.set_player_data(lineman)
	var visual := body.get_node("Visual") as PlayerVisual
	assert_float(visual.build_width).is_greater(1.0)
	assert_float(visual.build_width).is_equal(body.rating_mapping.build_width_for(lineman))
