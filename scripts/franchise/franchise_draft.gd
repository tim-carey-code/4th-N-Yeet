# Franchise drafts (issue #194, docs/gdd/09): the preseason Street Draft and the
# offseason Rookie Draft share one snake-draft session. Node-free and JSON-safe.
#
# A session is a list of teams in snake order, a pool of prospects and the picks
# made so far. The user picks on his turn (FranchiseState checks his roster
# room); every AI pick auto-runs right after, so after each user pick the session
# sits on the user's next turn or on done. Each AI pick seeds its own rng from
# the run seed, season, kind and pick number, so a draft plays out identically
# across saves. AI teams draft by need (they fill their open spots, one pick per
# round) + best available on the prospect's true quality, with seeded noise so
# drafts differ between runs.
class_name FranchiseDraft
extends RefCounted

const STREET := "street"
const ROOKIE := "rookie"


class Session:
	extends RefCounted

	var kind: String = FranchiseDraft.STREET
	## Season the draft runs in (part of the AI pick seeds).
	var season: int = 1
	## Teams in snake order (seeded shuffle of the league's team ids).
	var teams: Array[String] = []
	var user_team: String = ""
	## Picks per team (Street Draft: roster_cap; Rookie Draft: rookie_rounds).
	var rounds: int = 0
	## Prospects on the board, in board order. Every prospect of the pool stays
	## here (picks reference them by id), so the draft history keeps names,
	## ratings and scouting state for the result screen.
	var pool: Array[FranchiseProspects.Prospect] = []
	## Made picks, in order: { "round", "team", "prospect_id" }.
	var picks: Array[Dictionary] = []
	var seed_value: int = 0


	## A session with a seeded snake order. pool comes from FranchiseProspects.
	static func create(p_kind: String, p_season: int, team_ids: Array[String],
			p_user_team: String, p_rounds: int,
			p_pool: Array[FranchiseProspects.Prospect], p_seed: int,
			order_rng: RandomNumberGenerator) -> Session:
		var s := Session.new()
		s.kind = p_kind
		s.season = p_season
		s.teams = team_ids.duplicate()
		FranchiseSchedule.shuffle(s.teams, order_rng)
		s.user_team = p_user_team
		s.rounds = p_rounds
		s.pool = p_pool.duplicate()
		s.seed_value = p_seed
		return s


	func total_picks() -> int:
		return rounds * teams.size()


	func is_done() -> bool:
		return picks.size() >= total_picks()


	## The team on the clock, "" when the draft is done.
	func current_team() -> String:
		if is_done():
			return ""
		return _team_at(picks.size())


	func is_user_turn() -> bool:
		return current_team() == user_team


	## The board prospect with this id, or null.
	func find_prospect(prospect_id: int) -> FranchiseProspects.Prospect:
		for p in pool:
			if p.id == prospect_id:
				return p
		return null


	## The prospects not picked yet, in board order.
	func unpicked() -> Array[FranchiseProspects.Prospect]:
		var taken: Dictionary = {}
		for pick in picks:
			taken[int(pick["prospect_id"])] = true
		var out: Array[FranchiseProspects.Prospect] = []
		for p in pool:
			if not taken.has(p.id):
				out.append(p)
		return out


	## Prospects drafted by `team_id` in pick order.
	func team_picks(team_id: String) -> Array[FranchiseProspects.Prospect]:
		var out: Array[FranchiseProspects.Prospect] = []
		for pick in picks:
			if str(pick["team"]) != team_id:
				continue
			var p := find_prospect(int(pick["prospect_id"]))
			if p != null:
				out.append(p)
		return out


	## True when this prospect has already been picked.
	func is_picked(prospect_id: int) -> bool:
		for pick in picks:
			if int(pick["prospect_id"]) == prospect_id:
				return true
		return false


	## The user takes a board prospect. Only on his turn; the caller owns the
	## roster (cap room) and what happens to the player afterwards.
	func user_pick(prospect_id: int) -> bool:
		if not is_user_turn():
			return false
		var p := find_prospect(prospect_id)
		if p == null or is_picked(prospect_id):
			return false
		picks.append({"round": picks.size() / maxi(teams.size(), 1),
			"team": user_team, "prospect_id": prospect_id})
		return true


	## Runs AI picks until it is the user's turn again or the draft is done.
	func advance_to_user_or_done(tuning: FranchiseTuning, existing_archetypes: Dictionary = {}) -> void:
		while ai_pick(tuning, existing_archetypes):
			pass


	## One AI pick when an AI team is on the clock. Returns false on the user's
	## turn, when done, or when the board is empty (a session always has at
	## least one pick per slot: the tuning validates the pool sizes).
	func ai_pick(tuning: FranchiseTuning, existing_archetypes: Dictionary = {}) -> bool:
		if is_done() or is_user_turn():
			return false
		var board := unpicked()
		if board.is_empty():
			return false
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value, season, kind, "ai_pick", picks.size()])
		var noise := maxi(tuning.draft_ai_noise, 0)
		var dup_weight := maxi(tuning.draft_ai_duplicate_archetype_penalty, 0)
		var team := current_team()
		var prior: Dictionary = existing_archetypes.get(team, {})
		var arch_counts: Dictionary = prior.duplicate()
		for picked in team_picks(team):
			arch_counts[picked.archetype] = int(arch_counts.get(picked.archetype, 0)) + 1
		var best: FranchiseProspects.Prospect = null
		var best_score := -1
		for p in board:
			var dup_penalty := int(arch_counts.get(p.archetype, 0)) * dup_weight
			var score: int = p.draft_score() - dup_penalty + rng.randi_range(-noise, noise)
			if best == null or score > best_score:
				best = p
				best_score = score
		picks.append({"round": picks.size() / maxi(teams.size(), 1),
			"team": team, "prospect_id": best.id})
		return true


	func to_dict() -> Dictionary:
		var board: Array = []
		for p in pool:
			board.append(p.to_dict())
		return {
			"kind": kind,
			"season": season,
			"teams": Array(teams),
			"user_team": user_team,
			"rounds": rounds,
			"pool": board,
			"picks": picks.duplicate(),
			"seed": seed_value,
		}


	static func from_dict(d: Dictionary) -> Session:
		var s := Session.new()
		s.kind = str(d.get("kind", FranchiseDraft.STREET))
		s.season = int(d.get("season", 1))
		for t in d.get("teams", []):
			s.teams.append(str(t))
		s.user_team = str(d.get("user_team", ""))
		s.rounds = int(d.get("rounds", 0))
		for p in d.get("pool", []):
			s.pool.append(FranchiseProspects.Prospect.from_dict(p))
		for pick in d.get("picks", []):
			var pick_dict: Dictionary = pick
			s.picks.append({"round": int(pick_dict["round"]), "team": str(pick_dict["team"]),
				"prospect_id": int(pick_dict["prospect_id"])})
		s.seed_value = int(d.get("seed", 0))
		return s


	## The team picking at this 0-based slot: snake order, so round 1 runs
	## first-to-last, round 2 last-to-first, and so on.
	func _team_at(slot: int) -> String:
		var n := maxi(teams.size(), 1)
		var round := slot / n
		var pos := slot % n
		if round % 2 == 1:
			pos = n - 1 - pos
		return teams[pos]
