# Pre-snap rules with no scene in them (issue #165, docs/gdd/05 and 06): which
# plays the audible strip offers, and the line of scrimmage clamp that keeps a
# shifting defender on his side of the ball before the snap. Field-size
# agnostic: works on any playbook and any formation, 7v7 or 11v11.
class_name PreSnapAudibles
extends RefCounted

## Not a try: no try filter.
const NO_TRY := -1


## The plays the audible strip offers, at most count, from playbook only:
## first the saved audibles (presets, in their order), then the rest of the
## playbook in its order. The play now called (flipped or not) is left out.
## try_choice is a CoachAI.TryChoice on a try (the offense's plays must fit it,
## PlayPicker.play_fits_try), or NO_TRY.
static func choose(playbook: Array[Play], presets: Array[Play], current: Play, count: int,
		try_choice: int = NO_TRY) -> Array[Play]:
	var out: Array[Play] = []
	var ordered: Array[Play] = []
	for p: Play in presets:
		var in_book := _find(playbook, p)
		if in_book != null:
			ordered.append(in_book)
	for p: Play in playbook:
		if p != null and _find(ordered, p) == null:
			ordered.append(p)
	for p: Play in ordered:
		if out.size() >= count:
			break
		if current != null and same_play(p, current):
			continue
		if try_choice != NO_TRY and p.is_offense() \
				and not PlayPicker.play_fits_try(p, try_choice as CoachAI.TryChoice):
			continue
		out.append(p)
	return out


## True when a and b are the same play, flipped or not (Play.flipped() makes a
## copy with the same name).
static func same_play(a: Play, b: Play) -> bool:
	if a == null or b == null:
		return false
	if a == b:
		return true
	return a.display_name != "" and a.display_name == b.display_name and a.category == b.category


## A defender's spot (field yards) kept at least gap_yd on the defense's side of
## the line of scrimmage at los_yd. offense_dir: the way the offense attacks
## (+1 toward the away goal line). Only the downfield coordinate changes.
static func clamp_to_defense_side(pos_yd: Vector2, los_yd: float, offense_dir: int, gap_yd: float) -> Vector2:
	var limit := los_yd + offense_dir * gap_yd
	if (pos_yd.y - limit) * offense_dir < 0.0:
		return Vector2(pos_yd.x, limit)
	return pos_yd


## An offensive player's spot (field yards) kept at least gap_yd on the
## offense's side of the line of scrimmage at los_yd (gap 0 = no further than
## the line itself). offense_dir: the way the offense attacks (+1 toward the
## away goal line). Only the downfield coordinate changes (issue #235).
static func clamp_to_offense_side(pos_yd: Vector2, los_yd: float, offense_dir: int, gap_yd: float) -> Vector2:
	var limit := los_yd - offense_dir * gap_yd
	if (pos_yd.y - limit) * offense_dir > 0.0:
		return Vector2(pos_yd.x, limit)
	return pos_yd


static func _find(plays: Array[Play], play: Play) -> Play:
	for p: Play in plays:
		if same_play(p, play):
			return p
	return null
