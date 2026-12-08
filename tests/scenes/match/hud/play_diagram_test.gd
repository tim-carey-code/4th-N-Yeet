# Tests for the PlayDiagram drawn in the Play Picker (issue #114).
extends GdUnitTestSuite

const OFFENSE_DIR := "res://data/plays/offense"
const DEFENSE_DIR := "res://data/plays/defense"


func _plays(dir_path: String) -> Array[Play]:
	var out: Array[Play] = []
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".tres"):
			out.append(load(dir_path.path_join(f)) as Play)
	return out


func test_every_starter_play_has_a_diagram_that_fits_its_control() -> void:
	var size := Vector2(210, 150)
	for dir_path: String in [OFFENSE_DIR, DEFENSE_DIR]:
		for play: Play in _plays(dir_path):
			var bounds := PlayDiagram.bounds_for(play)
			var points: Array[Vector2] = []
			for slot: FormationSlot in play.formation.slots:
				points.append(slot.offset_yd)
			for line: Dictionary in PlayDiagram.lines_for(play):
				points.append_array(line[&"points"])
			for zone: Dictionary in PlayDiagram.zones_for(play):
				points.append(zone[&"point"])
			assert_bool(points.is_empty()).is_false()
			for point: Vector2 in points:
				var px := PlayDiagram.to_screen(point, bounds, size)
				assert_bool(Rect2(Vector2.ZERO, size).has_point(px)) \
					.override_failure_message("%s: %s is off the diagram" % [play.display_name, point]).is_true()


func test_routes_start_at_the_slot_and_go_downfield() -> void:
	var play := load(OFFENSE_DIR + "/slant_flat.tres") as Play
	var lines := PlayDiagram.lines_for(play)
	var wr := lines.filter(func(l: Dictionary) -> bool: return l[&"role"] == &"WR1")
	assert_int(wr.size()).is_equal(1)
	var pts: PackedVector2Array = wr[0][&"points"]
	assert_vector(pts[0]).is_equal(play.formation.slot_for(&"WR1").offset_yd)
	# Formation space: downfield is -y.
	assert_float(pts[pts.size() - 1].y).is_less(pts[0].y)


func test_flipped_play_draws_mirrored() -> void:
	var play := load(OFFENSE_DIR + "/slant_flat.tres") as Play
	var a := PlayDiagram.bounds_for(play)
	var b := PlayDiagram.bounds_for(play.flipped())
	assert_float(a.size.x).is_equal_approx(b.size.x, 0.001)
	assert_float(a.position.x).is_equal_approx(-b.end.x, 0.001)


func test_no_play_draws_nothing_without_error() -> void:
	assert_int(PlayDiagram.lines_for(null).size()).is_equal(0)
	assert_vector(PlayDiagram.bounds_for(null).size).is_equal(PlayDiagram.MIN_EXTENT_YD)
