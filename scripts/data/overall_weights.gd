# Position-weighted Overall rating formula (issue #168, docs/gdd/08). Data file:
# data/players/overall_weights.tres. The game-designer balances the weights.
class_name OverallWeights
extends Resource

const WEIGHT_SUM_TOLERANCE := 0.0001

## Position (StringName) -> { rating name (StringName) -> weight (float) }.
## Each position's weights sum to 1.0.
@export var weights: Dictionary = {}


func has_position(position: StringName) -> bool:
	return weights.has(position)


## Overall for one position, rounded to a whole number. 0 when the position
## has no weights.
func overall_for(player: PlayerData, position: StringName) -> int:
	if not weights.has(position):
		return 0
	var total := 0.0
	var table: Dictionary = weights[position]
	for r in table:
		total += float(table[r]) * float(player.get_rating(r))
	return roundi(total)


## Problems with the table, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for pos in PlayerData.OFFENSE_POSITIONS + PlayerData.DEFENSE_POSITIONS:
		if not weights.has(pos):
			errors.append("no weights for position %s" % pos)
	for pos in weights:
		var sum := 0.0
		var table: Dictionary = weights[pos]
		for r in table:
			if not PlayerData.RATING_NAMES.has(r):
				errors.append("%s: unknown rating %s" % [pos, r])
			var w := float(table[r])
			if w < 0.0:
				errors.append("%s: negative weight for %s" % [pos, r])
			sum += w
		if absf(sum - 1.0) > WEIGHT_SUM_TOLERANCE:
			errors.append("%s: weights sum to %.3f, not 1.0" % [pos, sum])
	return errors
