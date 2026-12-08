# A team's players (issue #168). Starters come first, then the bench. The array
# is any length: 7v7 now, 11v11 later (docs/decisions/0008).
class_name TeamRoster
extends Resource

@export var team_name: String = ""
@export var players: Array[PlayerData] = []


## The first `count` players (the starters for a format).
func starters(count: int) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	for i in mini(count, players.size()):
		out.append(players[i])
	return out


## Everyone after the first `count` players.
func bench(count: int) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	for i in range(count, players.size()):
		out.append(players[i])
	return out


func find_by_jersey(number: int) -> PlayerData:
	for p in players:
		if p != null and p.jersey == number:
			return p
	return null


## Problems with the roster, one line each. Empty means valid. Pass the format's
## roster size (TeamConfig.roster_size()) to also check the player count.
func validate(expected_size: int = -1) -> PackedStringArray:
	var errors := PackedStringArray()
	if team_name.strip_edges() == "":
		errors.append("team name is required")
	if expected_size >= 0 and players.size() != expected_size:
		errors.append("roster has %d players, expected %d" % [players.size(), expected_size])
	var seen := {}
	for p in players:
		if p == null:
			errors.append("roster has an empty slot")
			continue
		for e in p.validate():
			errors.append("%s: %s" % [p.display_name(), e])
		if seen.has(p.jersey):
			errors.append("jersey %d used twice" % p.jersey)
		seen[p.jersey] = true
	return errors
