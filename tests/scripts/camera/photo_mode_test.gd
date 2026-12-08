# Tests for PhotoMode and PhotoModeTuning (issue #184).
extends GdUnitTestSuite

const ARENA_7V7 := "res://data/arenas/capsule_7v7.tres"
const ARENA_11V11 := "res://data/arenas/standard_11v11.tres"
const DT := 1.0 / 60.0

var _nodes: Array[Node] = []


func after_test() -> void:
	for n: Node in _nodes:
		if is_instance_valid(n):
			if n.is_inside_tree():
				n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _add(n: Node) -> Node:
	add_child(n)
	_nodes.append(n)
	return n


class Rig:
	var photo: PhotoMode
	var source: Camera3D
	var env: Environment
	var hud: CanvasLayer


func _rig(arena_path: String = ARENA_7V7) -> Rig:
	var r := Rig.new()
	r.source = _add(Camera3D.new()) as Camera3D
	r.source.fov = 60.0
	r.source.global_position = Vector3(0.0, 10.0, -12.0)
	r.source.look_at(Vector3(0.0, 1.0, 6.0))
	r.source.make_current()
	r.env = Environment.new()
	r.env.adjustment_enabled = false
	r.env.adjustment_brightness = 1.0
	r.env.adjustment_contrast = 1.0
	r.env.adjustment_saturation = 1.0
	r.hud = _add(CanvasLayer.new()) as CanvasLayer
	r.photo = _add(PhotoMode.new()) as PhotoMode
	var hud_nodes: Array[Node] = [r.hud]
	r.photo.setup(load(arena_path) as ArenaData, r.source, r.env, hud_nodes)
	return r


func test_default_tuning_validates_and_catches_bad_values() -> void:
	var t := load("res://data/match/photo_mode_tuning.tres") as PhotoModeTuning
	assert_array(Array(t.validate())).is_empty()
	assert_int(t.filter_count()).is_between(3, 4)
	assert_bool(PhotoModeTuning.new().validate().is_empty()).is_false()
	var bad := t.duplicate() as PhotoModeTuning
	bad.fov_min_deg = 120.0
	bad.filter_contrast = PackedFloat32Array([1.0])
	assert_int(bad.validate().size()).is_equal(2)


func test_position_is_clamped_to_the_arena_for_both_sizes() -> void:
	for path: String in [ARENA_7V7, ARENA_11V11]:
		var r := _rig(path)
		var arena := load(path) as ArenaData
		var t := r.photo.tuning
		var far := r.photo.clamp_position(Vector3(9999.0, 9999.0, -9999.0))
		assert_float(far.x).is_equal_approx(arena.total_width_m() / 2.0 - t.wall_margin_m, 0.001)
		assert_float(far.z).is_equal_approx(-(arena.total_length_m() / 2.0 - t.wall_margin_m), 0.001)
		assert_float(far.y).is_equal_approx(t.max_height_m, 0.001)
		assert_float(r.photo.clamp_position(Vector3(0.0, -5.0, 0.0)).y).is_equal_approx(t.min_height_m, 0.001)


func test_flying_into_a_wall_stops_at_the_envelope() -> void:
	var r := _rig()
	assert_bool(r.photo.enter()).is_true()
	for i in 2000:
		r.photo.step(DT, Vector3(1.0, 1.0, 0.0), Vector2.ZERO, 0.0)
	var pos := r.photo.get_camera().global_position
	var arena := r.photo.arena
	assert_float(pos.x).is_less_equal(arena.total_width_m() / 2.0 - r.photo.tuning.wall_margin_m + 0.001)
	assert_float(pos.y).is_less_equal(r.photo.tuning.max_height_m + 0.001)


func test_fov_is_clamped() -> void:
	var r := _rig()
	r.photo.enter()
	for i in 600:
		r.photo.step(DT, Vector3.ZERO, Vector2.ZERO, 1.0)
	assert_float(r.photo.get_camera().fov).is_equal_approx(r.photo.tuning.fov_max_deg, 0.001)
	for i in 1200:
		r.photo.step(DT, Vector3.ZERO, Vector2.ZERO, -1.0)
	assert_float(r.photo.get_camera().fov).is_equal_approx(r.photo.tuning.fov_min_deg, 0.001)


func test_pitch_is_limited_and_forward_follows_the_view() -> void:
	var r := _rig()
	r.photo.enter()
	for i in 600:
		r.photo.step(DT, Vector3.ZERO, Vector2(0.0, 1.0), 0.0)
	var pitch := absf(r.photo.get_camera().global_transform.basis.get_euler().x)
	assert_float(pitch).is_less_equal(deg_to_rad(r.photo.tuning.max_pitch_deg) + 0.001)
	# The source camera looks downfield (+Z): moving forward gains Z.
	var r2 := _rig()
	r2.photo.enter()
	var z0 := r2.photo.get_camera().global_position.z
	r2.photo.step(0.1, Vector3(0.0, 0.0, 1.0), Vector2.ZERO, 0.0)
	assert_float(r2.photo.get_camera().global_position.z).is_greater(z0)


func test_enter_and_exit_restore_camera_hud_and_environment() -> void:
	var r := _rig()
	assert_bool(r.photo.enter()).is_true()
	assert_bool(r.photo.is_active()).is_true()
	assert_bool(r.photo.get_camera().current).is_true()
	assert_bool(r.source.current).is_false()
	r.photo.next_filter()
	r.photo.toggle_hud()
	assert_bool(r.hud.visible).is_false()
	assert_bool(r.env.adjustment_enabled).is_true()
	r.photo.exit()
	assert_bool(r.photo.is_active()).is_false()
	assert_bool(r.source.current).is_true()
	assert_bool(r.hud.visible).is_true()
	assert_bool(r.env.adjustment_enabled).is_false()
	assert_float(r.env.adjustment_saturation).is_equal(1.0)
	assert_float(r.env.adjustment_contrast).is_equal(1.0)


func test_a_hud_that_was_already_hidden_stays_hidden_after_exit() -> void:
	var r := _rig()
	r.hud.visible = false
	r.photo.enter()
	r.photo.toggle_hud()
	r.photo.toggle_hud()
	assert_bool(r.hud.visible).is_false()
	r.photo.close()
	assert_bool(r.hud.visible).is_false()


func test_filters_cycle_and_wrap_and_standard_is_the_original_look() -> void:
	var r := _rig()
	r.photo.enter()
	var n := r.photo.tuning.filter_count()
	for i in n - 1:
		r.photo.next_filter()
	assert_int(r.photo.get_filter_index()).is_equal(n - 1)
	assert_float(r.env.adjustment_saturation).is_equal_approx(
			r.photo.tuning.filter_saturation[n - 1], 0.001)
	r.photo.next_filter()
	assert_int(r.photo.get_filter_index()).is_equal(0)
	assert_bool(r.env.adjustment_enabled).is_false()


func test_hint_bar_uses_translated_text_and_hides_with_the_hud() -> void:
	var r := _rig()
	r.photo.enter()
	var text := r.photo.get_hint_bar().text
	assert_str(text).is_not_empty()
	assert_str(text).not_contains("HUD_PHOTO")
	r.photo.toggle_hud()
	assert_bool(r.photo.get_hint_bar().is_visible_in_tree()).is_false()


func test_exit_signal_and_close_without_signal() -> void:
	var r := _rig()
	var count := [0]
	r.photo.exited.connect(func() -> void: count[0] += 1)
	r.photo.enter()
	r.photo.close()
	assert_int(count[0]).is_equal(0)
	r.photo.enter()
	r.photo.exit()
	assert_int(count[0]).is_equal(1)


func test_game_clock_does_not_drift_while_photo_mode_is_active() -> void:
	var r := _rig()
	var clock := MatchClock.new()
	clock.auto_advance = false
	_add(clock)
	var before := clock.get_game_clock_sec()
	r.photo.enter()
	for i in 300:
		r.photo.step(DT, Vector3(1.0, 0.0, 1.0), Vector2(1.0, 0.0), 1.0)
	assert_float(clock.get_game_clock_sec()).is_equal(before)
	assert_int(r.photo.process_mode).is_equal(Node.PROCESS_MODE_WHEN_PAUSED)


func test_cannot_enter_twice_or_without_a_source_camera() -> void:
	var r := _rig()
	assert_bool(r.photo.enter()).is_true()
	assert_bool(r.photo.enter()).is_false()
	var lone := _add(PhotoMode.new()) as PhotoMode
	assert_bool(lone.enter()).is_false()
