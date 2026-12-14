# Pure tests for the directional fumble launch (issue #680): no physics frames.
# The launch is one static function on Tackle taking positions, velocities, the
# closing speed, the strip flag, the tuning and the scatter RNG, so every case
# in the plan's Tests section runs without a scene.
extends GdUnitTestSuite

const TUNING_PATH := "res://data/rules/tackle_tuning.tres"


func _tuning() -> TackleTuning:
	return (load(TUNING_PATH) as TackleTuning).duplicate() as TackleTuning


func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func _launch(t: TackleTuning, scatter_rng: RandomNumberGenerator,
		carrier_pos := Vector3.ZERO, tackler_pos := Vector3(-2.0, 0.0, 0.0),
		carrier_vel := Vector3.ZERO, tackler_vel := Vector3(6.0, 0.0, 0.0),
		carrier_facing := Vector3.BACK, closing := 6.0, is_strip := false) -> Vector3:
	return Tackle.fumble_launch_velocity(carrier_pos, tackler_pos, carrier_vel,
			tackler_vel, carrier_facing, closing, is_strip, t, scatter_rng)


## A stopped carrier hit from -x by a tackler running +x: flat velocity along
## +x, at least the base push long, popping at fumble_pop_mps.
func test_a_stopped_carrier_squirts_along_the_hit_line() -> void:
	var t := _tuning()
	t.fumble_scatter_deg = 0.0
	t.fumble_speed_jitter = 0.0
	var v := _launch(t, _rng(1))
	var flat := Vector2(v.x, v.z)
	assert_float(v.x).is_greater(0.0)
	assert_vector(Vector3(v.x, 0.0, v.z)).is_equal_approx(Vector3(flat.length(), 0.0, 0.0),
			Vector3.ONE * 0.001)
	assert_float(flat.length()).is_greater_equal(t.fumble_hit_base_mps)
	assert_float(v.y).is_equal_approx(t.fumble_pop_mps, 0.0001)
	# The plan's worked example: 2.0 base + 0.15 * 6 closing = 2.9 m/s.
	assert_float(flat.length()).is_equal_approx(2.9, 0.001)


## With the shipped scatter, 200 seeded launches all stay within
## fumble_scatter_deg of the hit line and inside the jitter band.
func test_the_scatter_stays_in_its_cone_and_jitter_band() -> void:
	var t := _tuning()
	var rng := _rng(2026)
	var nominal := 2.9  # the stopped-carrier speed above
	for i in 200:
		var v := _launch(t, rng)
		var flat := Vector2(v.x, v.z)
		var off_deg := absf(rad_to_deg(Vector2.RIGHT.angle_to(flat)))
		assert_float(off_deg).is_less_equal(t.fumble_scatter_deg + 0.001)
		assert_float(flat.length()).is_between(nominal * (1.0 - t.fumble_speed_jitter) - 0.001,
				nominal * (1.0 + t.fumble_speed_jitter) + 0.001)
		assert_float(v.y).is_equal_approx(t.fumble_pop_mps, 0.0001)


func test_a_hit_from_behind_adds_to_the_carriers_run() -> void:
	var t := _tuning()
	t.fumble_scatter_deg = 0.0
	t.fumble_speed_jitter = 0.0
	# Carrier 7 m/s +x, tackler 8 m/s behind him: closing 1, push 2.15.
	var v := _launch(t, _rng(1), Vector3.ZERO, Vector3(-2.0, 0.0, 0.0),
			Vector3(7.0, 0.0, 0.0), Vector3(8.0, 0.0, 0.0), Vector3.BACK, 1.0)
	assert_float(v.x).is_equal_approx(0.3 * 7.0 + 2.15, 0.001)
	assert_float(v.x).is_greater(0.3 * 7.0)


func test_a_head_on_hit_sends_the_ball_back_toward_the_carriers_own_side() -> void:
	var t := _tuning()
	t.fumble_scatter_deg = 0.0
	t.fumble_speed_jitter = 0.0
	# Carrier 7 m/s +x, tackler ahead of him running -7: closing 14, push 4.1.
	var v := _launch(t, _rng(1), Vector3.ZERO, Vector3(2.0, 0.0, 0.0),
			Vector3(7.0, 0.0, 0.0), Vector3(-7.0, 0.0, 0.0), Vector3.BACK, 14.0)
	assert_float(v.x).is_equal_approx(0.3 * 7.0 - 4.1, 0.001)
	assert_float(v.x).is_less(0.0)


func test_a_side_hit_lands_between_the_run_and_the_hit_line() -> void:
	var t := _tuning()
	t.fumble_scatter_deg = 0.0
	t.fumble_speed_jitter = 0.0
	# Carrier runs +z, tackler comes across from -z running +x: the ball squirts
	# diagonally, off the run toward the hit side, but never reversed.
	var v := _launch(t, _rng(1), Vector3.ZERO, Vector3(0.0, 0.0, -2.0),
			Vector3(0.0, 0.0, 7.0), Vector3(7.0, 0.0, 0.0), Vector3.BACK, 9.9)
	var flat := Vector2(v.x, v.z)
	var run := Vector2.DOWN  # +z in Godot's xz plane
	var off_run_deg := absf(rad_to_deg(run.angle_to(flat)))
	assert_float(flat.length()).is_greater(0.0)
	assert_float(off_run_deg).is_greater(0.0)
	assert_float(off_run_deg).is_less(45.0)
	assert_float(v.x).is_greater(0.0)  # toward the hit side, not the far side


func test_an_overlapping_tackler_falls_back_to_the_tacklers_run() -> void:
	var t := _tuning()
	var d := Tackle.fumble_hit_direction(Vector3.ZERO, Vector3(0.01, 0.0, 0.0),
			Vector3(6.0, 0.0, 0.0), Vector3(0.0, 0.0, 9.0), Vector3.BACK, t)
	assert_vector(d).is_equal(Vector3(1.0, 0.0, 0.0))


func test_a_stopped_tackler_falls_back_to_the_carriers_run_then_facing() -> void:
	var t := _tuning()
	var d := Tackle.fumble_hit_direction(Vector3.ZERO, Vector3(0.01, 0.0, 0.0),
			Vector3.ZERO, Vector3(0.0, 0.0, 9.0), Vector3.BACK, t)
	assert_vector(d).is_equal(Vector3(0.0, 0.0, 1.0))
	d = Tackle.fumble_hit_direction(Vector3.ZERO, Vector3(0.01, 0.0, 0.0),
			Vector3.ZERO, Vector3.ZERO, Vector3(-1.0, 0.0, 0.0), t)
	assert_vector(d).is_equal(Vector3(-1.0, 0.0, 0.0))


func test_the_fallbacks_respect_the_velocity_blend() -> void:
	# A blend of 0 keeps the pure contact line; 1 is the tackler's run.
	var t := _tuning()
	t.fumble_hit_velocity_blend = 0.0
	var straight := Tackle.fumble_hit_direction(Vector3.ZERO, Vector3(-2.0, 0.0, 0.0),
			Vector3(0.0, 0.0, 6.0), Vector3.ZERO, Vector3.BACK, t)
	assert_vector(straight).is_equal(Vector3(1.0, 0.0, 0.0))
	t.fumble_hit_velocity_blend = 1.0
	var turned := Tackle.fumble_hit_direction(Vector3.ZERO, Vector3(-2.0, 0.0, 0.0),
			Vector3(0.0, 0.0, 6.0), Vector3.ZERO, Vector3.BACK, t)
	assert_vector(turned).is_equal(Vector3(0.0, 0.0, 1.0))


func test_the_push_and_flat_caps_hold_at_20_closing() -> void:
	var t := _tuning()
	t.fumble_scatter_deg = 0.0
	t.fumble_speed_jitter = 0.0
	# Push alone is capped: a stopped carrier hit at 20 m/s closing.
	var pushed := _launch(t, _rng(1), Vector3.ZERO, Vector3(-2.0, 0.0, 0.0),
			Vector3.ZERO, Vector3(20.0, 0.0, 0.0), Vector3.BACK, 20.0)
	assert_float(Vector2(pushed.x, pushed.z).length()).is_equal_approx(t.fumble_hit_max_mps, 0.001)
	# Total flat speed is capped: a 9 m/s carrier hit from behind.
	var total := _launch(t, _rng(1), Vector3.ZERO, Vector3(-2.0, 0.0, 0.0),
			Vector3(9.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0), Vector3.BACK, 20.0)
	assert_float(Vector2(total.x, total.z).length()).is_equal_approx(t.fumble_max_flat_mps, 0.001)


func test_a_strip_pushes_half_as_hard_as_a_tackle() -> void:
	var t := _tuning()
	t.fumble_scatter_deg = 0.0
	t.fumble_speed_jitter = 0.0
	var tackle_v := _launch(t, _rng(1))
	var strip_v := _launch(t, _rng(1), Vector3.ZERO, Vector3(-2.0, 0.0, 0.0),
			Vector3.ZERO, Vector3(6.0, 0.0, 0.0), Vector3.BACK, 6.0, true)
	assert_float(Vector2(strip_v.x, strip_v.z).length()).is_equal_approx(
			Vector2(tackle_v.x, tackle_v.z).length() * t.fumble_strip_push_scale, 0.001)


func test_the_same_seed_gives_byte_identical_vectors() -> void:
	var t := _tuning()
	var a := _launch(t, _rng(42))
	var b := _launch(_tuning(), _rng(42))
	assert_vector(a).is_equal(b)


func test_fumble_directional_off_gives_exactly_todays_vector() -> void:
	var t := _tuning()
	t.fumble_directional = false
	var rng := _rng(1)
	var state_before := rng.state
	var v := _launch(t, rng, Vector3.ZERO, Vector3(-2.0, 0.0, 0.0),
			Vector3(7.0, 0.0, 3.0), Vector3(6.0, 0.0, 0.0))
	assert_vector(v).is_equal_approx(Vector3(7.0 * t.fumble_carry_share, t.fumble_pop_mps,
			3.0 * t.fumble_carry_share), Vector3.ONE * 0.0001)
	assert_int(rng.state).is_equal(state_before)  # legacy draws no scatter


func test_shipped_tuning_is_valid() -> void:
	assert_array(Array(_tuning().validate())).is_empty()
