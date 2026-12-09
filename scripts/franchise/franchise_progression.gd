# Team XP, levels and attribute points (issue #181, docs/gdd/09). Node-free; all
# numbers from FranchiseTuning.
#
# XP per game: win / loss (or tie), each touchdown, style points, completed game
# challenges (up to the number offered), and on top of a win a playoff-win bonus
# and a championship bonus. Every level costs more XP than the last (200, 250,
# 300...) and gives attribute points. Game outcomes also award attribute points.
# A point buys +1 on any player's rating up to cheap_rating_max; above that a
# +1 costs expensive_cost points. No rating goes past the player's potential or
# rating_cap. Unspent points carry over.
#
# Scout points (issue #194, docs/gdd/09) are a second currency earned from wins
# and challenges; they narrow prospect rating ranges in the drafts. A respec
# (GDD 09: costs a full team level) takes a player's bought +1s back off his
# ratings and refunds the points, so they can be spent elsewhere.
class_name FranchiseProgression
extends RefCounted

## The team's progress, JSON-safe.
class TeamProgress:
	var xp_total: int = 0
	## XP earned towards the next level.
	var xp_into_level: int = 0
	var level: int = 1
	var unspent_points: int = 0
	## Scout points for narrowing prospect ranges (issue #194).
	var scout_points: int = 0

	func to_dict() -> Dictionary:
		return {"xp_total": xp_total, "xp_into_level": xp_into_level, "level": level,
			"unspent_points": unspent_points, "scout_points": scout_points}

	static func from_dict(d: Dictionary) -> TeamProgress:
		var p := TeamProgress.new()
		p.xp_total = int(d.get("xp_total", 0))
		p.xp_into_level = int(d.get("xp_into_level", 0))
		p.level = int(d.get("level", 1))
		p.unspent_points = int(d.get("unspent_points", 0))
		p.scout_points = int(d.get("scout_points", 0))
		return p


## XP for one game. stats: { "touchdowns", "style_points", "challenges" } (missing
## keys count 0). outcome: 1 win, 0 tie, -1 loss. kind: a FranchiseSchedule kind.
static func game_xp(outcome: int, kind: String, stats: Dictionary, tuning: FranchiseTuning) -> int:
	var xp := tuning.xp_win if outcome > 0 else (tuning.xp_tie if outcome == 0 else tuning.xp_loss)
	xp += tuning.xp_per_touchdown * maxi(int(stats.get("touchdowns", 0)), 0)
	xp += maxi(int(stats.get("style_points", 0)), 0) / tuning.style_points_per_xp
	xp += tuning.xp_per_challenge * clampi(int(stats.get("challenges", 0)), 0, tuning.challenges_per_game)
	if outcome > 0 and (kind == FranchiseSchedule.SEMIFINAL or kind == FranchiseSchedule.CHAMPIONSHIP):
		xp += tuning.xp_playoff_win
		if kind == FranchiseSchedule.CHAMPIONSHIP:
			xp += tuning.xp_championship
	return xp


## Attribute points for one game. Outcome: 1 win, 0 tie, -1 loss.
static func game_attribute_points(outcome: int, tuning: FranchiseTuning) -> int:
	if outcome > 0:
		return tuning.points_per_win
	if outcome < 0:
		return tuning.points_per_loss
	return tuning.points_per_tie


## Adds XP, levelling up as often as it covers. Returns the levels gained.
static func add_xp(progress: TeamProgress, xp: int, tuning: FranchiseTuning) -> int:
	var gained := 0
	progress.xp_total += maxi(xp, 0)
	progress.xp_into_level += maxi(xp, 0)
	while progress.xp_into_level >= tuning.xp_for_level(progress.level):
		progress.xp_into_level -= tuning.xp_for_level(progress.level)
		progress.level += 1
		progress.unspent_points += tuning.points_per_level
		gained += 1
	return gained


## Scout points earned for one game (GDD 09: from wins and challenges), beside
## the XP. Same inputs as game_xp.
static func game_scout_points(outcome: int, kind: String, stats: Dictionary,
		tuning: FranchiseTuning) -> int:
	var points := 0
	if outcome > 0:
		points += tuning.scout_points_per_win
		if kind == FranchiseSchedule.SEMIFINAL or kind == FranchiseSchedule.CHAMPIONSHIP:
			points += tuning.scout_points_per_playoff_win
	points += tuning.scout_points_per_challenge \
		* clampi(int(stats.get("challenges", 0)), 0, tuning.challenges_per_game)
	return points


## Points a +1 costs on a rating now at current (cheap up to cheap_rating_max).
static func raise_cost(current: int, tuning: FranchiseTuning) -> int:
	return tuning.cheap_cost if current + 1 <= tuning.cheap_rating_max else tuning.expensive_cost


## The highest a player's rating can go: his potential, never past rating_cap.
static func rating_ceiling(player: FranchisePlayer, tuning: FranchiseTuning) -> int:
	return mini(player.potential, tuning.rating_cap)


## Spends points for +1 on the player's rating. Returns false, and changes
## nothing, if the rating is unknown, at its ceiling or the points don't cover it.
## Records what was bought, so a respec can undo it.
static func try_raise(progress: TeamProgress, player: FranchisePlayer, rating: StringName,
		tuning: FranchiseTuning) -> bool:
	if not PlayerData.RATING_NAMES.has(rating):
		return false
	var current := player.get_rating(rating)
	if current + 1 > rating_ceiling(player, tuning):
		return false
	var cost := raise_cost(current, tuning)
	if progress.unspent_points < cost:
		return false
	progress.unspent_points -= cost
	player.set_rating(rating, current + 1)
	var name := String(rating)
	player.boosts[name] = int(player.boosts.get(name, 0)) + 1
	player.spent_points += cost
	return true


## Respec (GDD 09: costs a full team level): takes back every +1 attribute
## points bought on this player, refunds the points they cost, and drops the
## team a level. Returns false, and changes nothing, when the team has no level
## to give up or the player never spent a point. Ratings that drifted below
## their boosted value (offseason decline) just keep the refund on the points.
static func respec(progress: TeamProgress, player: FranchisePlayer,
		tuning: FranchiseTuning) -> bool:
	if player.spent_points <= 0:
		return false
	if progress.level - tuning.respec_level_cost < 1:
		return false
	progress.level -= tuning.respec_level_cost
	for r in player.boosts:
		var rating := StringName(String(r))
		var current := player.get_rating(rating)
		var restored := clampi(current - int(player.boosts[r]), tuning.rating_floor,
			rating_ceiling(player, tuning))
		player.set_rating(rating, restored)
	progress.unspent_points += player.spent_points
	player.spent_points = 0
	player.boosts = {}
	return true
