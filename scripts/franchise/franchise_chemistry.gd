# Franchise player morale, hot/cold form streaks, and team chemistry (#343).
# Pure RefCounted, JSON-safe, keyed by player jersey so roster cuts never shift
# other players' morale or tenure. Computes bounded temporary rating shifts
# compatible with RatingAdjust.shifted() without mutating permanent ratings.
class_name FranchiseChemistry
extends RefCounted

enum Form { COLD, NEUTRAL, HOT, ON_FIRE }

const DEFAULT_TUNING := preload("res://data/franchise/chemistry_tuning.tres")

var tuning: FranchiseChemistryTuning
## jersey (int) -> morale score (-max_morale .. +max_morale).
var morale: Dictionary = {}
## jersey (int) -> consecutive seasons on the team.
var tenure_seasons: Dictionary = {}
## Positive for consecutive wins, negative for consecutive losses.
var team_streak: int = 0


func _init(p_tuning: FranchiseChemistryTuning = DEFAULT_TUNING) -> void:
	tuning = p_tuning if p_tuning != null else DEFAULT_TUNING


func get_morale(jersey: int) -> int:
	return int(morale.get(jersey, 0))


func get_tenure(jersey: int) -> int:
	return int(tenure_seasons.get(jersey, 0))


func form_of(jersey: int) -> Form:
	var m := get_morale(jersey)
	if m >= tuning.on_fire_threshold:
		return Form.ON_FIRE
	if m >= tuning.hot_threshold:
		return Form.HOT
	if m <= tuning.cold_threshold:
		return Form.COLD
	return Form.NEUTRAL


## Temporary match rating shift for a player (form + roster continuity bonus).
func match_rating_shift(jersey: int) -> int:
	var shift := 0
	match form_of(jersey):
		Form.COLD: shift = tuning.cold_rating_shift
		Form.HOT: shift = tuning.hot_rating_shift
		Form.ON_FIRE: shift = tuning.on_fire_rating_shift
	var chem := mini(get_tenure(jersey) / tuning.seasons_per_chem_point, tuning.max_chemistry_bonus)
	var streak_bonus := signi(team_streak) * tuning.team_streak_rating_shift \
			if absi(team_streak) >= tuning.streak_threshold else 0
	return shift + chem + streak_bonus


## Records a completed game for the roster:
## `starters` and `bench` are Arrays of jersey ints; `tds_by_jersey` maps jersey -> TDs scored.
func record_game(won: bool, tied: bool, starters: Array[int], bench: Array[int],
		tds_by_jersey: Dictionary = {}) -> void:
	if won:
		team_streak = team_streak + 1 if team_streak > 0 else 1
	elif not tied:
		team_streak = team_streak - 1 if team_streak < 0 else -1
	var base_delta := 0 if tied else (tuning.win_delta if won else tuning.loss_delta)
	for jersey: int in starters:
		var tds := int(tds_by_jersey.get(jersey, 0))
		_shift_morale(jersey, base_delta + tds * tuning.td_bonus_delta)
	for jersey: int in bench:
		_shift_morale(jersey, tuning.bench_delta)


## Advances offseason tenure for returning jerseys and decays morale halfway toward 0.
func advance_offseason(returning_jerseys: Array[int]) -> void:
	team_streak = 0
	var keep := {}
	for jersey: int in returning_jerseys:
		keep[jersey] = true
		tenure_seasons[jersey] = get_tenure(jersey) + 1
		var m := get_morale(jersey)
		var decayed := signi(m) * int(floor(absf(float(m)) * tuning.offseason_morale_decay))
		morale[jersey] = decayed
	for j in morale.keys():
		if not keep.has(j):
			morale.erase(j)
	for j in tenure_seasons.keys():
		if not keep.has(j):
			tenure_seasons.erase(j)


func remove_player(jersey: int) -> void:
	morale.erase(jersey)
	tenure_seasons.erase(jersey)


func to_dict() -> Dictionary:
	var m_out := {}
	for j in morale:
		m_out[str(j)] = int(morale[j])
	var t_out := {}
	for j in tenure_seasons:
		t_out[str(j)] = int(tenure_seasons[j])
	return {"morale": m_out, "tenure_seasons": t_out, "team_streak": team_streak}


static func from_dict(d: Dictionary, p_tuning: FranchiseChemistryTuning = DEFAULT_TUNING) -> FranchiseChemistry:
	var c := FranchiseChemistry.new(p_tuning)
	c.team_streak = int(d.get("team_streak", 0))
	var m_in: Variant = d.get("morale", {})
	if m_in is Dictionary:
		for k in m_in:
			c.morale[int(str(k))] = clampi(int(m_in[k]), -c.tuning.max_morale, c.tuning.max_morale)
	var t_in: Variant = d.get("tenure_seasons", {})
	if t_in is Dictionary:
		for k in t_in:
			c.tenure_seasons[int(str(k))] = maxi(int(t_in[k]), 0)
	return c


func _shift_morale(jersey: int, delta: int) -> void:
	morale[jersey] = clampi(get_morale(jersey) + delta, -tuning.max_morale, tuning.max_morale)
