# Matchup rule (issue #153): home wears dark home set, visitor light away set,
# never a same-set pairing.
class_name UniformMatchupTest
extends GdUnitTestSuite

var _w := load("res://data/teams/team_wreckers.tres") as TeamUniforms
var _b := load("res://data/teams/team_bandits.tres") as TeamUniforms
var _neutral := UniformColors.new()


const LEAGUE := ["wreckers", "bandits", "rattlers", "drifters", "foxes",
		"stingrays", "cobras", "jackals"]


func _teams() -> Array[TeamUniforms]:
	return [_w, _b]


func _league() -> Array[TeamUniforms]:
	var out: Array[TeamUniforms] = []
	for slug in LEAGUE:
		out.append(load("res://data/teams/team_%s.tres" % slug) as TeamUniforms)
	return out


func _check(home: TeamUniforms, visitor: TeamUniforms) -> Array[UniformColors]:
	var kits := UniformMatchup.resolve(home, visitor, _teams(), _neutral)
	assert_float(UniformColors.luminance(kits[0].primary)) \
			.is_less(UniformColors.luminance(kits[1].primary))
	return kits


func test_wreckers_home_bandits_visitor() -> void:
	var kits := _check(_w, _b)
	assert_object(kits[0]).is_same(_w.home)
	assert_object(kits[1]).is_same(_b.away)


func test_bandits_home_wreckers_visitor() -> void:
	var kits := _check(_b, _w)
	assert_object(kits[0]).is_same(_b.home)
	assert_object(kits[1]).is_same(_w.away)


func test_mirror_match_uses_other_teams_light_set() -> void:
	assert_object(_check(_w, _w)[1]).is_same(_b.away)
	assert_object(_check(_b, _b)[1]).is_same(_w.away)


func test_mirror_match_without_other_team_uses_neutral() -> void:
	_neutral.primary = Color.WHITE
	var kits := UniformMatchup.resolve(_w, _w, [_w] as Array[TeamUniforms], _neutral)
	assert_object(kits[1]).is_same(_neutral)


func test_team_sets_are_dark_home_light_away() -> void:
	for t in _teams():
		assert_float(UniformColors.luminance(t.home.primary)) \
				.is_less(UniformColors.luminance(t.away.primary))


func test_match_setup_resolves_kits() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	assert_array(setup.validate()).is_empty()
	var kits := setup.uniforms()
	assert_object(kits[0]).is_same(setup.home_team.home)
	assert_object(kits[1]).is_same(setup.visitor_team.away)


func test_league_has_eight_registered_teams() -> void:
	var setup := load("res://data/match/capsule_match.tres") as MatchSetup
	assert_int(setup.all_teams.size()).is_equal(8)
	assert_int(_league().size()).is_equal(8)
	for t in _league():
		assert_bool(setup.all_teams.has(t)).is_true()


func test_league_names_and_abbreviations_unique_and_valid() -> void:
	var names := {}
	var abbrevs := {}
	for t in _league():
		assert_str(t.team_name).is_not_empty()
		assert_int(t.abbreviation.length()).is_equal(3)
		assert_str(t.abbreviation).is_equal(t.abbreviation.to_upper())
		names[t.team_name] = true
		abbrevs[t.abbreviation] = true
	assert_int(names.size()).is_equal(8)
	assert_int(abbrevs.size()).is_equal(8)


func test_league_kits_dark_home_light_away() -> void:
	for t in _league():
		assert_object(t.home).is_not_null()
		assert_object(t.away).is_not_null()
		assert_float(UniformColors.luminance(t.home.primary)).is_less(0.1)
		assert_float(UniformColors.luminance(t.away.primary)).is_greater(0.6)


func test_every_matchup_is_dark_home_light_visitor() -> void:
	var league := _league()
	for h in league:
		for v in league:
			var kits := UniformMatchup.resolve(h, v, league, _neutral)
			assert_object(kits[0]).is_same(h.home)
			assert_float(UniformColors.luminance(kits[0].primary)) \
					.is_less(UniformColors.luminance(kits[1].primary))
			if h != v:
				assert_object(kits[1]).is_same(v.away)
