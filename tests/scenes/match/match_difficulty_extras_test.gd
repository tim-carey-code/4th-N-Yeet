# Tests that the match applies the difficulty extras (issue #179): the CPU
# team's rating bonus at match start and the comeback assist for a trailing
# human team. Needs team_rosters, so it builds its own two rosters.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")

var _bus: Node
var _match: Match


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()


func _roster(rating: int) -> TeamRoster:
	var r := TeamRoster.new()
	r.team_name = "T"
	for i in 14:
		var p := PlayerData.new()
		p.first_name = "P"
		p.last_name = str(i)
		p.jersey = i
		for name in PlayerData.RATING_NAMES:
			p.set(name, rating)
		r.players.append(p)
	return r


func _make(level: StringName, human_team: int) -> Match:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = human_team
	_match.difficulty = level
	_match.team_rosters = [_roster(70), _roster(70)]
	add_child(_match)
	await await_idle_frame()
	await get_tree().physics_frame
	return _match


func _rating_of(team: int) -> int:
	return (_match.rosters[team][0] as PlayerController).player_data.speed


func test_the_cpu_team_gets_the_levels_bonus_and_the_human_does_not() -> void:
	await _make(&"legend", 0)
	assert_int(_rating_of(0)).is_equal(70)
	assert_int(_rating_of(1)).is_equal(76)


func test_rookie_cpu_team_is_weakened() -> void:
	await _make(&"rookie", 0)
	assert_int(_rating_of(0)).is_equal(70)
	assert_int(_rating_of(1)).is_equal(65)


func test_without_rosters_nothing_changes() -> void:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = 0
	add_child(_match)
	await await_idle_frame()
	assert_object((_match.rosters[1][0] as PlayerController).player_data).is_null()


func test_a_trailing_human_team_gets_the_rookie_nudge() -> void:
	await _make(&"rookie", 0)
	var nudge := DifficultyRamp.for_id(_match.setup.difficulty_levels, &"rookie").comeback_strong_nudge
	_match.rules._score.add(1, MatchScore.Kind.TOUCHDOWN)
	_match.rules._score.add(1, MatchScore.Kind.TOUCHDOWN)
	_match._update_comeback()
	assert_int(_rating_of(0)).is_equal(70 + nudge)
	# The CPU team's bonus is unchanged.
	assert_int(_rating_of(1)).is_equal(65)
	# Back in front: the nudge goes away.
	_match.rules._score.add(0, MatchScore.Kind.TOUCHDOWN)
	_match.rules._score.add(0, MatchScore.Kind.TOUCHDOWN)
	_match.rules._score.add(0, MatchScore.Kind.TOUCHDOWN)
	_match._update_comeback()
	assert_int(_rating_of(0)).is_equal(70)


func test_all_pro_has_no_comeback_assist_by_default() -> void:
	await _make(&"all_pro", 0)
	_match.rules._score.add(1, MatchScore.Kind.TOUCHDOWN)
	_match.rules._score.add(1, MatchScore.Kind.TOUCHDOWN)
	_match._update_comeback()
	assert_int(_rating_of(0)).is_equal(70)
