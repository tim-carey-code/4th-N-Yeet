# Regular-season standings (issue #181, docs/gdd/09). Node-free. Order:
# 1. win percentage (a tie counts as half a win),
# 2. point differential,
# 3. points scored,
# 4. head-to-head, only when exactly two teams are level on all of the above,
# 5. league order (the team list), so the order is always the same.
class_name FranchiseStandings
extends RefCounted


## One row per team: { "team", "wins", "losses", "ties", "points_for",
## "points_against" }, best first. Only played regular-season games count.
static func table(team_ids: Array[String], games: Array[Dictionary]) -> Array[Dictionary]:
	var rows := {}
	for t in team_ids:
		rows[t] = {"team": t, "wins": 0, "losses": 0, "ties": 0, "points_for": 0, "points_against": 0}
	for g in games:
		if g["kind"] != FranchiseSchedule.REGULAR or not g["played"]:
			continue
		if not rows.has(g["home"]) or not rows.has(g["away"]):
			continue
		var h: Dictionary = rows[g["home"]]
		var a: Dictionary = rows[g["away"]]
		var hp := int(g["home_pts"])
		var ap := int(g["away_pts"])
		h["points_for"] += hp
		h["points_against"] += ap
		a["points_for"] += ap
		a["points_against"] += hp
		if hp > ap:
			h["wins"] += 1
			a["losses"] += 1
		elif ap > hp:
			a["wins"] += 1
			h["losses"] += 1
		else:
			h["ties"] += 1
			a["ties"] += 1
	var out: Array[Dictionary] = []
	# How many teams share each record, differential and points: head-to-head only
	# breaks a tie between exactly two (with three or more it can go round in a
	# circle, which no sort can order).
	var level := {}
	for t in team_ids:
		out.append(rows[t])
		var key := _level_key(rows[t])
		level[key] = int(level.get(key, 0)) + 1
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return _before(x, y, team_ids, games, int(level[_level_key(x)]) == 2))
	return out


## Win percentage, ties as half a win. 0 before any game.
static func win_pct(row: Dictionary) -> float:
	var n := int(row["wins"]) + int(row["losses"]) + int(row["ties"])
	return (float(row["wins"]) + 0.5 * float(row["ties"])) / float(n) if n > 0 else 0.0


## Teams with the same key are level before head-to-head.
static func _level_key(row: Dictionary) -> String:
	return "%.6f/%d/%d" % [win_pct(row), int(row["points_for"]) - int(row["points_against"]),
		row["points_for"]]


static func _before(x: Dictionary, y: Dictionary, team_ids: Array[String], games: Array[Dictionary],
		use_head_to_head: bool) -> bool:
	var px := win_pct(x)
	var py := win_pct(y)
	if not is_equal_approx(px, py):
		return px > py
	var dx := int(x["points_for"]) - int(x["points_against"])
	var dy := int(y["points_for"]) - int(y["points_against"])
	if dx != dy:
		return dx > dy
	if int(x["points_for"]) != int(y["points_for"]):
		return int(x["points_for"]) > int(y["points_for"])
	if use_head_to_head:
		var h2h := _head_to_head(x["team"], y["team"], games)
		if h2h != 0:
			return h2h > 0
	return team_ids.find(x["team"]) < team_ids.find(y["team"])


## +1 when a beat b in their regular-season games, -1 when b beat a, 0 if level.
static func _head_to_head(a: String, b: String, games: Array[Dictionary]) -> int:
	var a_wins := 0
	var b_wins := 0
	for g in games:
		if g["kind"] != FranchiseSchedule.REGULAR or not g["played"]:
			continue
		var pair := [g["home"], g["away"]]
		if not (pair.has(a) and pair.has(b)):
			continue
		var w := FranchiseSchedule.winner(g)
		if w == a:
			a_wins += 1
		elif w == b:
			b_wins += 1
	return signi(a_wins - b_wins)
