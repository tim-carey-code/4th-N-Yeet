# Tests for scenes/match/hud/offscreen_arrow.gd and its tuning (issue #524).
extends GdUnitTestSuite

const SCREEN := Vector2(1280, 720)
const MARGIN := Vector2(48.0, 96.0)

var _arrow: OffscreenArrow
var _camera: Camera3D
var _target: Node3D


func before_test() -> void:
	_camera = Camera3D.new()
	# Projected right after it is placed, with no physics tick in between (#548).
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	_camera.global_position = Vector3(0, 10, -12)
	_camera.look_at(Vector3(0, 1, 6))
	_camera.current = true
	_target = Node3D.new()
	add_child(_target)
	_arrow = OffscreenArrow.new()
	_arrow.camera = _camera
	_arrow.target_provider = func() -> Node3D: return _target
	add_child(_arrow)


func after_test() -> void:
	for n: Node in [_arrow, _target, _camera]:
		if is_instance_valid(n):
			remove_child(n)
			n.free()


func test_tuning_validates_and_bad_values_are_reported() -> void:
	var t := load("res://data/ui/hud_tuning.tres") as HudTuning
	assert_array(Array(t.validate())).is_empty()
	assert_int(t.offscreen_arrow_size_px).is_greater(0)
	var bad := t.duplicate() as HudTuning
	bad.offscreen_arrow_size_px = -1
	bad.offscreen_arrow_margin_px = Vector2i(-1, 5)
	bad.offscreen_arrow_target_height_m = NAN
	assert_int(bad.validate_offscreen_arrow().size()).is_equal(2)  # size/margin together, then height


func test_a_target_in_view_shows_no_arrow() -> void:
	var r := OffscreenArrow.place(SCREEN, MARGIN, Vector2(640, 360), false)
	assert_bool(r["show"]).is_false()
	assert_bool(OffscreenArrow.place(SCREEN, MARGIN, MARGIN + Vector2.ONE, false)["show"]).is_false()


func test_a_target_off_the_right_edge_puts_the_arrow_on_the_right() -> void:
	var r := OffscreenArrow.place(SCREEN, MARGIN, Vector2(2000, 360), false)
	assert_bool(r["show"]).is_true()
	assert_float((r["pos"] as Vector2).x).is_equal_approx(SCREEN.x - MARGIN.x, 0.01)
	assert_float((r["pos"] as Vector2).y).is_equal_approx(360.0, 0.01)
	assert_float(r["angle"]).is_equal_approx(0.0, 0.001)


func test_each_edge_points_the_right_way() -> void:
	var left := OffscreenArrow.place(SCREEN, MARGIN, Vector2(-500, 360), false)
	assert_float((left["pos"] as Vector2).x).is_equal_approx(MARGIN.x, 0.01)
	assert_float(absf(left["angle"])).is_equal_approx(PI, 0.001)
	var top := OffscreenArrow.place(SCREEN, MARGIN, Vector2(640, -400), false)
	assert_float((top["pos"] as Vector2).y).is_equal_approx(MARGIN.y, 0.01)
	assert_float(top["angle"]).is_equal_approx(-PI / 2.0, 0.001)
	var bottom := OffscreenArrow.place(SCREEN, MARGIN, Vector2(640, 1200), false)
	assert_float((bottom["pos"] as Vector2).y).is_equal_approx(SCREEN.y - MARGIN.y, 0.01)
	assert_float(bottom["angle"]).is_equal_approx(PI / 2.0, 0.001)


func test_a_corner_target_puts_the_arrow_inside_the_margin_on_the_diagonal() -> void:
	var r := OffscreenArrow.place(SCREEN, MARGIN, Vector2(5000, 4000), false)
	var pos: Vector2 = r["pos"]
	assert_float(pos.x).is_less_equal(SCREEN.x - MARGIN.x + 0.01)
	assert_float(pos.y).is_less_equal(SCREEN.y - MARGIN.y + 0.01)
	assert_float(pos.x).is_greater_equal(MARGIN.x)
	assert_float(pos.y).is_greater_equal(MARGIN.y)
	assert_float(r["angle"]).is_greater(0.0)


func test_a_target_behind_the_camera_is_mirrored_through_the_centre() -> void:
	# Projected up-left of centre while behind: the way to turn is down-right.
	var r := OffscreenArrow.place(SCREEN, MARGIN, Vector2(600, 300), true)
	assert_bool(r["show"]).is_true()
	assert_float(r["angle"]).is_greater(0.0)
	assert_float(r["angle"]).is_less(PI / 2.0)
	# Exactly at the centre while behind: points down.
	var s := OffscreenArrow.place(SCREEN, MARGIN, SCREEN * 0.5, true)
	assert_float(s["angle"]).is_equal_approx(PI / 2.0, 0.001)
	assert_float((s["pos"] as Vector2).y).is_equal_approx(SCREEN.y - MARGIN.y, 0.01)


func test_a_huge_margin_never_breaks_the_math() -> void:
	var r := OffscreenArrow.place(Vector2(100, 100), Vector2(80, 80), Vector2(500, 50), false)
	assert_bool(r["show"]).is_true()
	assert_bool((r["pos"] as Vector2).is_finite()).is_true()
	assert_float((r["pos"] as Vector2).x).is_greater_equal(50.0)
	var asym := OffscreenArrow.place(Vector2(100, 100), Vector2(80, 10), Vector2(500, 50), false)
	assert_bool(asym["show"]).is_true()
	assert_bool((asym["pos"] as Vector2).is_finite()).is_true()
	assert_float((asym["pos"] as Vector2).x).is_greater_equal(50.0)
	var zero := OffscreenArrow.place(Vector2.ZERO, Vector2(40, 40), Vector2(10, 10), false)
	assert_bool(zero["show"]).is_true()
	assert_bool((zero["pos"] as Vector2).is_finite()).is_true()


func test_in_view_player_has_no_arrow_and_an_off_screen_one_does() -> void:
	_target.global_position = Vector3(0, 0, 0)
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_false()
	# This camera looks down +Z, so +X is the left of the screen.
	_target.global_position = Vector3(-400, 0, 0)
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_true()
	var screen := _arrow.get_viewport_rect().size
	assert_float(_arrow.arrow_position().x).is_greater(screen.x * 0.5)
	assert_float(absf(_arrow.arrow_angle())).is_less(PI / 2.0)
	_target.global_position = Vector3(400, 0, 0)
	_arrow.refresh()
	assert_float(_arrow.arrow_position().x).is_less(screen.x * 0.5)
	assert_float(absf(_arrow.arrow_angle())).is_greater(PI / 2.0)


func test_a_player_behind_the_camera_still_gets_an_arrow() -> void:
	_target.global_position = Vector3(0, 0, -60)
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_true()


func test_nobody_controlled_hides_the_arrow() -> void:
	_target.global_position = Vector3(400, 0, 0)
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_true()
	_arrow.target_provider = func() -> Node3D: return null
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_false()
	_arrow.target_provider = Callable()
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_false()


func test_a_freed_target_hides_the_arrow_without_errors() -> void:
	var gone := Node3D.new()
	add_child(gone)
	gone.global_position = Vector3(400, 0, 0)
	var ref := [gone]
	_arrow.target_provider = func() -> Variant: return ref[0]
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_true()
	remove_child(gone)
	gone.free()
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_false()


func test_it_follows_a_switch_of_the_controlled_player() -> void:
	var other := Node3D.new()
	add_child(other)
	other.global_position = Vector3(400, 0, 0)
	_target.global_position = Vector3(-400, 0, 0)
	var holder := {"t": _target}
	_arrow.target_provider = func() -> Node3D: return holder["t"]
	_arrow.refresh()
	var first := _arrow.arrow_position().x
	holder["t"] = other
	_arrow.refresh()
	assert_float(_arrow.arrow_position().x).is_less(first)
	remove_child(other)
	other.free()


func test_no_camera_or_size_zero_hides_the_arrow() -> void:
	_target.global_position = Vector3(400, 0, 0)
	_arrow.camera = null
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_false()
	_arrow.camera = _camera
	var t := _arrow.tuning.duplicate() as HudTuning
	t.offscreen_arrow_size_px = 0
	_arrow.tuning = t
	_arrow.refresh()
	assert_bool(_arrow.is_arrow_shown()).is_false()


func test_the_hud_has_the_arrow_and_it_takes_a_provider() -> void:
	var hud := (load("res://scenes/match/hud/hud.tscn") as PackedScene).instantiate() as Hud
	hud.setup(null, null, null, _camera, null)
	add_child(hud)
	var arrow := hud.get_offscreen_arrow()
	assert_object(arrow).is_not_null()
	assert_object(arrow.camera).is_same(_camera)
	remove_child(hud)
	hud.free()
