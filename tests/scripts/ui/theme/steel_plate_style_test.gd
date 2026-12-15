# gdUnit4 tests for SteelPlateStyle, the Molten Steel plate drawing (issue #794).
extends GdUnitTestSuite


func _plate() -> SteelPlateStyle:
	var s := SteelPlateStyle.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color("#4A5057"), Color("#2B2F33"), Color("#1E2124")])
	s.fill = g
	return s


func test_outline_cuts_two_corners_or_all_four() -> void:
	var s := _plate()
	s.chamfer_px = 10.0
	var r := Rect2(0, 0, 200, 50)
	assert_int(s._outline(r, r.get_center().y).size()).is_equal(6)
	s.chamfer_all_corners = true
	assert_int(s._outline(r, r.get_center().y).size()).is_equal(8)
	s.chamfer_px = 0.0
	assert_int(s._outline(r, r.get_center().y).size()).is_equal(4)


func test_slant_leans_the_top_edge_forward() -> void:
	var s := _plate()
	s.chamfer_px = 0.0
	s.slant = 0.14
	var r := Rect2(0, 0, 200, 50)
	var pts := s._outline(r, r.get_center().y)
	# Top-left sits right of bottom-left by slant * height.
	assert_float(pts[0].x - pts[3].x).is_equal_approx(0.14 * 50.0, 0.01)


func test_chamfer_never_exceeds_the_plate() -> void:
	var s := _plate()
	s.chamfer_px = 500.0
	var r := Rect2(0, 0, 40, 20)
	for p: Vector2 in s._outline(r, r.get_center().y):
		assert_bool(r.grow(0.01).has_point(p)).is_true()


func test_set_corner_radius_all_sets_the_chamfer() -> void:
	var s := _plate()
	s.set_corner_radius_all(7)
	assert_float(s.chamfer_px).is_equal(7.0)


## Draws every feature on a real control so a broken draw path errors here.
func test_draws_every_feature_on_a_control() -> void:
	var s := _plate()
	s.slant = 0.14
	s.rivets = true
	s.stripe_color = Color("#0FA3B1")
	s.stripe_px = 5.0
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.glow_color = Color(1, 0.4, 0, 0.7)
	s.glow_px = 10.0
	var panel := auto_free(Panel.new()) as Panel
	panel.size = Vector2(300, 60)
	panel.add_theme_stylebox_override(&"panel", s)
	add_child(panel)
	await await_idle_frame()
	s.draw(panel.get_canvas_item(), Rect2(Vector2.ZERO, panel.size))
	s.draw(panel.get_canvas_item(), Rect2(Vector2.ZERO, Vector2(1, 1)))
	assert_bool(panel.is_visible_in_tree()).is_true()
