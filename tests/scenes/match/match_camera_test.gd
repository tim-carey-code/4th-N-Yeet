# Tests for MatchCamera and CameraTuning (issue #86, feeds #28 gate build).
extends GdUnitTestSuite

const CAMERA_SCENE := preload("res://scenes/match/match_camera.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const TUNING_PATH := "res://data/match/camera_tuning.tres"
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


func _make_camera(arena_path: String = ARENA_7V7) -> MatchCamera:
	var cam := CAMERA_SCENE.instantiate() as MatchCamera
	cam.arena = load(arena_path) as ArenaData
	cam.set_physics_process(false)
	# These tests project points right after moving the camera, with no physics
	# tick in between, so they read its transform directly (#548).
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_add(cam)
	return cam


func test_default_tuning_validates_and_catches_bad_values() -> void:
	var t := load(TUNING_PATH) as CameraTuning
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()

	var empty := CameraTuning.new()
	assert_bool(empty.validate().is_empty()).is_false()

	var bad := t.duplicate() as CameraTuning
	bad.follow_back_m = 0.0
	bad.wall_margin_m = -1.0
	bad.fov_deg = 150.0
	assert_int(bad.validate().size()).is_equal(3)


func test_scene_frames_behind_offense_for_both_attack_directions() -> void:
	var cam := _make_camera()
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(0.0, 0.0, 0.0)

	# Attacking +Z: camera sits behind (-Z) and looks downfield (+Z).
	cam.setup(null, cam.arena, 1, focus)
	assert_float(cam.fov).is_equal_approx(cam.tuning.fov_deg, 0.01)
	assert_float(cam.global_position.z).is_equal_approx(-cam.tuning.follow_back_m, 0.01)
	assert_float(cam.global_position.y).is_equal_approx(cam.tuning.follow_height_m, 0.01)
	assert_float((-cam.global_basis.z).z).is_greater(0.5)

	# Attacking -Z: camera sits behind (+Z) and looks downfield (-Z).
	cam.setup(null, cam.arena, -1, focus)
	assert_float(cam.global_position.z).is_equal_approx(cam.tuning.follow_back_m, 0.01)
	assert_float((-cam.global_basis.z).z).is_less(-0.5)


func test_smoothly_follows_ball_carrier_without_snapping() -> void:
	var cam := _make_camera()
	var ball := BALL_SCENE.instantiate() as Ball
	ball.set_physics_process(false)
	ball.set_process(false)
	_add(ball)
	var carrier := _add(Node3D.new()) as Node3D
	carrier.global_position = Vector3(0.0, 0.0, -5.0)
	ball.attack_dir = 1
	ball.give_to(carrier)
	cam.setup(ball, cam.arena, 1)

	var start_pos := cam.global_position
	# Move carrier 12 m downfield and 6 m right.
	carrier.global_position = Vector3(-6.0, 0.0, 7.0)
	cam.step_camera(DT)
	# One tick moves smoothly toward target without jumping all the way there.
	assert_float(cam.global_position.distance_to(start_pos)).is_greater(0.1)
	assert_float(cam.global_position.distance_to(cam.desired_position())).is_greater(1.0)

	# Over 1.5 seconds it converges cleanly onto the carrier's framing.
	for i in 90:
		cam.step_camera(DT)
	assert_float(cam.global_position.distance_to(cam.desired_position())).is_less(0.25)


func test_tracks_ball_in_flight_with_wider_framing() -> void:
	var cam := _make_camera()
	var ball := BALL_SCENE.instantiate() as Ball
	ball.set_physics_process(false)
	ball.set_process(false)
	_add(ball)
	ball.attack_dir = 1
	ball.global_position = Vector3(4.0, 4.5, 10.0)
	ball.state = Ball.State.IN_FLIGHT
	cam.set_follow_mode(MatchCamera.FollowMode.BALL_LOCK)
	cam.set_distance(MatchCamera.Distance.STANDARD)
	cam.setup(ball, cam.arena, 1)

	assert_bool(cam.is_tracking_flight()).is_true()
	assert_float(cam.global_position.y).is_equal_approx(cam.tuning.flight_height_m, 0.01)
	assert_float(cam.global_position.z).is_equal_approx(10.0 - cam.tuning.flight_back_m, 0.01)


func test_clamps_inside_arena_walls_for_7v7_and_11v11() -> void:
	for arena_path: String in [ARENA_7V7, ARENA_11V11]:
		var cam := _make_camera(arena_path)
		var focus := _add(Node3D.new()) as Node3D
		var half_w := cam.arena.total_width_m() / 2.0
		var half_l := cam.arena.total_length_m() / 2.0
		# Place focus right in the far corner of the end zone.
		focus.global_position = Vector3(half_w + 5.0, 0.0, -half_l - 5.0)
		cam.setup(null, cam.arena, 1, focus)
		assert_float(absf(cam.global_position.x)).is_less_equal(half_w - cam.tuning.wall_margin_m + 0.001)
		assert_float(absf(cam.global_position.z)).is_less_equal(half_l - cam.tuning.wall_margin_m + 0.001)
		assert_float(cam.global_position.y).is_greater_equal(cam.tuning.min_height_m)


func test_snap_and_zero_delta_and_null_tuning_are_safe() -> void:
	var cam := _make_camera()
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(5.0, 0.0, 12.0)
	cam.setup(null, cam.arena, 1, focus)
	var before := cam.global_position
	cam.step_camera(0.0)
	assert_vector(cam.global_position).is_equal(before)

	cam.tuning = null
	cam.step_camera(DT)
	cam.snap_to_target()
	assert_vector(cam.global_position).is_equal(before)


# --- Issue #114: the play-call shot ---

func test_play_call_shot_is_wider_higher_and_shifted_off_the_formation() -> void:
	var cam := _make_camera()
	var marker := Node3D.new()
	_add(marker)
	marker.global_position = Vector3(0, 0, 5)
	cam.setup(null, load(ARENA_7V7) as ArenaData, 1, marker)
	cam.snap_to_target()
	var follow_pos := cam.global_position
	var follow_fov := cam.fov
	cam.set_play_call_shot(true)
	assert_float(cam.global_position.y).is_greater(follow_pos.y)
	assert_float(cam.fov).is_greater(follow_fov)
	# The line of scrimmage sits left of center so the picker can take the right.
	var los_screen := cam.unproject_position(marker.global_position)
	assert_float(los_screen.x).is_less(cam.get_viewport().get_visible_rect().size.x * 0.5)
	cam.set_play_call_shot(false)
	cam.snap_to_target()
	assert_float(cam.fov).is_equal_approx(follow_fov, 0.01)


func test_play_call_tuning_is_validated() -> void:
	var bad := (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	bad.play_call_height_m = 0.0
	bad.play_call_shift_m = -1.0
	assert_int(bad.validate().size()).is_equal(2)


func _flying_ball(cam: MatchCamera, pos: Vector3) -> Ball:
	var ball := BALL_SCENE.instantiate() as Ball
	ball.set_physics_process(false)
	ball.set_process(false)
	_add(ball)
	ball.attack_dir = 1
	ball.global_position = pos
	ball.state = Ball.State.IN_FLIGHT
	cam.setup(ball, cam.arena, 1)
	return ball


func test_field_mode_keeps_the_look_target_near_the_turf_on_a_high_pass() -> void:
	var cam := _make_camera()
	cam.set_follow_mode(MatchCamera.FollowMode.FIELD)
	_flying_ball(cam, Vector3(0.0, 15.0, 10.0))
	assert_float(cam.desired_look_target().y).is_less_equal(cam.tuning.field_look_max_y_m)
	cam.snap_to_target()
	# The camera looks down the field, not up at the ball.
	assert_float(cam.global_transform.basis.z.y).is_greater_equal(-0.01)


func test_ball_lock_still_follows_the_ball_up() -> void:
	var cam := _make_camera()
	cam.set_follow_mode(MatchCamera.FollowMode.BALL_LOCK)
	_flying_ball(cam, Vector3(0.0, 15.0, 10.0))
	assert_float(cam.desired_look_target().y).is_equal_approx(15.0, 0.01)


func test_wide_action_frames_between_the_ball_and_the_line_of_scrimmage() -> void:
	var cam := _make_camera()
	var los := _add(Node3D.new()) as Node3D
	los.global_position = Vector3(0.0, 0.0, -10.0)
	cam.set_follow_mode(MatchCamera.FollowMode.WIDE_ACTION)
	var ball := _flying_ball(cam, Vector3(6.0, 15.0, 20.0))
	cam.setup(ball, cam.arena, 1, los)
	var look := cam.desired_look_target()
	assert_float(look.x).is_equal_approx(3.0, 0.01)
	assert_float(look.y).is_less_equal(cam.tuning.field_look_max_y_m)
	assert_float(look.z).is_equal_approx(5.0 + cam.tuning.flight_look_ahead_m, 0.01)


func test_distance_presets_pull_back_monotonically_and_stay_in_the_arena() -> void:
	for mode: int in [MatchCamera.FollowMode.FIELD, MatchCamera.FollowMode.WIDE_ACTION, MatchCamera.FollowMode.BALL_LOCK]:
		for flying: bool in [false, true]:
			var backs: Array[float] = []
			var heights: Array[float] = []
			for preset: int in [MatchCamera.Distance.CLOSE, MatchCamera.Distance.STANDARD, MatchCamera.Distance.WIDE]:
				var cam := _make_camera()
				cam.set_follow_mode(mode as MatchCamera.FollowMode)
				cam.set_distance(preset as MatchCamera.Distance)
				var focus := _add(Node3D.new()) as Node3D
				if flying:
					_flying_ball(cam, Vector3(0.0, 4.0, 0.0))
				else:
					cam.setup(null, cam.arena, 1, focus)
				var pos := cam.desired_position()
				backs.append(-pos.z)
				heights.append(pos.y)
				assert_vector(cam.clamp_to_arena(pos)).is_equal(pos)
			assert_float(backs[0]).is_less(backs[1])
			assert_float(backs[1]).is_less(backs[2])
			assert_float(heights[0]).is_less(heights[1])
			assert_float(heights[1]).is_less(heights[2])


func test_wide_preset_near_a_wall_is_still_clamped() -> void:
	var cam := _make_camera()
	cam.set_distance(MatchCamera.Distance.WIDE)
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(0.0, 0.0, -cam.arena.total_length_m() / 2.0 + 2.0)
	cam.setup(null, cam.arena, 1, focus)
	var pos := cam.desired_position()
	assert_float(pos.z).is_greater_equal(-cam.arena.total_length_m() / 2.0 + cam.tuning.wall_margin_m - 0.001)


func test_tuning_rejects_bad_distance_scales() -> void:
	var t := (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	t.close_scale = 1.2
	t.wide_scale = 0.9
	assert_int(t.validate().size()).is_equal(2)


func test_fov_punch_narrows_the_view_at_once_and_comes_back() -> void:
	var cam := _make_camera()
	var base := cam.fov
	cam.set_fov_punch(6.0)
	assert_float(cam.fov).is_equal_approx(base - 6.0, 0.001)
	# The follow smoothing keeps heading for the narrowed value, not the old one.
	cam.step_camera(DT)
	assert_float(cam.fov).is_equal_approx(base - 6.0, 0.001)
	cam.set_fov_punch(0.0)
	assert_float(cam.fov).is_equal_approx(base, 0.001)
	cam.set_fov_punch(-3.0)
	assert_float(cam.fov_punch_deg).is_equal(0.0)


func test_fov_punch_of_zero_leaves_the_fov_alone() -> void:
	var cam := _make_camera()
	cam.fov = 66.0
	cam.set_fov_punch(0.0)
	assert_float(cam.fov).is_equal(66.0)


# --- Wall-play swing (issue #522) ---

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const WALL_NORMAL := Vector3(-1.0, 0.0, 0.0)


func _swing_camera(strength := 1.0) -> MatchCamera:
	var cam := _make_camera()
	cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	cam.tuning.wall_swing_strength = strength
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(10.0, 0.0, 4.0)
	cam.setup(null, cam.arena, 1, focus)
	return cam


func _run_swing(cam: MatchCamera, seconds: float, active: bool, normal := WALL_NORMAL) -> void:
	for i in roundi(seconds / DT):
		cam.step_wall_swing(DT, active, normal)


func test_swing_tuning_validates_and_rejects_bad_values() -> void:
	var t := (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	assert_array(Array(t.validate())).is_empty()
	t.wall_swing_strength = 1.5
	assert_bool(t.validate().is_empty()).is_false()
	t.wall_swing_strength = 1.0
	t.wall_swing_in_s = 0.0
	assert_bool(t.validate().is_empty()).is_false()
	t.wall_swing_in_s = 0.35
	t.wall_swing_side_m = -1.0
	assert_bool(t.validate().is_empty()).is_false()


func test_swing_eases_in_and_out_over_the_tuned_times() -> void:
	var cam := _swing_camera()
	_run_swing(cam, cam.tuning.wall_swing_in_s * 0.5, true)
	assert_float(cam.wall_swing_amount()).is_equal_approx(0.5, 0.05)
	_run_swing(cam, cam.tuning.wall_swing_in_s, true)
	assert_float(cam.wall_swing_amount()).is_equal(1.0)
	_run_swing(cam, cam.tuning.wall_swing_out_s * 0.5, false)
	assert_float(cam.wall_swing_amount()).is_equal_approx(0.5, 0.05)
	_run_swing(cam, cam.tuning.wall_swing_out_s, false)
	assert_float(cam.wall_swing_amount()).is_equal(0.0)


func test_full_swing_puts_the_camera_on_the_field_side_looking_along_the_wall() -> void:
	var cam := _swing_camera()
	var normal_pos := cam.desired_position()
	_run_swing(cam, cam.tuning.wall_swing_in_s + 0.1, true)
	var swung := cam.desired_position()
	# The wall normal points out of the wall toward the field (-X here).
	# The swing distances scale with the camera distance option, like the normal shot.
	var k := cam.distance_scale()
	assert_vector(swung).is_equal_approx(Vector3(10.0 - cam.tuning.wall_swing_side_m * k,
			cam.tuning.wall_swing_height_m * k, 4.0 - cam.tuning.wall_swing_back_m * k), Vector3(0.01, 0.01, 0.01))
	assert_float(swung.distance_to(normal_pos)).is_greater(3.0)


func test_swing_is_off_at_zero_strength() -> void:
	var cam := _swing_camera(0.0)
	var normal_pos := cam.desired_position()
	_run_swing(cam, 1.0, true)
	assert_float(cam.wall_swing_amount()).is_equal(0.0)
	assert_bool(cam.desired_position().is_equal_approx(normal_pos)).is_true()


func test_swing_never_leaves_the_arena() -> void:
	for arena_path: String in [ARENA_7V7, ARENA_11V11]:
		var cam := _make_camera(arena_path)
		cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
		var focus := _add(Node3D.new()) as Node3D
		var half_w := cam.arena.total_width_m() / 2.0
		focus.global_position = Vector3(half_w - 0.5, 0.0, 0.0)
		cam.setup(null, cam.arena, 1, focus)
		# A normal pointing the wrong way would put the camera outside the wall.
		_run_swing(cam, cam.tuning.wall_swing_in_s + 0.1, true, Vector3(1.0, 0.0, 0.0))
		assert_float(absf(cam.desired_position().x)).is_less_equal(half_w - cam.tuning.wall_margin_m + 0.001)


func test_swing_keeps_the_last_normal_to_swing_back_out() -> void:
	var cam := _swing_camera()
	_run_swing(cam, cam.tuning.wall_swing_in_s + 0.1, true)
	_run_swing(cam, cam.tuning.wall_swing_out_s * 0.5, false, Vector3.ZERO)
	var halfway := cam.desired_position()
	assert_float(halfway.x).is_less(10.0)
	assert_float(halfway.x).is_greater(10.0 - cam.tuning.wall_swing_side_m)


func test_snap_to_target_resets_the_swing() -> void:
	var cam := _swing_camera()
	_run_swing(cam, cam.tuning.wall_swing_in_s + 0.1, true)
	cam.snap_to_target()
	assert_float(cam.wall_swing_amount()).is_equal(0.0)


func test_a_wall_running_carrier_swings_the_camera_and_landing_swings_it_back() -> void:
	var cam := _make_camera()
	var ball := BALL_SCENE.instantiate() as Ball
	ball.set_physics_process(false)
	ball.set_process(false)
	_add(ball)
	var player := PLAYER_SCENE.instantiate() as PlayerController
	player.set_physics_process(false)
	player.human_controlled = false
	_add(player)
	player.global_position = Vector3(10.0, 0.0, 4.0)
	ball.attack_dir = 1
	ball.give_to(player)
	cam.setup(ball, cam.arena, 1)
	cam.step_camera(DT)
	assert_float(cam.wall_swing_amount()).is_equal(0.0)
	player.wall_moves.state = WallMoves.State.WALL_RUN
	player.wall_moves.wall_normal = WALL_NORMAL
	for i in 30:
		cam.step_camera(DT)
	assert_float(cam.wall_swing_amount()).is_greater(0.5)
	player.wall_moves.state = WallMoves.State.NONE
	for i in 90:
		cam.step_camera(DT)
	assert_float(cam.wall_swing_amount()).is_equal(0.0)


# --- Touchdown celebration close-up (#539) ---

func _celebration_camera(strength := 1.0, attack := 1, arena_path := ARENA_7V7) -> MatchCamera:
	var cam := _make_camera(arena_path)
	cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	cam.tuning.celebration_strength = strength
	var focus := _add(Node3D.new()) as Node3D
	cam.setup(null, cam.arena, attack, focus)
	return cam


func _scorer_at(pos: Vector3) -> Node3D:
	var scorer := _add(Node3D.new()) as Node3D
	scorer.global_position = pos
	return scorer


func _run_celebration(cam: MatchCamera, seconds: float) -> void:
	for i in roundi(seconds / DT):
		cam.step_camera(DT)


func test_celebration_tuning_validates_and_rejects_bad_values() -> void:
	var t := (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.celebration_strength).is_greater(0.0)
	t.celebration_strength = 1.5
	assert_int(t.validate().size()).is_equal(1)
	t.celebration_strength = 1.0
	t.celebration_in_s = 0.0
	assert_int(t.validate().size()).is_equal(1)
	t.celebration_in_s = 0.6
	t.celebration_side_m = -1.0
	assert_int(t.validate().size()).is_equal(1)
	t.celebration_strength = 0.0
	t.celebration_in_s = 0.0
	t.celebration_side_m = 0.0
	t.celebration_front_m = 0.0
	t.celebration_height_m = 0.0
	assert_array(Array(t.validate())).is_empty()


func test_the_celebration_eases_in_over_its_time() -> void:
	var cam := _celebration_camera()
	cam.set_celebration_shot(_scorer_at(Vector3(2.0, 0.0, 20.0)))
	assert_float(cam.celebration_amount()).is_equal(0.0)
	_run_celebration(cam, cam.tuning.celebration_in_s * 0.5)
	assert_float(cam.celebration_amount()).is_equal_approx(0.5, 0.06)
	_run_celebration(cam, cam.tuning.celebration_in_s)
	assert_float(cam.celebration_amount()).is_equal(1.0)


func test_the_close_up_is_low_and_in_front_of_the_scorer() -> void:
	var cam := _celebration_camera()
	var scorer := _scorer_at(Vector3(2.0, 0.0, 20.0))
	cam.set_celebration_shot(scorer)
	_run_celebration(cam, cam.tuning.celebration_in_s + 0.1)
	var pos := cam.desired_position()
	assert_float(pos.z).is_greater(scorer.global_position.z)
	assert_float(pos.y).is_less(cam.tuning.follow_height_m)
	assert_float(pos.y).is_equal_approx(maxf(cam.tuning.celebration_height_m, cam.tuning.min_height_m), 0.01)
	# Toward the middle of the field from a scorer on the +X side.
	assert_float(pos.x).is_less(scorer.global_position.x)
	var look := cam.desired_look_target()
	assert_float(look.y).is_equal_approx(cam.tuning.celebration_look_height_m, 0.01)
	assert_float(look.x).is_equal_approx(scorer.global_position.x, 0.01)
	assert_float(look.z).is_equal_approx(scorer.global_position.z, 0.01)


func test_the_close_up_mirrors_for_the_other_attack_direction_and_side() -> void:
	var cam := _celebration_camera(1.0, -1)
	var scorer := _scorer_at(Vector3(-2.0, 0.0, -20.0))
	cam.set_celebration_shot(scorer)
	_run_celebration(cam, cam.tuning.celebration_in_s + 0.1)
	var pos := cam.desired_position()
	assert_float(pos.z).is_less(scorer.global_position.z)
	assert_float(pos.x).is_greater(scorer.global_position.x)


func test_strength_zero_leaves_the_normal_shot() -> void:
	var cam := _celebration_camera(0.0)
	var before := cam.desired_position()
	cam.set_celebration_shot(_scorer_at(Vector3(2.0, 0.0, 20.0)))
	_run_celebration(cam, 1.0)
	assert_float(cam.celebration_amount()).is_equal(0.0)
	assert_vector(cam.desired_position()).is_equal_approx(before, Vector3(0.01, 0.01, 0.01))


func test_the_close_up_stays_inside_both_arenas() -> void:
	for path: String in [ARENA_7V7, ARENA_11V11]:
		var cam := _celebration_camera(1.0, 1, path)
		# A scorer deep in the end zone, near the wall: the shot in front would leave the arena.
		var z := cam.arena.total_length_m() / 2.0 - 1.0
		cam.set_celebration_shot(_scorer_at(Vector3(cam.arena.total_width_m() / 2.0 - 1.0, 0.0, z)))
		_run_celebration(cam, cam.tuning.celebration_in_s + 1.0)
		var pos := cam.global_position
		assert_float(absf(pos.x)).is_less_equal(cam.arena.total_width_m() / 2.0)
		assert_float(absf(pos.z)).is_less_equal(cam.arena.total_length_m() / 2.0)
		assert_float(pos.y).is_greater_equal(cam.tuning.min_height_m - 0.001)


func test_ending_the_shot_and_the_play_call_cut_clear_it() -> void:
	var cam := _celebration_camera()
	cam.set_celebration_shot(_scorer_at(Vector3(2.0, 0.0, 20.0)))
	_run_celebration(cam, 1.0)
	assert_float(cam.celebration_amount()).is_equal(1.0)
	cam.set_celebration_shot(null)
	assert_float(cam.celebration_amount()).is_equal(0.0)
	cam.set_celebration_shot(_scorer_at(Vector3(2.0, 0.0, 20.0)))
	_run_celebration(cam, 1.0)
	cam.set_play_call_shot(true)
	assert_float(cam.celebration_amount()).is_equal(0.0)


func test_a_freed_scorer_ends_the_close_up_without_errors() -> void:
	var cam := _celebration_camera()
	var scorer := Node3D.new()
	add_child(scorer)
	scorer.global_position = Vector3(2.0, 0.0, 20.0)
	cam.set_celebration_shot(scorer)
	_run_celebration(cam, 1.0)
	remove_child(scorer)
	scorer.free()
	_run_celebration(cam, 0.2)
	assert_float(cam.celebration_amount()).is_equal(0.0)


# --- Post-play whistle shot (#679) ---

func _whistle_camera(strength := 1.0) -> MatchCamera:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	cam.tuning.whistle_strength = strength
	cam.distance = MatchCamera.Distance.STANDARD
	var focus := _add(Node3D.new()) as Node3D
	cam.setup(null, cam.arena, 1, focus)
	return cam


func _run_whistle(cam: MatchCamera, seconds: float) -> void:
	for i in roundi(seconds / DT):
		cam.step_camera(DT)


func test_whistle_tuning_validates_and_rejects_bad_values() -> void:
	var t := (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.whistle_strength).is_greater(0.0)
	t.whistle_strength = 1.5
	assert_int(t.validate().size()).is_equal(1)
	t.whistle_strength = 1.0
	t.whistle_back_scale = -1.0
	assert_int(t.validate().size()).is_equal(2)
	t.whistle_back_scale = 0.0
	assert_int(t.validate().size()).is_equal(1)
	t.whistle_back_scale = 0.8
	t.whistle_height_scale = -0.5
	assert_int(t.validate().size()).is_equal(2)
	t.whistle_height_scale = 0.75
	t.whistle_in_s = -1.0
	assert_int(t.validate().size()).is_equal(2)
	t.whistle_in_s = 0.6
	t.whistle_strength = 0.0
	t.whistle_back_scale = 0.0
	t.whistle_height_scale = 0.0
	t.whistle_in_s = 0.0
	assert_array(Array(t.validate())).is_empty()


func test_the_whistle_shot_eases_in_and_follows_a_moving_target() -> void:
	var cam := _whistle_camera()
	var target := _scorer_at(Vector3(2.0, 0.0, 20.0))
	var point := Vector3(2.0, 0.0, 20.0)
	cam.set_whistle_shot(target, point)
	assert_float(cam.whistle_amount()).is_equal(0.0)
	_run_whistle(cam, cam.tuning.whistle_in_s * 0.5)
	assert_float(cam.whistle_amount()).is_equal_approx(0.5, 0.06)
	# The target slides away from the whistle-frame point: the shot follows him.
	target.global_position = Vector3(4.0, 0.0, 24.0)
	_run_whistle(cam, cam.tuning.whistle_in_s + 0.1)
	assert_float(cam.whistle_amount()).is_equal(1.0)
	var pos := cam.desired_position()
	var look := cam.desired_look_target()
	# A closer, lower shot than the follow framing, behind the sliding target.
	assert_float(pos.y).is_equal_approx(maxf(cam.tuning.follow_height_m * cam.tuning.whistle_height_scale,
			cam.tuning.min_height_m), 0.01)
	assert_float(absf(pos.z - target.global_position.z)).is_less(12.0)
	assert_float(look.x).is_equal_approx(target.global_position.x, 0.01)
	assert_float(look.z).is_equal_approx(target.global_position.z, 0.01)


func test_the_whistle_shot_without_a_target_holds_the_point() -> void:
	var cam := _whistle_camera()
	var point := Vector3(-4.0, 0.0, 8.0)
	cam.set_whistle_shot(null, point)
	_run_whistle(cam, cam.tuning.whistle_in_s + 0.1)
	assert_float(cam.whistle_amount()).is_equal(1.0)
	var pos := cam.desired_position()
	var look := cam.desired_look_target()
	assert_float(pos.x).is_equal_approx(point.x, 0.01)
	assert_float(look.x).is_equal_approx(point.x, 0.01)
	assert_float(look.z).is_equal_approx(point.z, 0.01)


func test_whistle_strength_zero_leaves_the_normal_shot() -> void:
	var cam := _whistle_camera(0.0)
	var before := cam.desired_position()
	var before_look := cam.desired_look_target()
	cam.set_whistle_shot(_scorer_at(Vector3(2.0, 0.0, 20.0)), Vector3(2.0, 0.0, 20.0))
	_run_whistle(cam, 1.0)
	assert_float(cam.whistle_amount()).is_equal(0.0)
	assert_vector(cam.desired_position()).is_equal_approx(before, Vector3(0.01, 0.01, 0.01))
	assert_vector(cam.desired_look_target()).is_equal_approx(before_look, Vector3(0.01, 0.01, 0.01))


func test_the_play_call_cut_clears_the_whistle_shot() -> void:
	var cam := _whistle_camera()
	cam.set_whistle_shot(_scorer_at(Vector3(2.0, 0.0, 20.0)), Vector3(2.0, 0.0, 20.0))
	_run_whistle(cam, 1.0)
	assert_float(cam.whistle_amount()).is_equal(1.0)
	cam.snap_to_target()
	assert_float(cam.whistle_amount()).is_equal(0.0)
	# Same for a point-only shot (no one to follow).
	cam.set_whistle_shot(null, Vector3(-4.0, 0.0, 8.0))
	_run_whistle(cam, 1.0)
	assert_float(cam.whistle_amount()).is_equal(1.0)
	cam.snap_to_target()
	assert_float(cam.whistle_amount()).is_equal(0.0)


# --- Pocket shot (#704) ---

func test_the_pocket_shot_eases_in_lower_and_closer_and_back_out() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	cam.distance = MatchCamera.Distance.STANDARD
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(0.0, 0.0, -5.0)
	cam.setup(null, cam.arena, 1, focus)
	var normal := cam.desired_position()
	for i in roundi(1.0 / DT):
		cam.step_pocket(DT, true)
	assert_float(cam.pocket_amount()).is_equal(1.0)
	var pocket := cam.desired_position()
	assert_float(pocket.y).is_less(normal.y)
	assert_float(focus.global_position.z - pocket.z).is_less(focus.global_position.z - normal.z)
	for i in roundi(1.0 / DT):
		cam.step_pocket(DT, false)
	assert_float(cam.pocket_amount()).is_equal(0.0)
	assert_vector(cam.desired_position()).is_equal_approx(normal, Vector3.ONE * 0.001)


func test_pocket_tuning_rejects_bad_values() -> void:
	var t := (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	assert_array(Array(t.validate())).is_empty()
	t.pocket_strength = 1.5
	assert_array(Array(t.validate())).is_not_empty()
	t.pocket_strength = 1.0
	t.pocket_back_scale = 0.0
	assert_array(Array(t.validate())).is_not_empty()


# --- Low chase shot (#784) ---

func _chase_tuning() -> CameraTuning:
	return (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning


func _screen_height_of_carrier(cam: MatchCamera, foot: Vector3) -> float:
	return absf(cam.unproject_position(foot).y - cam.unproject_position(foot + Vector3(0.0, 1.8, 0.0)).y)


func test_the_chase_shot_sits_low_and_close_with_a_wider_lens() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = _chase_tuning()
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(0.0, 0.0, -5.0)
	cam.setup(null, cam.arena, 1, focus)
	var normal := cam.desired_position()
	var normal_fov := cam.desired_fov()
	for i in roundi(2.0 / DT):
		cam.step_run(DT, true, false)
	assert_float(cam.run_amount()).is_equal(1.0)
	var chase := cam.desired_position()
	assert_float(chase.y).is_equal_approx(cam.tuning.run_height_m, 0.001)
	assert_float(focus.global_position.z - chase.z).is_equal_approx(cam.tuning.run_back_m, 0.001)
	assert_float(cam.desired_fov()).is_greater(normal_fov)
	for i in roundi(2.0 / DT):
		cam.step_run(DT, false, false)
	assert_float(cam.run_amount()).is_equal(0.0)
	assert_vector(cam.desired_position()).is_equal_approx(normal, Vector3.ONE * 0.001)


func test_the_carrier_is_at_least_twice_as_tall_on_screen_as_the_old_follow() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = _chase_tuning()
	# The old follow framing (before #784 and Haymaker's low follow): 12 m back, 10 m up,
	# looking 6 m ahead.
	cam.tuning.follow_back_m = 12.0
	cam.tuning.follow_height_m = 10.0
	cam.tuning.look_ahead_m = 6.0
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(0.0, 0.0, -5.0)
	cam.setup(null, cam.arena, 1, focus)
	cam.snap_to_target()
	var before := _screen_height_of_carrier(cam, focus.global_position)
	cam.tuning = _chase_tuning()
	for i in roundi(2.0 / DT):
		cam.step_run(DT, true, false)
	cam.fov = cam.desired_fov()
	cam.global_position = cam.desired_position()
	cam._aim_at(cam.desired_look_target())
	var after := _screen_height_of_carrier(cam, focus.global_position)
	assert_float(after).is_greater_equal(before * 2.0)


func test_the_chase_shot_stays_above_the_minimum_height_and_inside_the_walls() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = _chase_tuning()
	cam.tuning.run_height_m = 0.5
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(cam.arena.total_width_m(), 0.0, cam.arena.total_length_m())
	cam.setup(null, cam.arena, 1, focus)
	for i in roundi(2.0 / DT):
		cam.step_run(DT, true, false)
	var pos := cam.desired_position()
	assert_float(pos.y).is_greater_equal(cam.tuning.min_height_m)
	assert_float(absf(pos.x)).is_less_equal(cam.arena.total_width_m() / 2.0)
	assert_float(absf(pos.z)).is_less_equal(cam.arena.total_length_m() / 2.0)


func test_a_pass_in_the_air_keeps_the_wide_flight_frame_while_the_chase_is_in() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = _chase_tuning()
	var ball := _add(BALL_SCENE.instantiate()) as Ball
	ball.global_position = Vector3(0.0, 3.0, 4.0)
	cam.setup(ball, cam.arena, 1, null)
	ball.state = Ball.State.IN_FLIGHT
	var before := cam.desired_position()
	for i in roundi(2.0 / DT):
		cam.step_run(DT, true, false)
	assert_vector(cam.desired_position()).is_equal_approx(before, Vector3.ONE * 0.001)


func test_the_turbo_kick_widens_the_lens_and_eases_back_out() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = _chase_tuning()
	var focus := _add(Node3D.new()) as Node3D
	cam.setup(null, cam.arena, 1, focus)
	var base := cam.desired_fov()
	for i in roundi(1.0 / DT):
		cam.step_run(DT, false, true)
	assert_float(cam.turbo_kick_amount()).is_equal(1.0)
	assert_float(cam.desired_fov()).is_equal_approx(base + cam.tuning.turbo_fov_kick_deg, 0.001)
	for i in roundi(1.0 / DT):
		cam.step_run(DT, false, false)
	assert_float(cam.turbo_kick_amount()).is_equal(0.0)
	assert_float(cam.desired_fov()).is_equal_approx(base, 0.001)


func test_the_chase_shot_holds_through_the_whistle_and_run_strength_zero_turns_it_off() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = _chase_tuning()
	var focus := _add(Node3D.new()) as Node3D
	cam.setup(null, cam.arena, 1, focus)
	for i in roundi(1.0 / DT):
		cam.step_run(DT, true, false)
	cam.set_whistle_shot(focus, Vector3.ZERO)
	cam.step_run(DT * 30.0, false, false)
	assert_float(cam.run_amount()).is_equal(1.0)
	cam.tuning.run_strength = 0.0
	cam.step_run(DT, true, false)
	assert_float(cam.run_amount()).is_equal(0.0)


func test_chase_tuning_rejects_bad_values() -> void:
	var t := _chase_tuning()
	assert_array(Array(t.validate())).is_empty()
	t.run_back_m = 0.0
	assert_array(Array(t.validate())).is_not_empty()
	t = _chase_tuning()
	t.run_fov_deg = 150.0
	assert_array(Array(t.validate())).is_not_empty()
	t = _chase_tuning()
	t.turbo_fov_in_s = 0.0
	assert_array(Array(t.validate())).is_not_empty()


func test_the_follow_shot_itself_is_low_and_close() -> void:
	# Haymaker: the whole play, not only the run, is shot low behind the ball, so the
	# follow framing alone draws the carrier at least 1.5x the old 12 m / 10 m framing.
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = _chase_tuning()
	cam.tuning.follow_back_m = 12.0
	cam.tuning.follow_height_m = 10.0
	cam.tuning.look_ahead_m = 6.0
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(0.0, 0.0, -5.0)
	cam.setup(null, cam.arena, 1, focus)
	cam.snap_to_target()
	var old := _screen_height_of_carrier(cam, focus.global_position)
	cam.tuning = _chase_tuning()
	cam.snap_to_target()
	assert_float(_screen_height_of_carrier(cam, focus.global_position)).is_greater_equal(old * 1.5)
	assert_float(cam.tuning.follow_height_m).is_less_equal(5.0)


# --- Near body hide (Haymaker) ---

func _body_with_visual(pos: Vector3) -> Node3D:
	var body := _add(Node3D.new()) as Node3D
	var visual := Node3D.new()
	visual.name = "Visual"
	body.add_child(visual)
	body.global_position = pos
	return body


func test_near_hide_tuning_validates() -> void:
	var t := (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.body_hide_m).is_greater(0.0)
	t.body_hide_m = -1.0
	assert_int(t.validate().size()).is_equal(1)
	t.body_hide_m = 1.5
	t.body_hide_height_m = 0.0
	assert_int(t.validate().size()).is_equal(1)
	t.body_hide_m = 0.0
	assert_array(Array(t.validate())).is_empty()


func test_a_body_at_the_lens_hides_and_shows_again_past_the_hysteresis() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	cam.global_position = Vector3(0.0, 1.7, 0.0)
	var near := _body_with_visual(Vector3(0.5, 0.0, 0.3))
	var far := _body_with_visual(Vector3(0.0, 0.0, 6.0))
	cam.bodies_source = func() -> Array: return [near, far]
	cam.update_near_bodies()
	assert_bool(near.get_node("Visual").visible).is_false()
	assert_bool(far.get_node("Visual").visible).is_true()
	assert_array(cam.hidden_bodies()).contains_exactly([near])
	# Just past body_hide_m but inside the hysteresis: still hidden.
	near.global_position = Vector3(cam.tuning.body_hide_m + cam.tuning.body_hide_hysteresis_m * 0.5, 0.0, 0.0)
	cam.update_near_bodies()
	assert_bool(near.get_node("Visual").visible).is_false()
	near.global_position = Vector3(cam.tuning.body_hide_m + cam.tuning.body_hide_hysteresis_m + 0.2, 0.0, 0.0)
	cam.update_near_bodies()
	assert_bool(near.get_node("Visual").visible).is_true()
	assert_array(cam.hidden_bodies()).is_empty()


func test_a_high_lens_does_not_hide_a_body_below_it() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	cam.global_position = Vector3(0.0, 4.0, 0.0)
	var under := _body_with_visual(Vector3(0.2, 0.0, 0.2))
	cam.bodies_source = func() -> Array: return [under]
	cam.update_near_bodies()
	assert_bool(under.get_node("Visual").visible).is_true()


func test_turning_the_hide_off_shows_what_it_hid() -> void:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	cam.global_position = Vector3(0.0, 1.7, 0.0)
	var near := _body_with_visual(Vector3(0.3, 0.0, 0.0))
	cam.bodies_source = func() -> Array: return [near]
	cam.update_near_bodies()
	assert_bool(near.get_node("Visual").visible).is_false()
	cam.tuning.body_hide_m = 0.0
	cam.update_near_bodies()
	assert_bool(near.get_node("Visual").visible).is_true()


# --- Grab shot (Haymaker) ---

func _grab_camera(strength := 1.0) -> Array:
	var cam := _make_camera(ARENA_7V7)
	cam.tuning = (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	cam.tuning.grab_strength = strength
	cam.distance = MatchCamera.Distance.STANDARD
	var focus := _add(Node3D.new()) as Node3D
	focus.global_position = Vector3(1.0, 0.0, 4.0)
	cam.setup(null, cam.arena, 1, focus)
	return [cam, focus]


func test_grab_tuning_validates_and_rejects_bad_values() -> void:
	var t := (load(TUNING_PATH) as CameraTuning).duplicate() as CameraTuning
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.grab_strength).is_greater(0.0)
	t.grab_strength = 1.5
	assert_int(t.validate().size()).is_equal(1)
	t.grab_strength = 1.0
	t.grab_back_scale = 0.0
	assert_int(t.validate().size()).is_equal(1)
	t.grab_back_scale = -1.0
	assert_int(t.validate().size()).is_equal(2)
	t.grab_back_scale = 0.65
	t.grab_look_ahead_scale = -0.5
	assert_int(t.validate().size()).is_equal(1)
	t.grab_look_ahead_scale = 0.0
	assert_array(Array(t.validate())).is_empty()
	t.grab_strength = 0.0
	t.grab_back_scale = 0.0
	t.grab_height_scale = 0.0
	t.grab_in_s = 0.0
	t.grab_out_s = 0.0
	assert_array(Array(t.validate())).is_empty()


func test_the_grab_shot_pushes_in_low_on_the_scrum_and_eases_back_out() -> void:
	var made := _grab_camera()
	var cam := made[0] as MatchCamera
	var focus := made[1] as Node3D
	var normal := cam.desired_position()
	var normal_look := cam.desired_look_target()
	for i in roundi((cam.tuning.grab_in_s * 0.5) / DT):
		cam.step_grab(DT, true)
	assert_float(cam.grab_amount()).is_equal_approx(0.5, 0.08)
	for i in roundi((cam.tuning.grab_in_s + 0.1) / DT):
		cam.step_grab(DT, true)
	assert_float(cam.grab_amount()).is_equal(1.0)
	var grab := cam.desired_position()
	var grab_look := cam.desired_look_target()
	assert_float(grab.y).is_less(normal.y)
	assert_float(focus.global_position.z - grab.z).is_less(focus.global_position.z - normal.z)
	# The aim pulls back from downfield onto the scrum.
	assert_float(grab_look.z - focus.global_position.z).is_less(normal_look.z - focus.global_position.z)
	for i in roundi((cam.tuning.grab_out_s + 0.1) / DT):
		cam.step_grab(DT, false)
	assert_float(cam.grab_amount()).is_equal(0.0)
	assert_vector(cam.desired_position()).is_equal_approx(normal, Vector3(0.01, 0.01, 0.01))


func test_grab_strength_zero_and_the_play_call_cut_leave_the_normal_shot() -> void:
	var made := _grab_camera(0.0)
	var cam := made[0] as MatchCamera
	var before := cam.desired_position()
	for i in 60:
		cam.step_grab(DT, true)
	assert_float(cam.grab_amount()).is_equal(0.0)
	assert_vector(cam.desired_position()).is_equal_approx(before, Vector3(0.01, 0.01, 0.01))
	cam.tuning.grab_strength = 1.0
	for i in 60:
		cam.step_grab(DT, true)
	assert_float(cam.grab_amount()).is_equal(1.0)
	cam.snap_to_target()
	assert_float(cam.grab_amount()).is_equal(0.0)


func test_a_tackle_with_no_grab_keeps_the_grab_shot_out() -> void:
	var made := _grab_camera()
	var cam := made[0] as MatchCamera
	var tackle := _add(Tackle.new()) as Tackle
	cam.tackle = tackle
	cam.snap_to_target()
	for i in 30:
		cam.step_camera(DT)
	assert_float(cam.grab_amount()).is_equal(0.0)


func test_exiting_tree_disconnects_events_setting_changed() -> void:
	var cam := _make_camera()
	var on_changed := Callable(cam, &"_on_setting_changed")
	assert_bool(Events.setting_changed.is_connected(on_changed)).is_true()
	remove_child(cam)
	assert_bool(Events.setting_changed.is_connected(on_changed)).is_false()
	cam.free()
