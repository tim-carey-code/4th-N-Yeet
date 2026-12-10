# Tests for PlaybookAuditor (issue #362).
extends GdUnitTestSuite


func test_shipped_7v7_playbooks_pass_structural_audit() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	var off_errors := PlaybookAuditor.audit(setup.offense_playbook, setup.team_config,
			null, Formation.Side.OFFENSE)
	assert_array(Array(off_errors)).is_empty()
	var def_errors := PlaybookAuditor.audit(setup.defense_playbook, setup.team_config,
			null, Formation.Side.DEFENSE)
	assert_array(Array(def_errors)).is_empty()
	assert_int(PlaybookAuditor.category_counts(setup.offense_playbook).size()).is_greater_equal(2)


func test_out_of_bounds_waypoint_and_duplicate_names_are_flagged() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	var p1 := setup.offense_playbook[0].duplicate(true) as Play
	var p2 := setup.offense_playbook[0].duplicate(true) as Play
	# Push a waypoint far outside the 32-yd wide arena.
	for a: PlayAssignment in p2.assignments:
		if a != null and not a.waypoints_yd.is_empty():
			a.waypoints_yd = PackedVector2Array([Vector2(40.0, 10.0)])
			break
	var errs := PlaybookAuditor.audit([p1, p2], setup.team_config, setup.arena, Formation.Side.OFFENSE)
	assert_int(errs.size()).is_greater_equal(2)


func test_shipped_playbooks_stay_inside_the_walls_of_the_real_arena() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	assert_array(Array(PlaybookAuditor.audit(setup.offense_playbook, setup.team_config,
			setup.arena, Formation.Side.OFFENSE))).is_empty()
	assert_array(Array(PlaybookAuditor.audit(setup.defense_playbook, setup.team_config,
			setup.arena, Formation.Side.DEFENSE))).is_empty()


## A receiver lined up on the +15 side with a waypoint x of 4 runs inward to 11,
## so it is in bounds; x of -4 runs outward to 19, past the 17 yd walls (#373).
func test_waypoint_x_counts_inward_from_the_slot() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	var play := _play_with_wide_receiver(setup, Vector2(4.0, 8.0))
	assert_array(Array(PlaybookAuditor.audit([play], setup.team_config, setup.arena,
			Formation.Side.OFFENSE))).is_empty()
	var out := _play_with_wide_receiver(setup, Vector2(-4.0, 8.0))
	var errs := PlaybookAuditor.audit([out], setup.team_config, setup.arena, Formation.Side.OFFENSE)
	assert_int(errs.size()).is_equal(1)
	assert_str(errs[0]).contains("exceeds arena width")


func _play_with_wide_receiver(setup: MatchSetup, waypoint: Vector2) -> Play:
	var play := setup.offense_playbook[0].duplicate(true) as Play
	var widest: PlayAssignment = null
	var widest_x := 0.0
	for a: PlayAssignment in play.assignments:
		var slot := play.formation.slot_for(a.role)
		if slot != null and a.kind == PlayAssignment.Kind.ROUTE and absf(slot.offset_yd.x) > widest_x:
			widest = a
			widest_x = absf(slot.offset_yd.x)
	assert_float(widest_x).is_greater(14.0)
	widest.waypoints_yd = PackedVector2Array([waypoint])
	return play
