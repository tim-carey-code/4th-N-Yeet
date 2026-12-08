# Tests for the 7v7 playbook data in data/formations/ and data/plays/
# (starter book: issue #23, full core book: issue #132).
extends GdUnitTestSuite

const FORMAT_7V7 := "res://data/rules/format_7v7.tres"
const ARENA_7V7 := "res://data/arenas/capsule_7v7.tres"
const FORMATIONS_DIR := "res://data/formations"
const OFFENSE_DIR := "res://data/plays/offense"
const DEFENSE_DIR := "res://data/plays/defense"


func _tres_paths(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	for file_name: String in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".tres"):
			out.append(dir_path.path_join(file_name))
	out.sort()
	return out


func _team_size() -> int:
	return (load(FORMAT_7V7) as TeamConfig).players_on_field


func _load_plays(dir_path: String) -> Array[Play]:
	var plays: Array[Play] = []
	for path: String in _tres_paths(dir_path):
		var p: Play = load(path)
		assert_object(p).is_not_null()
		plays.append(p)
	return plays


func test_all_formations_load_and_validate() -> void:
	var expected := _team_size()
	var paths := _tres_paths(FORMATIONS_DIR)
	assert_int(paths.size()).is_equal(9)
	var offense_count := 0
	var defense_count := 0
	var names: Dictionary[String, bool] = {}
	for path: String in paths:
		var f: Formation = load(path)
		assert_object(f).is_not_null()
		assert_str(f.display_name).is_not_empty()
		assert_bool(names.has(f.display_name)).is_false()
		names[f.display_name] = true
		assert_array(Array(f.validate(expected))).is_empty()
		assert_array(Array(f.mirrored().validate(expected))).is_empty()
		if f.side == Formation.Side.OFFENSE:
			offense_count += 1
		else:
			defense_count += 1
	assert_int(offense_count).is_equal(5)
	assert_int(defense_count).is_equal(4)


func test_starter_playbook_plays_are_still_present() -> void:
	var expected := _team_size()
	var offense := _load_plays(OFFENSE_DIR)
	var defense := _load_plays(DEFENSE_DIR)
	var off_names: Array[String] = []
	for p: Play in offense:
		assert_bool(p.is_offense()).is_true()
		assert_array(Array(p.validate(expected))).is_empty()
		assert_array(Array(p.flipped().validate(expected))).is_empty()
		off_names.append(p.display_name)
	var def_names: Array[String] = []
	for p: Play in defense:
		assert_bool(p.is_offense()).is_false()
		assert_array(Array(p.validate(expected))).is_empty()
		assert_array(Array(p.flipped().validate(expected))).is_empty()
		def_names.append(p.display_name)
	for starter: String in ["Slant Flat", "Four Verts", "Wall Fade", "Inside Zone", "HB Screen", "Hook and Lateral"]:
		assert_bool(starter in off_names).is_true()
	for starter: String in ["Cover 1 Man", "Cover 3", "Cover 0 All Out", "Zone Blitz", "Wall Trap", "Prevent"]:
		assert_bool(starter in def_names).is_true()


func test_offense_and_defense_cover_every_category() -> void:
	var off_cats: Dictionary[int, bool] = {}
	for p: Play in _load_plays(OFFENSE_DIR):
		off_cats[p.category] = true
	for cat: Play.Category in Play.OFFENSE_CATEGORIES:
		assert_bool(off_cats.has(cat)).is_true()

	var def_cats: Dictionary[int, bool] = {}
	for p: Play in _load_plays(DEFENSE_DIR):
		def_cats[p.category] = true
	for cat: Play.Category in Play.DEFENSE_CATEGORIES:
		assert_bool(def_cats.has(cat)).is_true()


func test_default_audibles_from_gdd_are_present() -> void:
	var off_names: Array[String] = []
	for p: Play in _load_plays(OFFENSE_DIR):
		off_names.append(p.display_name)
	for audible: String in ["Slant Flat", "Inside Zone", "HB Screen", "Four Verts"]:
		assert_bool(audible in off_names).is_true()

	var def_names: Array[String] = []
	for p: Play in _load_plays(DEFENSE_DIR):
		def_names.append(p.display_name)
	for audible: String in ["Cover 1 Man", "Cover 3", "Cover 0 All Out", "Prevent"]:
		assert_bool(audible in def_names).is_true()


func test_all_slots_routes_and_zones_fit_between_the_walls() -> void:
	var arena: ArenaData = load(ARENA_7V7)
	var half_width_yd := arena.field_width_yd / 2.0 + arena.apron_yd
	for p: Play in _load_plays(OFFENSE_DIR) + _load_plays(DEFENSE_DIR):
		for slot: FormationSlot in p.formation.slots:
			assert_float(absf(slot.offset_yd.x)).is_less(half_width_yd)
		for a: PlayAssignment in p.assignments:
			if a.kind == PlayAssignment.Kind.ZONE:
				assert_float(absf(a.zone_landmark_yd.x)).is_less(half_width_yd)
			elif a.kind in PlayAssignment.WAYPOINT_KINDS:
				for pt: Vector2 in p.waypoints_in_formation_space(a.role):
					assert_float(absf(pt.x)).is_less_equal(half_width_yd)


func test_defensive_man_targets_exist_as_offensive_receivers() -> void:
	var off_formations: Array[Formation] = []
	for path: String in _tres_paths(FORMATIONS_DIR):
		var f: Formation = load(path)
		if f.side == Formation.Side.OFFENSE:
			off_formations.append(f)
	for p: Play in _load_plays(DEFENSE_DIR):
		for a: PlayAssignment in p.assignments:
			if a.kind == PlayAssignment.Kind.MAN:
				for f: Formation in off_formations:
					var slot := f.slot_for(a.target_role)
					assert_object(slot).is_not_null()
					assert_bool(slot.eligible_receiver).is_true()


func test_names_are_unique_and_contain_no_forbidden_ip() -> void:
	var forbidden := ["nfl", "madden", "gamebreaker", "ea sports"]
	var seen: Dictionary[String, bool] = {}
	for p: Play in _load_plays(OFFENSE_DIR) + _load_plays(DEFENSE_DIR):
		assert_str(p.display_name).is_not_empty()
		assert_bool(seen.has(p.display_name)).is_false()
		seen[p.display_name] = true
		var lower := p.display_name.to_lower()
		for term: String in forbidden:
			assert_bool(lower.contains(term)).is_false()
