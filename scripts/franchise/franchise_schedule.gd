# Franchise schedules (issue #181, docs/gdd/09): the round-robin regular season
# and the top-4 playoff bracket. Node-free. A game is a JSON-safe Dictionary:
# { "id", "week", "kind", "home", "away", "played", "home_pts", "away_pts" }.
class_name FranchiseSchedule
extends RefCounted

const REGULAR := "regular"
const SEMIFINAL := "semifinal"
const CHAMPIONSHIP := "championship"
const PRESEASON := "preseason"


## Every pair of teams meets once: n - 1 weeks, each team plays once a week
## (circle method). The seed shuffles the team order and home/away, so the same
## seed and teams always give the same schedule. An odd or tiny league gives [].
static func round_robin(team_ids: Array[String], seed_value: int) -> Array[Dictionary]:
	var games: Array[Dictionary] = []
	var n := team_ids.size()
	if n < 2 or n % 2 != 0:
		push_error("FranchiseSchedule: a round robin needs an even number of teams (got %d)" % n)
		return games
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var order := team_ids.duplicate()
	shuffle(order, rng)
	for week in n - 1:
		for i in n / 2:
			var a: String = order[i]
			var b: String = order[n - 1 - i]
			var home_first := rng.randi() % 2 == 0
			games.append(new_game(games.size(), week, REGULAR, a if home_first else b, b if home_first else a))
		# Keep the first team, rotate the rest one place.
		var last: String = order.pop_back()
		order.insert(1, last)
	return games


## The semifinals for four seeds (best first): 1 v 4 and 2 v 3, the better seed at
## home. ids continue from first_id.
static func semifinals(seeds: Array[String], first_id: int, week: int) -> Array[Dictionary]:
	return [new_game(first_id, week, SEMIFINAL, seeds[0], seeds[3]),
		new_game(first_id + 1, week, SEMIFINAL, seeds[1], seeds[2])]


## The championship between the two semifinal winners; the better seed is at home.
static func championship(winner_a: String, winner_b: String, seeds: Array[String], id: int, week: int) -> Dictionary:
	var a_first := seeds.find(winner_a) <= seeds.find(winner_b)
	return new_game(id, week, CHAMPIONSHIP, winner_a if a_first else winner_b, winner_b if a_first else winner_a)


static func new_game(id: int, week: int, kind: String, home: String, away: String) -> Dictionary:
	return {"id": id, "week": week, "kind": kind, "home": home, "away": away,
		"played": false, "home_pts": 0, "away_pts": 0}


## The winner's id, "" for a tie or an unplayed game.
static func winner(game: Dictionary) -> String:
	if not game["played"] or int(game["home_pts"]) == int(game["away_pts"]):
		return ""
	return game["home"] if int(game["home_pts"]) > int(game["away_pts"]) else game["away"]


## Shuffles a in place (Fisher-Yates) with rng, so the order repeats for a seed.
static func shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t
