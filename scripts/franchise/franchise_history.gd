# Per-season summaries of a Franchise run for the Trophy Room (issue #302),
# node-free. One entry is { "season", "wins", "losses", "ties", "finish",
# "champion", "seed" }: the user's regular-season record, how far he got in the
# playoffs, who won the title and the user's seed (0 when he missed them).
class_name FranchiseHistory
extends RefCounted

const CHAMPION := "champion"
const RUNNER_UP := "runner_up"
const SEMIFINAL := "semifinal"
const MISSED := "missed"
const FINISHES: Array[String] = [CHAMPION, RUNNER_UP, SEMIFINAL, MISSED]


## The summary of the season in state, taken at the end of the playoffs.
static func summarize(state: FranchiseState) -> Dictionary:
	var wins := 0
	var losses := 0
	var ties := 0
	for row in state.standings():
		if row["team"] == state.user_team:
			wins = int(row["wins"])
			losses = int(row["losses"])
			ties = int(row["ties"])
	return {"season": state.season, "wins": wins, "losses": losses, "ties": ties,
		"finish": finish_of(state), "champion": state.champion,
		"seed": state.seeds.find(state.user_team) + 1}


## How far the user got this season: CHAMPION, RUNNER_UP (lost the
## championship), SEMIFINAL (lost the first round) or MISSED (no playoff spot).
static func finish_of(state: FranchiseState) -> String:
	if state.champion == state.user_team and state.champion != "":
		return CHAMPION
	var in_title_game := false
	for g in state.games:
		if g["kind"] == FranchiseSchedule.CHAMPIONSHIP and (g["home"] == state.user_team or g["away"] == state.user_team):
			in_title_game = true
	if in_title_game:
		return RUNNER_UP
	return SEMIFINAL if state.seeds.has(state.user_team) else MISSED


## Titles won across the entries.
static func championships(history: Array[Dictionary]) -> int:
	var n := 0
	for e in history:
		if e["finish"] == CHAMPION:
			n += 1
	return n


## All-time regular-season record as [wins, losses, ties].
static func all_time_record(history: Array[Dictionary]) -> Array[int]:
	var out: Array[int] = [0, 0, 0]
	for e in history:
		out[0] += int(e["wins"])
		out[1] += int(e["losses"])
		out[2] += int(e["ties"])
	return out


## An entry read back from save data, with bad fields mended; null when it
## has no season.
static func entry_from_dict(d: Dictionary) -> Variant:
	if not d.has("season"):
		return null
	var finish := str(d.get("finish", MISSED))
	if not FINISHES.has(finish):
		finish = MISSED
	return {"season": int(d["season"]), "wins": int(d.get("wins", 0)),
		"losses": int(d.get("losses", 0)), "ties": int(d.get("ties", 0)),
		"finish": finish, "champion": str(d.get("champion", "")), "seed": int(d.get("seed", 0))}
