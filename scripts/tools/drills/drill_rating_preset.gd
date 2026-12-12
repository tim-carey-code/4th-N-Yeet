# A rating level a drill runs at (issue #616). Phase 4 makes speeds
# rating-driven, so every drill runs at a low, a mid and a high rating and the
# logger measures all three without new drills.
#
# 40, 70 and 99 are the real endpoints and midpoint of RatingMapping:
# PlayerData.RATING_MIN is 40 and RATING_MAX is 99.
class_name DrillRatingPreset
extends Resource

@export var id: StringName = &""
@export_range(40, 99) var rating: int = 70
## The PlayerData ratings the preset sets. Everything else keeps its default.
@export var rating_names: Array[StringName] = [&"speed", &"agility"]


## Sets the preset's ratings on `data`.
func apply_to(data: PlayerData) -> void:
	for rating_name in rating_names:
		data.set(rating_name, rating)


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("preset id is empty")
	if rating < PlayerData.RATING_MIN or rating > PlayerData.RATING_MAX:
		errors.append("%s rating %d is outside %d to %d" % [id, rating,
				PlayerData.RATING_MIN, PlayerData.RATING_MAX])
	for rating_name in rating_names:
		if not PlayerData.RATING_NAMES.has(rating_name):
			errors.append("%s names unknown rating '%s'" % [id, rating_name])
	return errors
