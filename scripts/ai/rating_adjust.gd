# Rating shifts for difficulty (issue #179, docs/gdd/07): the opponent rating
# bonus and the comeback assist both add points to every one of a team's 18
# ratings. Player data is never edited: each call returns copies.
class_name RatingAdjust
extends RefCounted


## A copy of the player with `points` added to every rating, kept inside the
## rating range (PlayerData.RATING_MIN to RATING_MAX). Null stays null.
static func shifted(player: PlayerData, points: int) -> PlayerData:
	if player == null:
		return null
	var out := player.duplicate() as PlayerData
	if points == 0:
		return out
	for rating in PlayerData.RATING_NAMES:
		out.set(rating, clampi(player.get_rating(rating) + points, PlayerData.RATING_MIN, PlayerData.RATING_MAX))
	return out


## Copies of every player in the list, shifted. Empty slots stay null.
static func shifted_list(players: Array[PlayerData], points: int) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	for p in players:
		out.append(shifted(p, points))
	return out
