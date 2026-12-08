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
	if league_size < 2 or league_size % 2 != 0:
		errors.append("league_size must be even and at least 2")
	if playoff_teams != 4 or playoff_teams > league_size:
		errors.append("playoff_teams must be 4 (semifinal + championship) and fit the league")
	for key: String in ["xp_win", "xp_loss", "xp_tie", "xp_per_touchdown", "xp_per_challenge",
			"challenges_per_game", "xp_playoff_win", "xp_championship", "level_step_xp",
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
