# What a headless AI-vs-AI sim found (issue #26): one record per play and per
# game, rolled up into the numbers the ai-sim-report skill asks for. to_json()
# is deterministic (sorted keys, no times or paths), so a fixed seed gives the
# same bytes every run.
class_name SimResult
extends RefCounted

var config_name: String = ""
var seed_value: int = 0
var games_requested: int = 0
## Every play the coaches could call, so plays never called show up too.
var offense_playbook: Array[String] = []
var defense_playbook: Array[String] = []
## One Dictionary per play (see SimRunner._record_play for the keys).
var plays: Array[Dictionary] = []
## One Dictionary per game: game, seed, score_0, score_1, plays, stuck.
var games: Array[Dictionary] = []
## Problems worth a look: timeouts, stuck games, plays that couldn't start.
var issues: Array[String] = []


func add_play(record: Dictionary) -> void:
	plays.append(record)


func add_game(record: Dictionary) -> void:
	games.append(record)


func add_issue(text: String) -> void:
	issues.append(text)


func error_count() -> int:
	var n := 0
	for g in games:
		if g["stuck"]:
			n += 1
	for p in plays:
		if p["result"] == "TIMEOUT" or p["result"] == "SETUP_FAILED":
			n += 1
	return n


## Every number in the report, as plain data.
func summary() -> Dictionary:
	var normal := plays.filter(func(p: Dictionary) -> bool: return not p["is_try"])
	var tries := plays.filter(func(p: Dictionary) -> bool: return p["is_try"])
	var n := normal.size()
	var out := {
		"config": config_name,
		"seed": seed_value,
		"games": games.size(),
		"games_requested": games_requested,
		"plays": n,
		"tries": tries.size(),
		"errors": error_count(),
	}
	# Passing and yards.
	var attempts := normal.filter(func(p: Dictionary) -> bool: return p["pass_attempt"])
	var completions := attempts.filter(func(p: Dictionary) -> bool: return p["complete"])
	out["pass_attempts"] = attempts.size()
	out["completion_rate"] = _ratio(completions.size(), attempts.size())
	out["yards_per_play"] = _mean_of(normal, "yards")
	out["yards_per_run_play"] = _mean_of(normal.filter(func(p: Dictionary) -> bool: return not p["pass_play"]), "yards")
	out["yards_per_pass_play"] = _mean_of(normal.filter(func(p: Dictionary) -> bool: return p["pass_play"]), "yards")
	out["yards_per_attempt"] = _mean_of(attempts, "yards")
	# Rates per normal play.
	for key in ["TOUCHDOWN", "INTERCEPTED", "INCOMPLETE", "THROW_AWAY", "TIMEOUT"]:
		out["rate_" + key.to_lower()] = _ratio(normal.filter(func(p: Dictionary) -> bool: return p["result"] == key).size(), n)
	out["rate_sack"] = _ratio(normal.filter(func(p: Dictionary) -> bool: return p["sack"]).size(), n)
	out["rate_safety"] = _ratio(normal.filter(func(p: Dictionary) -> bool: return p["safety"]).size(), n)
	# Turnovers: takeaways (pick-sixes included) and turnovers on downs. A
	# safety is its own line.
	out["rate_turnover"] = _ratio(normal.filter(func(p: Dictionary) -> bool:
		return p["takeaway"] or p["turnover_on_downs"]).size(), n)
	out["rate_turnover_on_downs"] = _ratio(normal.filter(func(p: Dictionary) -> bool: return p["turnover_on_downs"]).size(), n)
	out["rate_success"] = _ratio(normal.filter(func(p: Dictionary) -> bool: return p["success"]).size(), n)
	# Tries.
	# Tries, as the rules scored them: a run try is good for 1, a pass try for 2
	# (only after a completed forward pass).
	for kind: String in ["RUN", "PASS"]:
		var of_kind := tries.filter(func(p: Dictionary) -> bool: return p["try_kind"] == kind)
		var key := kind.to_lower() + "_tries"
		out[key] = of_kind.size()
		out[key + "_good_rate"] = _ratio(of_kind.filter(func(p: Dictionary) -> bool: return int(p["points"]) > 0).size(), of_kind.size())
	out["try_pass_share"] = _ratio(out["pass_tries"], tries.size())
	# Scores.
	var totals: Array[float] = []
	var margins: Array[float] = []
	var team_points: Array[float] = []
	var wins := [0, 0, 0]
	var plays_per_game: Array[float] = []
	for g in games:
		var a := float(g["score_0"])
		var b := float(g["score_1"])
		totals.append(a + b)
		margins.append(absf(a - b))
		team_points.append(a)
		team_points.append(b)
		plays_per_game.append(float(g["plays"]))
		wins[0 if a > b else (1 if b > a else 2)] += 1
	out["points_per_team_game"] = _mean(team_points)
	out["points_per_game_total"] = _mean(totals)
	out["score_spread_sd"] = _sd(totals)
	out["average_margin"] = _mean(margins)
	out["team_0_wins"] = wins[0]
	out["team_1_wins"] = wins[1]
	out["ties"] = wins[2]
	out["overtime_games"] = games.filter(func(g: Dictionary) -> bool: return g.get("overtime", false)).size()
	out["plays_per_game"] = _mean(plays_per_game)
	out["offense_plays"] = _by_play(normal, "offense_play")
	out["defense_plays"] = _by_play(normal, "defense_play")
	# Yeet mode (#789): only when the sim ran with the meter.
	out["yeet"] = normal.any(func(p: Dictionary) -> bool: return p.has("yeet_offense"))
	if out["yeet"]:
		var hot := normal.filter(func(p: Dictionary) -> bool: return p.get("yeet_offense", false))
		var cold := normal.filter(func(p: Dictionary) -> bool:
			return not p.get("yeet_offense", false) and not p.get("yeet_defense", false))
		var hot_def := normal.filter(func(p: Dictionary) -> bool: return p.get("yeet_defense", false))
		var cash_ins: Array[float] = []
		var clashes := 0
		for g in games:
			cash_ins.append(float(g.get("yeet_cash_ins", 0)))
			clashes += int(g.get("yeet_clashes", 0))
		out["yeet_cash_ins_per_game"] = _mean(cash_ins)
		out["yeet_clashes"] = clashes
		out["yeet_offense_play_share"] = _ratio(hot.size(), n)
		out["yeet_defense_play_share"] = _ratio(hot_def.size(), n)
		out["yeet_offense_td_rate"] = _ratio(hot.filter(func(p: Dictionary) -> bool: return p["result"] == "TOUCHDOWN").size(), hot.size())
		out["yeet_offense_yards_per_play"] = _mean_of(hot, "yards")
		out["no_yeet_td_rate"] = _ratio(cold.filter(func(p: Dictionary) -> bool: return p["result"] == "TOUCHDOWN").size(), cold.size())
		out["no_yeet_yards_per_play"] = _mean_of(cold, "yards")
	out["never_called"] = (offense_playbook + defense_playbook).filter(func(n: String) -> bool:
		return not out["offense_plays"].has(n) and not out["defense_plays"].has(n))
	return out


## The report for a PR or the weekly QA note.
func to_markdown() -> String:
	var s := summary()
	var lines: Array[String] = []
	lines.append("# AI-vs-AI sim: %s" % s["config"])
	lines.append("")
	lines.append("Seed %d, %d of %d games, %d plays (+%d tries), %d errors." % [
		s["seed"], s["games"], s["games_requested"], s["plays"], s["tries"], s["errors"]])
	lines.append("")
	lines.append("## Headline")
	lines.append("")
	lines.append("| Metric | Value |")
	lines.append("| --- | --- |")
	for row in [
			["Completion rate", _pct(s["completion_rate"]) + " of %d attempts" % s["pass_attempts"]],
			["Yards per play", _f(s["yards_per_play"])],
			["Yards per run play", _f(s["yards_per_run_play"])],
			["Yards per pass play", _f(s["yards_per_pass_play"])],
			["Points per team per game", _f(s["points_per_team_game"])],
			["Total points per game (SD)", "%s (%s)" % [_f(s["points_per_game_total"]), _f(s["score_spread_sd"])]],
			["Average margin", _f(s["average_margin"])],
			["Wins team 0 / team 1 / ties", "%d / %d / %d" % [s["team_0_wins"], s["team_1_wins"], s["ties"]]],
			["Games to overtime", "%d" % s["overtime_games"]],
			["Snaps per game (tries included)", _f(s["plays_per_game"])],
			["Successful plays", _pct(s["rate_success"])],
			["Touchdown / play", _pct(s["rate_touchdown"])],
			["Interception / play", _pct(s["rate_intercepted"])],
			["Sack / play", _pct(s["rate_sack"])],
			["Safety / play", _pct(s["rate_safety"])],
			["Turnover / play (takeaways + on downs)", _pct(s["rate_turnover"])],
			["Turnover on downs / play", _pct(s["rate_turnover_on_downs"])],
			["Incomplete / play", _pct(s["rate_incomplete"])],
			["Throw-away / play", _pct(s["rate_throw_away"])],
			["Timeout (stuck play) / play", _pct(s["rate_timeout"])],
			["Run tries good (1 pt)", "%s of %d" % [_pct(s["run_tries_good_rate"]), s["run_tries"]]],
			["Pass tries good (2 pt)", "%s of %d" % [_pct(s["pass_tries_good_rate"]), s["pass_tries"]]],
			["Tries that were passes", _pct(s["try_pass_share"])],
		]:
		lines.append("| %s | %s |" % row)
	if s["yeet"]:
		lines.append("")
		lines.append("## Yeet mode")
		lines.append("")
		lines.append("| Metric | Value |")
		lines.append("| --- | --- |")
		for row in [
				["Cash-ins per game (both teams)", _f(s["yeet_cash_ins_per_game"])],
				["Cash-ins cancelled by a clash", "%d" % s["yeet_clashes"]],
				["Plays with the offense in Yeet mode", _pct(s["yeet_offense_play_share"])],
				["Plays with the defense in Yeet mode", _pct(s["yeet_defense_play_share"])],
				["Touchdown / play, offense in Yeet mode", _pct(s["yeet_offense_td_rate"])],
				["Yards / play, offense in Yeet mode", _f(s["yeet_offense_yards_per_play"])],
				["Touchdown / play, nobody in Yeet mode", _pct(s["no_yeet_td_rate"])],
				["Yards / play, nobody in Yeet mode", _f(s["no_yeet_yards_per_play"])],
			]:
			lines.append("| %s | %s |" % row)
	for side in [["offense_plays", "Offense plays (most successful first)", "Success"],
			["defense_plays", "Defense plays (best stop rate first)", "Stop rate"]]:
		lines.append("")
		lines.append("## %s" % side[1])
		lines.append("")
		lines.append("| Play | Calls | %s | Yards/play | TD | INT |" % side[2])
		lines.append("| --- | --- | --- | --- | --- | --- |")
		var rows: Array = []
		for name: String in s[side[0]]:
			var r: Dictionary = s[side[0]][name]
			rows.append([name, r])
		var defense: bool = side[0] == "defense_plays"
		rows.sort_custom(func(a: Array, b: Array) -> bool:
			var ka: float = a[1]["success"]
			var kb: float = b[1]["success"]
			if ka == kb:
				return a[0] < b[0]
			return ka < kb if defense else ka > kb)
		for r in rows:
			var d: Dictionary = r[1]
			var rate: float = 1.0 - float(d["success"]) if defense else float(d["success"])
			lines.append("| %s | %d | %s | %s | %d | %d |" % [r[0], d["calls"], _pct(rate), _f(d["yards"]), d["touchdowns"], d["interceptions"]])
	if not s["never_called"].is_empty():
		lines.append("")
		lines.append("Never called: %s." % ", ".join(s["never_called"]))
	lines.append("")
	lines.append("## Issues")
	lines.append("")
	if issues.is_empty():
		lines.append("None: no timeouts, stuck games or plays that failed to start.")
	else:
		var shown := issues.slice(0, 50)
		for i in shown:
			lines.append("- " + i)
		if issues.size() > shown.size():
			lines.append("- ... and %d more (see the JSON)" % (issues.size() - shown.size()))
	return "\n".join(lines) + "\n"


func to_json() -> String:
	var data := summary()
	data["issues"] = issues
	data["game_scores"] = games.map(func(g: Dictionary) -> Array: return [g["score_0"], g["score_1"]])
	return JSON.stringify(data, "  ", true)


static func _by_play(records: Array, key: String) -> Dictionary:
	var out := {}
	for p: Dictionary in records:
		var name: String = p[key]
		if not out.has(name):
			out[name] = {"calls": 0, "yards_total": 0.0, "wins": 0, "touchdowns": 0, "interceptions": 0}
		var r: Dictionary = out[name]
		r["calls"] += 1
		r["yards_total"] += float(p["yards"])
		r["wins"] += 1 if p["success"] else 0
		r["touchdowns"] += 1 if p["result"] == "TOUCHDOWN" else 0
		r["interceptions"] += 1 if p["result"] == "INTERCEPTED" else 0
	for name: String in out:
		var r: Dictionary = out[name]
		r["yards"] = snappedf(r["yards_total"] / r["calls"], 0.001)
		r["success"] = snappedf(float(r["wins"]) / r["calls"], 0.0001)
		r.erase("yards_total")
		r.erase("wins")
	return out


static func _ratio(a: int, b: int) -> float:
	return snappedf(float(a) / b, 0.0001) if b > 0 else 0.0


static func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for v in values:
		total += v
	return snappedf(total / values.size(), 0.001)


static func _mean_of(records: Array, key: String) -> float:
	var values: Array[float] = []
	for p: Dictionary in records:
		values.append(float(p[key]))
	return _mean(values)


static func _sd(values: Array[float]) -> float:
	if values.size() < 2:
		return 0.0
	var m := 0.0
	for v in values:
		m += v
	m /= values.size()
	var acc := 0.0
	for v in values:
		acc += (v - m) * (v - m)
	return snappedf(sqrt(acc / (values.size() - 1)), 0.001)


static func _pct(v: float) -> String:
	return "%.1f%%" % (v * 100.0)


static func _f(v: float) -> String:
	return "%.2f" % v
