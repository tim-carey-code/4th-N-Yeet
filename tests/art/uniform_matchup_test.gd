# Matchup rule (issue #153): home wears dark home set, visitor light away set,
# never a same-set pairing.
class_name UniformMatchupTest
extends GdUnitTestSuite

var _w := load("res://data/teams/team_wreckers.tres") as TeamUniforms
var _b := load("res://data/teams/team_bandits.tres") as TeamUniforms
var _neutral := UniformColors.new()


func _teams() -> Array[TeamUniforms]:
	return [_w, _b]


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
