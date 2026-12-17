# Yeet mode look polish (issue #813): ribbon trails, hot ghosts, cut and stop sparks,
# embers, glow pool, rim heat, and the Steam Deck caps in yeet_fx_tuning.tres.
class_name YeetFxTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FRAME := 1.0 / 60.0

var _fx: YeetFxTuning = preload("res://data/players/yeet_fx_tuning.tres")
var _tuning: PlayerVisualTuning = preload("res://data/players/player_visual_tuning.tres")


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = true
	body.yeet_active = true
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _run(visual: PlayerVisual, body: PlayerController, velocity: Vector3, frames: int) -> void:
	body.movement.velocity = velocity
	for i in frames:
		body.global_position += velocity * FRAME
		visual._physics_process(FRAME)


func test_shipped_tuning_is_valid_and_stays_inside_the_deck_budget() -> void:
	assert_array(Array(_fx.validate())).is_empty()
	# Caps per trailing player, noted in the .tres for Steam Deck.
	assert_int(_fx.max_particles()).is_less_equal(128)
	assert_int(_fx.ribbon_count() * _fx.ribbon_max_points).is_less_equal(160)
	assert_int(_tuning.yeet_trail_max_ghosts).is_less_equal(8)


func test_validate_catches_bad_values() -> void:
	var bad := _fx.duplicate() as YeetFxTuning
	bad.ribbon_max_points = 1
	bad.ribbon_lifetime_s = 0.0
	bad.ghost_fill = 2.0
	bad.spark_count = -1
	assert_int(bad.validate().size()).is_greater_equal(4)
	var spent := _fx.duplicate() as YeetFxTuning
	spent.glow_spent_share = 1.5
	assert_bool(" ".join(spent.validate()).contains("glow_spent_share")).is_true()


func test_a_running_yeet_player_drags_ribbons_off_feet_and_hands() -> void:
	var body := _player()
	var visual := _visual(body)
	_run(visual, body, Vector3(0.0, 0.0, 8.0), 20)
	var ribbon := visual.yeet_trail.ribbon
	assert_object(ribbon).is_not_null()
	# One strip per bone that exists on the skeleton (no ball held here).
	assert_int(ribbon.surface_count()).is_equal(_fx.ribbon_bones.size())
	assert_int(ribbon.point_count()).is_greater(_fx.ribbon_bones.size() * 2)
	assert_int(ribbon.point_count()).is_less_equal(_fx.ribbon_count() * _fx.ribbon_max_points)


func test_ribbon_points_expire_and_cap() -> void:
	var ribbon := auto_free(YeetRibbon.new()) as YeetRibbon
	add_child(ribbon)
	var widths := PackedFloat32Array([1.0])
	for i in _fx.ribbon_max_points * 3:
		ribbon.step(0.001, [Vector3(0.0, 1.0, float(i))], widths, _fx, null)
	assert_int(ribbon.point_count()).is_equal(_fx.ribbon_max_points)
	assert_int(ribbon.surface_count()).is_equal(1)
	# No new points (anchor gone): the ribbon fades away within its lifetime.
	ribbon.step(_fx.ribbon_lifetime_s + 0.01, [null], widths, _fx, null)
	assert_int(ribbon.point_count()).is_equal(0)
	assert_int(ribbon.surface_count()).is_equal(0)


func test_ribbons_clear_on_whistle_and_when_yeet_mode_ends() -> void:
	var events_script := preload("res://scripts/autoload/events.gd")
	var bus: Node = events_script.new()
	var body := _player()
	body.events = bus
	var visual := _visual(body)
	_run(visual, body, Vector3(0.0, 0.0, 8.0), 10)
	assert_int(visual.yeet_trail.ribbon.point_count()).is_greater(0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(visual.yeet_trail.ribbon.point_count()).is_equal(0)
	_run(visual, body, Vector3(0.0, 0.0, 8.0), 10)
	body.yeet_active = false
	visual._physics_process(FRAME)
	assert_int(visual.yeet_trail.ribbon.point_count()).is_equal(0)
	assert_bool(visual.yeet_trail.ground_fx.is_glow_visible()).is_false()
	visual.yeet_trail._disconnect_bus()
	bus.free()


func test_a_hard_cut_and_a_hard_stop_throw_sparks_but_a_straight_run_does_not() -> void:
	var body := _player()
	var visual := _visual(body)
	var fx := visual.yeet_trail.ground_fx
	_run(visual, body, Vector3(0.0, 0.0, 8.0), 20)
	assert_int(fx.burst_count).is_equal(0)
	# Hard 90 degree cut in one frame.
	_run(visual, body, Vector3(8.0, 0.0, 0.0), 1)
	assert_int(fx.burst_count).is_equal(1)
	# Cooldown, then a hard stop.
	_run(visual, body, Vector3(8.0, 0.0, 0.0), ceili(_fx.burst_cooldown_s / FRAME) + 2)
	_run(visual, body, Vector3(0.5, 0.0, 0.0), 1)
	assert_int(fx.burst_count).is_equal(2)
	assert_int(fx.particle_capacity()).is_equal(_fx.max_particles())


func test_glow_pool_shows_under_a_trailing_player_only() -> void:
	var body := _player()
	var visual := _visual(body)
	_run(visual, body, Vector3(0.0, 0.0, 8.0), 3)
	assert_bool(visual.yeet_trail.ground_fx.is_glow_visible()).is_true()
	# A CPU teammate without the ball glows but has no pool, ribbons or sparks.
	body.human_controlled = false
	body.carrier_moves_need_ball = true
	visual._physics_process(FRAME)
	assert_bool(visual.yeet_trail.ground_fx.is_glow_visible()).is_false()
	assert_bool(visual.yeet_trail.is_glowing()).is_true()


func test_ghosts_are_hot_additive_copies_that_swell_as_they_fade() -> void:
	var body := _player()
	var visual := _visual(body)
	_run(visual, body, Vector3(0.0, 0.0, 8.0), ceili(_tuning.yeet_trail_interval_s / FRAME) + 2)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	var entry: Dictionary = visual.yeet_trail._ghosts[0]
	var mat := entry["material"] as ShaderMaterial
	assert_object(mat.shader).is_same(YeetTrail.GHOST_SHADER)
	var ghost := (entry["meshes"] as Array)[0] as MeshInstance3D
	var base: Transform3D = (entry["bases"] as Array)[0]
	body.movement.velocity = Vector3.ZERO
	visual._physics_process(_tuning.yeet_trail_lifetime_s * 0.5)
	if visual.yeet_trail_ghost_count() > 0 and is_instance_valid(ghost):
		assert_float(ghost.global_transform.basis.get_scale().x).is_greater(base.basis.get_scale().x)


func test_rim_glow_gets_the_heat_settings() -> void:
	var body := _player()
	body.human_controlled = false
	var visual := _visual(body)
	visual._physics_process(FRAME)
	var mat := visual.yeet_trail._glow_material
	assert_object(mat).is_not_null()
	assert_float(float(mat.get_shader_parameter(&"band_share"))).is_equal_approx(_fx.glow_band_share, 0.001)
	assert_float(float(mat.get_shader_parameter(&"strength"))).is_equal_approx(_tuning.yeet_glow_strength, 0.001)
