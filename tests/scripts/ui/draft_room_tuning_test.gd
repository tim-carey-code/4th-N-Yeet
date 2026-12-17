# Tests for DraftRoomTuning (issue #895): the shipped values validate, every
# archetype has a pill family, and the rating colour tiers split where they say.
extends GdUnitTestSuite

const TUNING := preload("res://data/ui/draft_room_tuning.tres")


func test_shipped_tuning_validates() -> void:
	assert_array(TUNING.validate()).is_empty()


func test_tiers_split_at_their_thresholds() -> void:
	var t := TUNING as DraftRoomTuning
	assert_object(t.tier_color(99)).is_equal(t.elite_color)
	assert_object(t.tier_color(t.elite_min)).is_equal(t.elite_color)
	assert_object(t.tier_color(t.elite_min - 1)).is_equal(t.good_color)
	assert_object(t.tier_color(t.good_min)).is_equal(t.good_color)
	assert_object(t.tier_color(t.good_min - 1)).is_equal(t.low_color)


func test_two_way_archetypes_are_in_both_families() -> void:
	var t := TUNING as DraftRoomTuning
	assert_bool(t.is_offense(PlayerData.Archetype.SPEEDSTER)).is_true()
	assert_bool(t.is_defense(PlayerData.Archetype.SPEEDSTER)).is_false()
	assert_bool(t.is_defense(PlayerData.Archetype.ANCHOR)).is_true()
	assert_bool(t.is_offense(PlayerData.Archetype.ANCHOR)).is_false()
	assert_bool(t.is_offense(PlayerData.Archetype.HYBRID) and t.is_defense(PlayerData.Archetype.HYBRID)).is_true()


func test_validate_catches_a_missing_family_and_crossed_tiers() -> void:
	var t := (TUNING as DraftRoomTuning).duplicate() as DraftRoomTuning
	t.offense_archetypes = [] as Array[int]
	t.good_min = t.elite_min + 1
	var errors := t.validate()
	assert_int(errors.size()).is_greater_equal(2)
