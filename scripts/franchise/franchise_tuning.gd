# Every number Franchise mode uses (issue #181, docs/gdd/09). Data file:
# data/franchise/franchise_tuning.tres. Values the GDD gives are copied; the rest
# are designer guesses, marked in the comments.
class_name FranchiseTuning
extends Resource

@export_group("League")
## Teams in the league (GDD 09: 8). Must be even.
@export var league_size: int = 0
## Teams that make the playoffs (GDD 09: top 4, semifinal then championship).
@export var playoff_teams: int = 0

@export_group("Team XP (GDD 09 table)")
@export var xp_win: int = 0
@export var xp_loss: int = 0
## A tie (regular season only; playoffs can't tie) earns this. Guess: the loss XP.
@export var xp_tie: int = 0
@export var xp_per_touchdown: int = 0
## Style points per 1 XP.
@export var style_points_per_xp: int = 0
@export var xp_per_challenge: int = 0
## Challenges offered per game; more completed than this don't count.
@export var challenges_per_game: int = 0
## On top of the win XP.
@export var xp_playoff_win: int = 0
## On top of the win and playoff-win XP.
@export var xp_championship: int = 0

@export_group("Levels and attribute points (GDD 09)")
## XP from level 1 to level 2.
@export var level_first_xp: int = 0
## Each later level costs this much more than the one before.
@export var level_step_xp: int = 0
## Attribute points per level.
@export var points_per_level: int = 0
## Attribute points earned by the user's team for a completed game.
@export var points_per_loss: int = 0
@export var points_per_win: int = 0
@export var points_per_tie: int = 0
## Up to this rating a +1 costs cheap_cost points; above it, expensive_cost.
@export var cheap_rating_max: int = 0
@export var cheap_cost: int = 0
@export var expensive_cost: int = 0
## No rating goes above this, whatever the potential.
@export var rating_cap: int = 0
## Ratings never fall below this (PlayerData's range).
@export var rating_floor: int = 0

@export_group("Players (guesses)")
## A new franchise player's potential: his best rating plus a roll in this range,
## capped at rating_cap.
@export var potential_headroom_min: int = 0
@export var potential_headroom_max: int = 0
## Hidden retirement age (GDD 09: 31 to 38, most often 33 to 35): ages from
## retirement_age_min upward, one weight per age.
@export var retirement_age_min: int = 0
@export var retirement_age_weights: PackedFloat32Array = PackedFloat32Array()

@export_group("Offseason growth (guesses)")
## Players this age or younger grow each offseason.
@export var young_age_max: int = 0
## Ratings a young player gains, and by how much each.
@export var young_growth_ratings: int = 0
@export var young_growth_amount: int = 0
## Players this age or older decline (GDD 09: 30+).
@export var decline_age_min: int = 0
@export var decline_ratings: int = 0
@export var decline_amount: int = 0

@export_group("Roster (GDD 09: cap 10, 3 bench spots)")
## Players on the franchise roster at most. Starters come first (the team's
## PlayerData roster order), the bench follows.
@export var roster_cap: int = 0
## Bench spots the preseason Street Draft fills (GDD 09: 3).
@export var bench_spots: int = 0

@export_group("Prospects and drafts (guesses, GDD 09)")
## Board size of the preseason Street Draft (GDD 09: 30 prospects).
@export var street_pool_size: int = 0
## Board size of the Rookie Draft (guess: 2 rounds x 8 teams, plus spares).
@export var rookie_pool_size: int = 0
## Rounds in the offseason Rookie Draft (GDD 09: 2). 0 disables the draft.
@export var rookie_rounds: int = 0
## Prospect age range (rookies; guess: 19 to 22).
@export var prospect_age_min: int = 0
@export var prospect_age_max: int = 0
## Every prospect rating rolls between these (guesses), then the archetype's
## key ratings (see FranchiseProspects.ARCHETYPE_RATINGS) get a flat boost.
@export var prospect_rating_min: int = 0
@export var prospect_rating_max: int = 0
@export var prospect_archetype_boost: int = 0
## Share of generated players who wear a cap, beanie, headband or durag (#892); the rest
## show their hair. A guess.
@export var prospect_headwear_chance: float = 0.0
## Hidden potential rolls between these, never below a rating he already has.
@export var prospect_potential_min: int = 0
@export var prospect_potential_max: int = 0
## Chance a generated prospect wears a helmet (GDD 08: most do).
@export_range(0.0, 1.0) var prospect_helmet_chance: float = 0.0
@export_range(0.0, 1.0) var prospect_right_handed_chance := 0.78
## AI teams pick best available plus a random roll in +- this, so drafts
## differ between runs (GDD 09: "a little randomness").
@export var draft_ai_noise: int = 0
## Points taken off a prospect's AI draft score for each player of the same
## archetype the picking team already holds, so AI rosters stay balanced.
@export var draft_ai_duplicate_archetype_penalty: int = 0
## Hidden potential grade thresholds, A down to C (D is everything below C).
@export var grade_a_min: int = 0
@export var grade_b_min: int = 0
@export var grade_c_min: int = 0

@export_group("Free agents (guesses, issue #266)")
## Low-tier players a new franchise starts the Free Agents pool with.
@export var free_agent_start_size: int = 0
## The offseason tops the pool back up to this many when it has fewer.
@export var free_agent_floor: int = 0
## The pool never holds more than this; the weakest players leave first.
@export var free_agent_cap: int = 0
## Generated free agents are older and weaker than draft prospects: their ages,
## rating rolls and potential roll in these ranges.
@export var free_agent_age_min: int = 0
@export var free_agent_age_max: int = 0
@export var free_agent_rating_min: int = 0
@export var free_agent_rating_max: int = 0
@export var free_agent_potential_min: int = 0
@export var free_agent_potential_max: int = 0

@export_group("Scouting (GDD 09: scout points narrow ranges)")
## Scout points a new franchise starts with (Nick set 20, 2026-12-16; was 5).
@export var scout_points_start: int = 0
## Scout points earned per win, playoff win on top, and completed challenge.
@export var scout_points_per_win: int = 0
@export var scout_points_per_playoff_win: int = 0
@export var scout_points_per_challenge: int = 0
## Scout points one narrowing step costs.
@export var scout_cost_per_step: int = 0
## A rating shows as a window of this many points at first (GDD 09: e.g.
## 72-85), shrinking by narrow_per_point per step, never under width_min.
@export var scout_range_width_start: int = 0
@export var scout_range_narrow_per_point: int = 0
@export var scout_range_width_min: int = 0
## Potential window after the first scout, narrowing on each later scout.
@export var scout_potential_window_start := 9
@export var scout_potential_narrow_per_step := 2
@export var scout_potential_window_min := 3
## Share of the uncertainty below the projected potential. A smaller share
## favors showing upside in the estimate.
@export_range(0.0, 1.0) var scout_potential_downside_share := 0.25

@export_group("Respec and recruiting (GDD 09)")
## Team levels a respec costs (GDD 09: a full level, so 1).
@export var respec_level_cost: int = 0
## The recruit-after-win rule: beat a playoff team and you may swap a bench
## player for one of theirs. Optional per GDD 09.
@export var recruit_rule_enabled: bool = false
## Age range of the player a playoff win puts on offer (guesses).
@export var recruit_age_min: int = 0
@export var recruit_age_max: int = 0

@export_group("Heat (GDD 09 difficulty ramp)")
## Season 1 d_start by difficulty id (GDD 09: Pro 0.30; the others are guesses).
@export var season_one_d_start: Dictionary = {}
## d_end - d_start in a season (GDD 09: 0.30 to 0.50 on Pro).
@export var season_d_span: float = 0.0
## Games in the season for the ramp, playoffs included (GDD 09: 9).
@export var ramp_games: int = 0
## Opponent ratings rise by +1 overall every this many games (GDD 09: 2).
@export var opponent_bonus_every_games: int = 0
## The season step (+0.10) and cap (1.0) come from here.
@export var difficulty_levels: DifficultyLevels


## Problems with the values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if prospect_headwear_chance <= 0.0 or prospect_headwear_chance >= 1.0:
		errors.append("prospect_headwear_chance must be between 0 and 1")
	if league_size < 2 or league_size % 2 != 0:
		errors.append("league_size must be even and at least 2")
	if playoff_teams != 4 or playoff_teams > league_size:
		errors.append("playoff_teams must be 4 (semifinal + championship) and fit the league")
	for key: String in ["xp_win", "xp_loss", "xp_tie", "xp_per_touchdown", "xp_per_challenge",
			"challenges_per_game", "xp_playoff_win", "xp_championship", "level_step_xp",
			"points_per_loss", "points_per_win", "points_per_tie",
			"young_growth_ratings", "young_growth_amount", "decline_ratings", "decline_amount"]:
		if int(get(key)) < 0:
			errors.append("%s must be 0 or more" % key)
	for key: String in ["style_points_per_xp", "level_first_xp", "points_per_level", "cheap_cost",
			"expensive_cost", "rating_cap", "ramp_games", "opponent_bonus_every_games"]:
		if int(get(key)) <= 0:
			errors.append("%s must be positive" % key)
	if rating_floor < 0 or rating_floor >= cheap_rating_max or cheap_rating_max > rating_cap:
		errors.append("ratings need 0 <= rating_floor < cheap_rating_max <= rating_cap")
	if potential_headroom_min < 0 or potential_headroom_max < potential_headroom_min:
		errors.append("potential headroom must be a 0+ range")
	if retirement_age_min <= 0 or retirement_age_weights.is_empty():
		errors.append("retirement ages are missing")
	var total := 0.0
	for w in retirement_age_weights:
		if w < 0.0:
			errors.append("retirement weights must be 0 or more")
		total += w
	if total <= 0.0:
		errors.append("retirement weights must add up to more than 0")
	if decline_age_min <= young_age_max:
		errors.append("decline_age_min must be above young_age_max")
	if bench_spots < 1 or roster_cap <= bench_spots:
		errors.append("roster needs 1+ bench_spots and a roster_cap above them")
	if league_size * roster_cap > street_pool_size:
		errors.append("street_pool_size must cover a pick for every team and roster spot")
	if league_size * rookie_rounds > rookie_pool_size:
		errors.append("rookie_pool_size must cover a pick for every team and round")
	if rookie_rounds < 0:
		errors.append("rookie_rounds must be 0 or more")
	for key in ["street_pool_size", "rookie_pool_size", "prospect_age_min",
			"prospect_rating_min", "prospect_potential_min", "draft_ai_noise",
			"draft_ai_duplicate_archetype_penalty",
			"grade_c_min", "scout_points_start", "scout_cost_per_step",
			"scout_range_width_min", "respec_level_cost",
			"recruit_age_min"]:
		if int(get(key)) < 0:
			errors.append("%s must be 0 or more" % key)
	for key in ["prospect_age_max", "prospect_rating_max", "prospect_potential_max",
			"scout_range_width_start", "scout_range_narrow_per_point", "recruit_age_max"]:
		if int(get(key)) <= 0:
			errors.append("%s must be positive" % key)
	for key in ["prospect_rating_min", "prospect_potential_min", "grade_c_min"]:
		if int(get(key)) < rating_floor or int(get(key)) > rating_cap:
			errors.append("%s must sit inside rating_floor..rating_cap" % key)
	for key in ["prospect_rating_max", "prospect_potential_max"]:
		if int(get(key)) < rating_floor or int(get(key)) > rating_cap:
			errors.append("%s must sit inside rating_floor..rating_cap" % key)
	if prospect_age_max < prospect_age_min or recruit_age_max < recruit_age_min:
		errors.append("age ranges must run low to high")
	if prospect_rating_max < prospect_rating_min or prospect_potential_max < prospect_potential_min:
		errors.append("prospect rating and potential ranges must run low to high")
	if not (grade_a_min > grade_b_min and grade_b_min > grade_c_min):
		errors.append("potential grades must run grade_a_min > grade_b_min > grade_c_min")
	if scout_potential_window_min < 1 or scout_potential_window_start < scout_potential_window_min \
			or scout_potential_narrow_per_step < 1:
		errors.append("scout potential window must narrow to a positive minimum")
	if not is_finite(scout_potential_downside_share) or (scout_potential_downside_share < 0.0 \
			or scout_potential_downside_share > 1.0):
		errors.append("scout_potential_downside_share must be between 0 and 1")
	for key in ["scout_points_per_win", "scout_points_per_playoff_win",
			"scout_points_per_challenge"]:
		if int(get(key)) < 0:
			errors.append("%s must be 0 or more" % key)
	if prospect_helmet_chance < 0.0 or prospect_helmet_chance > 1.0:
		errors.append("prospect_helmet_chance must be between 0 and 1")
	if not is_finite(prospect_right_handed_chance) or prospect_right_handed_chance < 0.0 \
			or prospect_right_handed_chance > 1.0:
		errors.append("prospect_right_handed_chance must be between 0 and 1")
	for key in ["free_agent_start_size", "free_agent_floor", "free_agent_cap", "free_agent_age_min",
			"free_agent_rating_min", "free_agent_potential_min"]:
		if int(get(key)) < 0:
			errors.append("%s must be 0 or more" % key)
	if free_agent_floor > free_agent_cap or free_agent_start_size > free_agent_cap:
		errors.append("free_agent_cap must cover free_agent_floor and free_agent_start_size")
	if free_agent_age_max < free_agent_age_min or free_agent_rating_max < free_agent_rating_min \
			or free_agent_potential_max < free_agent_potential_min:
		errors.append("free agent age, rating and potential ranges must run low to high")
	for key in ["free_agent_rating_min", "free_agent_rating_max", "free_agent_potential_min",
			"free_agent_potential_max"]:
		if int(get(key)) < rating_floor or int(get(key)) > rating_cap:
			errors.append("%s must sit inside rating_floor..rating_cap" % key)
	if season_d_span < 0.0:
		errors.append("season_d_span must be 0 or more")
	for id in season_one_d_start:
		var d := float(season_one_d_start[id])
		if d < 0.0 or d > 1.0:
			errors.append("season_one_d_start[%s] must be between 0 and 1" % id)
	if difficulty_levels == null:
		errors.append("difficulty_levels is missing")
	else:
		for id in season_one_d_start:
			if difficulty_levels.profile(StringName(id)) == null:
				errors.append("season_one_d_start has unknown difficulty %s" % id)
	return errors


## XP needed to go from level to level + 1 (200, 250, 300...).
func xp_for_level(level: int) -> int:
	return level_first_xp + level_step_xp * maxi(level - 1, 0)
