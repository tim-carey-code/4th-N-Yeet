# Pre-Game Tale-of-the-Tape & Key Matchup Comparator (issue #361).
# Pure RefCounted, read-only: compares two TeamRosters + OverallWeights for
# Exhibition / Franchise pre-game preview cards (Team OVR, Offense/Defense/
# Speed averages, OVR edge, and each team's Top Impact Player).
class_name MatchupPreview
extends RefCounted

const DEFAULT_WEIGHTS := preload("res://data/players/overall_weights.tres")


static func compare(home: TeamRoster, away: TeamRoster,
		weights: OverallWeights = DEFAULT_WEIGHTS, starter_count := 7) -> Dictionary:
	var h := summarize_team(home, weights, starter_count)
	var a := summarize_team(away, weights, starter_count)
	var edge_team := -1
	if int(h["overall"]) > int(a["overall"]):
		edge_team = 0
	elif int(a["overall"]) > int(h["overall"]):
		edge_team = 1
	return {
		"home": h,
		"away": a,
		"overall_diff": int(h["overall"]) - int(a["overall"]),
		"edge_team": edge_team,
		"speed_diff": float(h["avg_speed"]) - float(a["avg_speed"]),
	}


static func summarize_team(roster: TeamRoster, weights: OverallWeights = DEFAULT_WEIGHTS,
		starter_count := 7) -> Dictionary:
	if roster == null or roster.players.is_empty():
		return {"team_name": "", "overall": 0, "offense_ovr": 0, "defense_ovr": 0,
			"avg_speed": 0.0, "star_name": "", "star_jersey": 0, "star_ovr": 0}
	var starters := roster.starters(starter_count)
	if starters.is_empty():
		starters = roster.players
	var off_sum := 0
	var def_sum := 0
	var spd_sum := 0.0
	var star: PlayerData = null
	var star_ovr := -1
	for p: PlayerData in starters:
		if p == null:
			continue
		var off := p.overall(p.offense_position, weights)
		var def := p.overall(p.defense_position, weights)
		off_sum += off
		def_sum += def
		spd_sum += float(p.speed)
		var best := maxi(off, def)
		if best > star_ovr:
			star_ovr = best
			star = p
	var count := maxi(starters.size(), 1)
	var off_avg := roundi(float(off_sum) / count)
	var def_avg := roundi(float(def_sum) / count)
	return {
		"team_name": roster.team_name,
		"overall": roundi(float(off_avg + def_avg) * 0.5),
		"offense_ovr": off_avg,
		"defense_ovr": def_avg,
		"avg_speed": spd_sum / float(count),
		"star_name": star.display_name() if star != null else "",
		"star_jersey": star.jersey if star != null else 0,
		"star_ovr": maxi(star_ovr, 0),
	}
