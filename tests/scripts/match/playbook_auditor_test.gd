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
