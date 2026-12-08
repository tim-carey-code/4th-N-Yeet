# Tests for the defense biting on a pump fake (#113).
extends GdUnitTestSuite

const ARENA_7V7 := "res://data/arenas/capsule_7v7.tres"
const DEFENSE_TUNING := "res://data/difficulty/defense_ai_default.tres"
const STEP := 1.0 / 30.0


func _tuning() -> DefenseAITuning:
	return (load(DEFENSE_TUNING) as DefenseAITuning).duplicate()


func _man(pos: Vector2) -> ManCoverageAI:
	var d := ManCoverageAI.new()
	d.role = &"D"
	d.target_role = &"WR"
	d.position_yd = pos
	d.speed_yd_s = 8.5
	d.state = PlayerBrain.State.ASSIGNMENT
	return d


func _ctx(wr: Vector2) -> DefenseContext:
	var ctx := DefenseContext.new()
	ctx.los_yd = 25.0
	ctx.step_s = STEP
	ctx.qb_role = &"QB"
	ctx.offense_positions[&"WR"] = wr
	ctx.offense_velocities[&"WR"] = Vector2.ZERO
	ctx.eligible_roles.append(&"WR")
	return ctx


func test_default_tuning_has_valid_bite_values() -> void:
	var t := _tuning()
	assert_array(Array(t.validate())).is_empty()
	assert_float(t.pump_fake_bite_chance).is_between(0.0, 1.0)
	assert_float(t.pump_fake_bite_s).is_greater(0.0)
	t.pump_fake_bite_chance = 1.5
	assert_array(Array(t.validate())).is_not_empty()


func test_bite_follows_the_roll_the_radius_and_blitzers_never_bite() -> void:
	var t := _tuning()
	var d := _man(Vector2(0, 40))
	assert_bool(d.try_bite(Vector2(0, 42), t.pump_fake_bite_chance - 0.01, t)).is_true()
	assert_float(d.bite_s).is_equal_approx(t.pump_fake_bite_s, 0.0001)
	var d2 := _man(Vector2(0, 40))
	assert_bool(d2.try_bite(Vector2(0, 42), t.pump_fake_bite_chance + 0.01, t)).is_false()
	var far := _man(Vector2(0, 40))
	assert_bool(far.try_bite(Vector2(0, 40 + t.pump_fake_bite_radius_yd + 1.0), 0.0, t)).is_false()
	var blitz := BlitzAI.new()
	blitz.position_yd = Vector2(0, 40)
	assert_bool(blitz.try_bite(Vector2(0, 42), 0.0, t)).is_false()


func test_a_biting_defender_breaks_to_the_spot_then_recovers() -> void:
	var t := _tuning()
	t.reaction_delay_s = 0.0
	var ctx := _ctx(Vector2(10, 40))
	var d := _man(Vector2(10, 41))
	var spot := Vector2(6, 38)
	d.try_bite(spot, 0.0, t)
	d.step_defender(STEP, ctx, t)
	assert_int(d.state).is_equal(PlayerBrain.State.REACT_TO_BALL)
	assert_vector(d.aim_yd).is_equal(spot)
	# After the bite he is back on his man.
	for i in int(t.pump_fake_bite_s / STEP) + 2:
		d.step_defender(STEP, ctx, t)
	assert_float(d.bite_s).is_equal(0.0)
	d.step_defender(STEP, ctx, t)
	assert_int(d.state).is_equal(PlayerBrain.State.ASSIGNMENT)


func test_coordinator_rolls_on_a_seeded_rng() -> void:
	var counts: Array[int] = []
	for run in 2:
		var coord := DefenseCoordinator.new()
		assert_bool(coord.setup(load("res://data/plays/defense/cover_3.tres"), load(ARENA_7V7), _tuning(), 25.0, 1, 0.0, 7)).is_true()
		coord.snap()
		var near := coord.brains[0].position_yd
		counts.append(coord.pump_fake(near))
	assert_int(counts[0]).is_equal(counts[1])
	# Before the snap nobody bites.
	var idle := DefenseCoordinator.new()
	idle.setup(load("res://data/plays/defense/cover_3.tres"), load(ARENA_7V7), _tuning(), 25.0)
	assert_int(idle.pump_fake(Vector2.ZERO)).is_equal(0)
	# Chance 1 and a huge radius: everyone but blitzers bites.
	var t := _tuning()
	t.pump_fake_bite_chance = 1.0
	t.pump_fake_bite_radius_yd = 500.0
	var all := DefenseCoordinator.new()
	all.setup(load("res://data/plays/defense/cover_3.tres"), load(ARENA_7V7), t, 25.0)
	all.snap()
	var biters := all.brains.filter(func(b: DefenderAI) -> bool: return not (b is BlitzAI)).size()
	assert_int(all.pump_fake(Vector2.ZERO)).is_equal(biters)
