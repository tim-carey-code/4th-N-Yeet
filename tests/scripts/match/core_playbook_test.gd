# Tests for the full 7v7 shared core book (issue #132, GDD 06, #422):
# 22 offense and 11 defense plays, the counter-matrix categories, formation
# coverage, and the wiring in data/match/capsule_match.tres.
extends GdUnitTestSuite

const MATCH_SETUP := "res://data/match/capsule_match.tres"
const FORMATIONS_DIR := "res://data/formations"
const OFFENSE_DIR := "res://data/plays/offense"
const DEFENSE_DIR := "res://data/plays/defense"

const OFFENSE_BOOK: Array[String] = [
	"Slant Flat", "Smash", "Mesh", "Curl Flat", "Four Verts", "Post Wheel",
	"Wall Fade", "Inside Zone", "Toss Sweep", "QB Draw", "HB Screen",
	"Hook and Lateral", "Flea Flicker", "Goal Line Fade", "Counter", "Power Wall",
	"Levels", "Corner Post", "Jet Sweep", "Speed Option", "Spread Option", "Trips Option",
]
const DEFENSE_BOOK: Array[String] = [
	"Cover 1 Man", "Cover 1 Robber", "Cover 2 Sink", "Cover 3", "Cover 0 All Out",
	"Corner Fire", "Zone Blitz", "QB Spy", "Wall Trap", "Prevent", "Goal Line",
]


func _tres_paths(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	for file_name: String in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".tres"):
			out.append(dir_path.path_join(file_name))
	out.sort()
	return out


func _load_plays(dir_path: String) -> Array[Play]:
	var plays: Array[Play] = []
	for path: String in _tres_paths(dir_path):
		plays.append(load(path))
	return plays


func test_core_book_has_twenty_two_offense_and_eleven_defense_plays() -> void:
	assert_int(_load_plays(OFFENSE_DIR).size()).is_equal(OFFENSE_BOOK.size())
	assert_int(_load_plays(DEFENSE_DIR).size()).is_equal(DEFENSE_BOOK.size())


func test_every_gdd_core_play_exists() -> void:
	var off_names: Array[String] = []
	for p: Play in _load_plays(OFFENSE_DIR):
		off_names.append(p.display_name)
	var def_names: Array[String] = []
	for p: Play in _load_plays(DEFENSE_DIR):
		def_names.append(p.display_name)
	for play_name: String in OFFENSE_BOOK:
		assert_bool(play_name in off_names).is_true()
	for play_name: String in DEFENSE_BOOK:
		assert_bool(play_name in def_names).is_true()


## The counter matrix needs at least two answers per category, so the Coach AI
## and the Coach pick button can vary their calls (GDD 06/07).
func test_every_counter_category_has_at_least_two_answers() -> void:
	for dir_path: String in [OFFENSE_DIR, DEFENSE_DIR]:
		var by_category: Dictionary[int, int] = {}
		for p: Play in _load_plays(dir_path):
			by_category[p.category] = by_category.get(p.category, 0) + 1
		var categories := Play.OFFENSE_CATEGORIES if dir_path == OFFENSE_DIR else Play.DEFENSE_CATEGORIES
		for cat: Play.Category in categories:
			assert_int(by_category.get(cat, 0)).is_greater_equal(2)


## Every formation in data/formations/ must be used by at least one core play.
func test_every_formation_is_used_by_at_least_one_play() -> void:
	var used: Dictionary[String, bool] = {}
	for dir_path: String in [OFFENSE_DIR, DEFENSE_DIR]:
		for p: Play in _load_plays(dir_path):
			used[p.formation.resource_path] = true
	for path: String in _tres_paths(FORMATIONS_DIR):
		var f: Formation = load(path)
		assert_bool(used.has(path)).is_true()


func test_every_play_loads_lines_up_and_flips() -> void:
	var expected := _team_size()
	for dir_path: String in [OFFENSE_DIR, DEFENSE_DIR]:
		for p: Play in _load_plays(dir_path):
			assert_array(Array(p.validate(expected))).is_empty()
			var flipped := p.flipped()
			assert_array(Array(flipped.validate(expected))).is_empty()
			# Lining up: the formation yields one spot per player on the field.
			var attack_dir := 1 if p.is_offense() else -1
			var spots := p.formation.positions_at(40.0, attack_dir)
			assert_int(spots.size()).is_equal(expected)
			for slot: FormationSlot in p.formation.slots:
				assert_object(p.assignment_for(slot.role)).is_not_null()


## Run plays go through the ground; pass plays need a read order, which
## Play.validate checks. This pins the run/pass tag split for the Coach AI.
func test_run_and_pass_tags_follow_the_counter_matrix() -> void:
	for p: Play in _load_plays(OFFENSE_DIR):
		if p.category == Play.Category.RUN:
			assert_array(Array(p.read_order)).is_empty()
		elif p.category in Play.PASS_CATEGORIES:
			assert_int(p.read_order.size()).is_greater_equal(1)


func test_match_setup_carries_the_full_core_book() -> void:
	var setup := load(MATCH_SETUP) as MatchSetup
	var off_names: Array[String] = []
	for p: Play in setup.offense_playbook:
		off_names.append(p.display_name)
	var def_names: Array[String] = []
	for p: Play in setup.defense_playbook:
		def_names.append(p.display_name)
	for play_name: String in OFFENSE_BOOK:
		assert_bool(play_name in off_names).is_true()
	for play_name: String in DEFENSE_BOOK:
		assert_bool(play_name in def_names).is_true()


func _team_size() -> int:
	return (load("res://data/rules/format_7v7.tres") as TeamConfig).players_on_field
