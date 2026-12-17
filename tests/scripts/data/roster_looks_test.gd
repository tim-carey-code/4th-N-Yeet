# Roster looks (#892): every hand-made roster player has his own look, so no two
# teammates look alike, and the quarterback wears the cap.
extends GdUnitTestSuite

const ROSTERS := ["res://data/teams/roster_bandits.tres", "res://data/teams/roster_wreckers.tres"]


func _look(p: PlayerData) -> Array:
	# What shows: hair is hidden under a cap, beanie or durag (a headband shows it).
	var hidden := p.headwear != PlayerData.Headwear.NONE and p.headwear != PlayerData.Headwear.HEADBAND
	return [p.skin_tone, p.face, p.headwear, -1 if hidden else p.hair_style]


func test_no_two_teammates_look_alike() -> void:
	for path: String in ROSTERS:
		var roster := load(path) as TeamRoster
		var seen := {}
		for p in roster.players:
			var look := _look(p)
			assert_bool(seen.has(look)).override_failure_message("%s: %s looks like %s"
					% [path, p.display_name(), seen.get(look, "")]).is_false()
			seen[look] = p.display_name()


func test_the_quarterback_wears_the_cap() -> void:
	for path: String in ROSTERS:
		for p in (load(path) as TeamRoster).players:
			if p.offense_position == &"QB":
				assert_int(p.headwear).is_equal(PlayerData.Headwear.CAP)


func test_the_starters_mix_skin_tones_hair_and_heads() -> void:
	for path: String in ROSTERS:
		var players := (load(path) as TeamRoster).players
		var tones := {}
		var faces := {}
		var styles := {}
		for i in mini(7, players.size()):
			tones[players[i].skin_tone] = true
			faces[players[i].face] = true
			styles[players[i].hair_style] = true
		assert_int(tones.size()).is_greater_equal(5)
		assert_int(faces.size()).is_greater_equal(3)
		assert_int(styles.size()).is_greater_equal(4)
