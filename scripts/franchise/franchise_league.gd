# The Franchise league (issue #195, docs/gdd/09: 8 teams). Data file:
# data/franchise/league.tres. Lists the teams in league order with their kits
# and rosters; teams with no hand-made roster get a generated one.
#
# Generated rosters (GDD 09: "the other 6 are built with ... generated
# rosters") reuse the prospect generator with a veteran age range and take
# their offense and defense positions from position_template slot by slot, so
# the starters fill the same formation roles as the hand-made teams. The same
# run seed always gives the same players.
class_name FranchiseLeague
extends Resource

@export var teams: Array[FranchiseLeagueTeam] = []
## Positions for generated rosters, slot by slot (a hand-made roster).
@export var position_template: TeamRoster

@export_group("Generated rosters (guesses, GDD silent)")
## Age range of a generated league player.
@export var generated_age_min: int = 0
@export var generated_age_max: int = 0
## Added to every rolled rating (prospect rolls are rookie-level).
@export var generated_rating_bonus: int = 0


func ids() -> Array[String]:
	var out: Array[String] = []
	for t in teams:
		out.append(t.id)
	return out


func team(id: String) -> FranchiseLeagueTeam:
	for t in teams:
		if t.id == id:
			return t
	return null


func display_name(id: String) -> String:
	var t := team(id)
	return t.display_name() if t != null else id


func uniforms(id: String) -> TeamUniforms:
	var t := team(id)
	return t.uniforms if t != null else null


func all_uniforms() -> Array[TeamUniforms]:
	var out: Array[TeamUniforms] = []
	for t in teams:
		out.append(t.uniforms)
	return out


## The team's roster: hand-made, else generated from run_seed. roster_size
## players (tuning.roster_cap), starters first.
func roster_for(id: String, run_seed: int, tuning: FranchiseTuning) -> TeamRoster:
	var t := team(id)
	if t == null:
		return null
	if t.roster != null:
		return t.roster
	var out := TeamRoster.new()
	out.team_name = t.display_name()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "league_roster", id])
	var seen := {}
	var jerseys := {}
	for i in tuning.roster_cap:
		var p := FranchiseProspects.generate_one(i, rng, tuning, generated_age_min, generated_age_max, seen)
		seen[p.display_name()] = true
		while jerseys.has(p.jersey):
			p.jersey = (p.jersey + 1) % (PlayerData.JERSEY_MAX + 1)
		jerseys[p.jersey] = true
		out.players.append(_player_data(p, i, tuning))
	return out


## A PlayerData copy of a franchise player, in roster slot `slot` (positions
## come from position_template). Shared data resources are never changed.
func player_data_for(fp: FranchisePlayer, slot: int) -> PlayerData:
	var pd := PlayerData.new()
	pd.first_name = fp.first_name
	pd.last_name = fp.last_name
	pd.jersey = fp.jersey
	pd.age = clampi(fp.age, PlayerData.AGE_MIN, PlayerData.AGE_MAX)
	pd.archetype = fp.archetype as PlayerData.Archetype
	pd.height_in = fp.height_in
	pd.weight_lb = fp.weight_lb
	pd.dominant_hand = fp.dominant_hand as PlayerData.Hand
	pd.wears_helmet = fp.wears_helmet
	pd.skin_tone = fp.skin_tone
	pd.hair_style = fp.hair_style as PlayerData.HairStyle
	pd.hair_color = fp.hair_color
	pd.face = fp.face as PlayerData.Face
	pd.headwear = fp.headwear as PlayerData.Headwear
	_set_positions(pd, slot)
	for r in PlayerData.RATING_NAMES:
		pd.set(r, clampi(fp.get_rating(r), PlayerData.RATING_MIN, PlayerData.RATING_MAX))
	return pd


## The user's franchise roster as a TeamRoster (starters first), for a match.
func roster_from_franchise(players: Array[FranchisePlayer], team_name: String) -> TeamRoster:
	var out := TeamRoster.new()
	out.team_name = team_name
	for i in players.size():
		out.players.append(player_data_for(players[i], i))
	return out


## Mean of every rating of the first `starters` players: the team strength the
## quick sim compares (0 for an empty roster).
static func strength(roster: TeamRoster, starters: int) -> float:
	var total := 0
	var n := 0
	if roster == null:
		return 0.0
	for p in roster.starters(starters):
		for r in PlayerData.RATING_NAMES:
			total += p.get_rating(r)
			n += 1
	return float(total) / float(n) if n > 0 else 0.0


func validate(tuning: FranchiseTuning) -> PackedStringArray:
	var errors := PackedStringArray()
	if tuning != null and teams.size() != tuning.league_size:
		errors.append("league has %d teams, tuning wants %d" % [teams.size(), tuning.league_size])
	var seen := {}
	for t in teams:
		if t == null or t.id == "" or t.uniforms == null:
			errors.append("a team needs an id and uniforms")
			continue
		if seen.has(t.id):
			errors.append("team id %s used twice" % t.id)
		seen[t.id] = true
	if position_template == null or position_template.players.is_empty():
		errors.append("no position template")
	if generated_age_min < PlayerData.AGE_MIN or generated_age_max > PlayerData.AGE_MAX \
			or generated_age_min > generated_age_max:
		errors.append("bad generated age range")
	return errors


func _player_data(p: FranchiseProspects.Prospect, slot: int, tuning: FranchiseTuning) -> PlayerData:
	var pd := PlayerData.new()
	pd.first_name = p.first_name
	pd.last_name = p.last_name
	pd.jersey = p.jersey
	pd.age = p.age
	pd.archetype = p.archetype as PlayerData.Archetype
	pd.height_in = p.height_in
	pd.weight_lb = p.weight_lb
	pd.dominant_hand = p.dominant_hand as PlayerData.Hand
	pd.wears_helmet = p.wears_helmet
	pd.skin_tone = p.skin_tone
	pd.hair_style = p.hair_style as PlayerData.HairStyle
	pd.hair_color = p.hair_color
	pd.face = p.face as PlayerData.Face
	pd.headwear = p.headwear as PlayerData.Headwear
	_set_positions(pd, slot)
	for r in PlayerData.RATING_NAMES:
		pd.set(r, clampi(int(p.ratings.get(String(r), PlayerData.RATING_MIN)) + generated_rating_bonus,
			PlayerData.RATING_MIN, mini(PlayerData.RATING_MAX, tuning.rating_cap)))
	return pd


func _set_positions(pd: PlayerData, slot: int) -> void:
	if position_template == null or position_template.players.is_empty():
		return
	var src: PlayerData = position_template.players[slot % position_template.players.size()]
	pd.offense_position = src.offense_position
	pd.defense_position = src.defense_position
