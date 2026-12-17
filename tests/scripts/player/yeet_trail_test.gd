# Checks for Yeet Mode posed afterimage trail (issue #505).
class_name YeetTrailTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FRAME := 1.0 / 60.0

var _tuning: PlayerVisualTuning = preload("res://data/players/player_visual_tuning.tres")


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = true
	body.yeet_active = true
	add_child(body)
	return body


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node("Visual") as PlayerVisual


func _step_until_spawn(visual: PlayerVisual, body: PlayerController, speed := 7.0) -> void:
	body.movement.velocity = Vector3(0.0, 0.0, speed)
	var before := visual.yeet_trail_ghost_count()
	var max_steps := ceili((_tuning.yeet_trail_interval_s + FRAME * 2.0) / FRAME) + 2
	for i in max_steps:
		body.global_position += Vector3(0.0, 0.0, speed * FRAME)
		visual._physics_process(FRAME)
		if visual.yeet_trail_ghost_count() > before:
			return


func test_real_player_spawns_baked_posed_meshes_not_capsule() -> void:
	var body := _player()
	var visual := _visual(body)
	var body_mesh := visual.find_child("BodyMesh", true, false) as MeshInstance3D
	assert_object(body_mesh).is_not_null()

	# Add a static attached mesh (no skin) and a hidden mesh to verify filtering.
	var static_gear := MeshInstance3D.new()
	static_gear.name = "StaticGear"
	var box := BoxMesh.new()
	static_gear.mesh = box
	static_gear.position = Vector3(0.15, 1.2, 0.05)
	visual.add_child(static_gear)

	var hidden_mesh := MeshInstance3D.new()
	hidden_mesh.name = "HiddenMesh"
	hidden_mesh.mesh = BoxMesh.new()
	hidden_mesh.visible = false
	visual.add_child(hidden_mesh)

	body.rotation.y = 0.45
	_step_until_spawn(visual, body)

	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	var entry: Dictionary = visual.yeet_trail._ghosts[0]
	var meshes: Array = entry["meshes"]
	var shared_mat := entry["material"] as ShaderMaterial
	assert_object(shared_mat).is_not_null()
	assert_int(meshes.size()).is_greater_equal(2)

	var found_baked_body := false
	var found_static_gear := false
	for item in meshes:
		var ghost := item as MeshInstance3D
		assert_object(ghost).is_not_null()
		assert_bool(ghost.top_level).is_true()
		assert_int(ghost.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert_object(ghost.material_override).is_same(shared_mat)
		assert_bool(ghost.mesh is CapsuleMesh).is_false()
		if ghost.mesh == box:
			found_static_gear = true
			assert_bool(ghost.global_transform.is_equal_approx(static_gear.global_transform)).is_true()
		else:
			found_baked_body = true
			assert_bool(ghost.mesh is ArrayMesh).is_true()
			var sr := body_mesh.get_skin_reference()
			if sr != null and sr.get_skeleton().is_valid():
				assert_object(ghost.mesh).is_not_same(body_mesh.mesh)

	assert_bool(found_baked_body).is_true()
	assert_bool(found_static_gear).is_true()
	# HiddenMesh should not have been included.
	var visible_source_count := 0
	for mi in visual.yeet_trail._collect_source_meshes(body):
		if mi == hidden_mesh:
			visible_source_count += 1
	assert_int(visible_source_count).is_equal(0)


func test_real_player_ghost_matches_model_pose_transform_and_stays_in_world_space() -> void:
	var body := _player()
	var visual := _visual(body)
	var body_mesh := visual.find_child("BodyMesh", true, false) as MeshInstance3D

	# Trigger a lean/run pose and spawn one ghost.
	_step_until_spawn(visual, body)

	assert_int(visual.yeet_trail_ghost_count()).is_equal(1)
	var spawn_xform := body_mesh.global_transform
	var ghost_meshes: Array = visual.yeet_trail._ghosts[0]["meshes"]
	var ghost_body := ghost_meshes[0] as MeshInstance3D
	assert_bool(ghost_body.global_transform.is_equal_approx(spawn_xform)).is_true()

	# Move the player further forward: the ghost stays behind at its spawn transform.
	body.global_position += Vector3(0.0, 0.0, 3.0)
	assert_bool(ghost_body.global_transform.is_equal_approx(spawn_xform)).is_true()


func test_fades_out_caps_at_max_ghosts_and_clears_on_phases_and_exit_tree() -> void:
	var events_script := preload("res://scripts/autoload/events.gd")
	var bus: Node = events_script.new()
	var body := _player()
	body.events = bus
	var visual := _visual(body)
	body.movement.velocity = Vector3(0.0, 0.0, 7.0)

	# Spawn more than yeet_trail_max_ghosts snapshots.
	var total_steps := ceili((_tuning.yeet_trail_interval_s * (_tuning.yeet_trail_max_ghosts + 3)) / FRAME)
	for i in total_steps:
		body.global_position += Vector3(0.0, 0.0, 7.0 * FRAME)
		visual._physics_process(FRAME)
		assert_int(visual.yeet_trail_ghost_count()).is_less_equal(_tuning.yeet_trail_max_ghosts)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(_tuning.yeet_trail_max_ghosts)

	# Fade partway through lifetime: the ghost cools (its age climbs) (#813).
	body.movement.velocity = Vector3.ZERO
	visual._physics_process(_tuning.yeet_trail_lifetime_s * 0.5)
	if visual.yeet_trail_ghost_count() > 0:
		var mat := visual.yeet_trail._ghosts[0]["material"] as ShaderMaterial
		assert_float(float(mat.get_shader_parameter(&"age"))).is_greater(0.0)

	# Fade past lifetime: all ghosts freed.
	visual._physics_process(_tuning.yeet_trail_lifetime_s + 0.05)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)
	assert_int(visual.yeet_trail.ghost_node_count()).is_equal(0)

	# WHISTLE clears ghosts.
	_step_until_spawn(visual, body)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)
	assert_int(visual.yeet_trail.ghost_node_count()).is_equal(0)

	# PRE_SNAP clears ghosts.
	_step_until_spawn(visual, body)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.WHISTLE, false)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)
	assert_int(visual.yeet_trail.ghost_node_count()).is_equal(0)

	# Exiting tree clears ghosts cleanly.
	_step_until_spawn(visual, body)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	remove_child(body)
	assert_int(visual.yeet_trail_ghost_count()).is_equal(0)
	assert_int(visual.yeet_trail.ghost_node_count()).is_equal(0)

	visual.yeet_trail._disconnect_bus()
	bus.free()


func test_bare_controller_without_character_meshes_falls_back_to_capsule() -> void:
	var controller := auto_free(PlayerController.new()) as PlayerController
	controller.human_controlled = true
	controller.yeet_active = true
	add_child(controller)
	controller.global_position = Vector3(2.0, 0.0, 4.0)
	controller.movement.velocity = Vector3(0.0, 0.0, 7.0)

	var trail := auto_free(YeetTrail.new()) as YeetTrail
	add_child(trail)

	var steps := ceili((_tuning.yeet_trail_interval_s + FRAME) / FRAME)
	for i in steps:
		trail.step(FRAME, controller, _tuning)

	assert_int(trail.ghost_count()).is_equal(1)
	var meshes: Array = trail._ghosts[0]["meshes"]
	assert_int(meshes.size()).is_equal(1)
	var ghost := meshes[0] as MeshInstance3D
	assert_bool(ghost.mesh is CapsuleMesh).is_true()
	assert_bool(ghost.top_level).is_true()
	assert_float(ghost.global_position.y).is_equal_approx(YeetTrail.GHOST_CENTER_Y_M, 0.001)

	trail.clear()
	assert_int(trail.ghost_count()).is_equal(0)


# --- Yeet mode glow and carrier trail (#789) ---

func test_a_yeet_mode_player_glows_and_the_glow_comes_off_when_it_ends() -> void:
	assert_float(_tuning.yeet_glow_strength).is_greater(0.0)
	var body := _player()
	body.human_controlled = false
	var visual := _visual(body)
	visual._physics_process(FRAME)
	assert_bool(visual.yeet_trail.is_glowing()).is_true()
	var glowing := 0
	for mi: MeshInstance3D in visual.yeet_trail._glowing:
		if mi.material_overlay != null:
			glowing += 1
	assert_int(glowing).is_greater(0)
	body.yeet_active = false
	visual._physics_process(FRAME)
	assert_bool(visual.yeet_trail.is_glowing()).is_false()


func test_a_cpu_ball_carrier_leaves_a_trail_but_a_cpu_without_the_ball_does_not() -> void:
	assert_bool(_tuning.yeet_trail_carrier).is_true()
	var controller := auto_free(PlayerController.new()) as PlayerController
	controller.human_controlled = false
	controller.yeet_active = true
	add_child(controller)
	controller.movement.velocity = Vector3(0.0, 0.0, 7.0)
	var trail := auto_free(YeetTrail.new()) as YeetTrail
	add_child(trail)
	var steps := ceili((_tuning.yeet_trail_interval_s + FRAME) / FRAME)
	# A bare controller counts as the carrier when its moves do not need a ball.
	controller.carrier_moves_need_ball = false
	for i in steps:
		trail.step(FRAME, controller, _tuning)
	assert_int(trail.ghost_count()).is_equal(1)
	var cool: Color = (trail._ghosts[0]["material"] as ShaderMaterial).get_shader_parameter(&"cool_color")
	assert_float(cool.r).is_equal_approx(_tuning.yeet_trail_color.r, 0.001)
	trail.clear()
	controller.carrier_moves_need_ball = true
	for i in steps:
		trail.step(FRAME, controller, _tuning)
	assert_int(trail.ghost_count()).is_equal(0)


# --- Yeet shrug spent (decision 0023) ---

func test_the_glow_dims_once_the_plays_yeet_shrug_is_spent() -> void:
	var fx: YeetFxTuning = load("res://data/players/yeet_fx_tuning.tres")
	assert_float(fx.glow_spent_share).is_less(1.0)
	var tackle := auto_free(Tackle.new()) as Tackle
	tackle.tuning = (tackle.tuning as TackleTuning).duplicate()
	tackle.tuning.yeet_break_every_one_on_one = true
	tackle.tuning.yeet_breaks_per_play = 1
	add_child(tackle)
	var body := _player()
	body.human_controlled = false
	body.tackle = tackle
	var visual := _visual(body)
	visual._physics_process(FRAME)
	var mat := visual.yeet_trail._glow_material
	assert_bool(visual.yeet_trail.is_spent()).is_false()
	assert_float(float(mat.get_shader_parameter(&"strength"))).is_equal_approx(_tuning.yeet_glow_strength, 0.0001)
	tackle._yeet_breaks_this_play = 1
	assert_bool(tackle.yeet_shrug_spent()).is_true()
	visual._physics_process(FRAME)
	assert_bool(visual.yeet_trail.is_spent()).is_true()
	assert_float(float(mat.get_shader_parameter(&"strength"))).is_equal_approx(
			_tuning.yeet_glow_strength * fx.glow_spent_share, 0.0001)
	# A new play resets the count and the glow comes back to full.
	tackle._yeet_breaks_this_play = 0
	visual._physics_process(FRAME)
	assert_bool(visual.yeet_trail.is_spent()).is_false()


func test_yeet_shrug_is_never_spent_under_the_old_every_tackle_rule() -> void:
	var tackle := auto_free(Tackle.new()) as Tackle
	tackle.tuning = (tackle.tuning as TackleTuning).duplicate()
	tackle.tuning.yeet_breaks_per_play = 0
	tackle._yeet_breaks_this_play = 5
	assert_bool(tackle.yeet_shrug_spent()).is_false()


func test_the_carrier_trail_stops_once_the_shrug_is_spent() -> void:
	var fx: YeetFxTuning = load("res://data/players/yeet_fx_tuning.tres")
	assert_bool(fx.trail_off_when_spent).is_true()
	var tackle := auto_free(Tackle.new()) as Tackle
	tackle.tuning = (tackle.tuning as TackleTuning).duplicate()
	tackle.tuning.yeet_break_every_one_on_one = true
	tackle.tuning.yeet_breaks_per_play = 1
	add_child(tackle)
	var body := _player()
	body.tackle = tackle
	var visual := _visual(body)
	_step_until_spawn(visual, body)
	assert_int(visual.yeet_trail_ghost_count()).is_greater(0)
	tackle._yeet_breaks_this_play = 1
	visual._physics_process(FRAME)
	var before := visual.yeet_trail_ghost_count()
	_step_until_spawn(visual, body)
	# No new afterimages: the old ones only fade.
	assert_int(visual.yeet_trail_ghost_count()).is_less_equal(before)


func test_freeing_events_bus_before_player_visual_throws_no_errors_and_disconnects_wall_jumped() -> void:
	var bus := preload("res://scripts/autoload/events.gd").new()
	var body := PLAYER_SCENE.instantiate() as PlayerController
	body.events = bus
	body.human_controlled = false
	add_child(body)
	var visual := _visual(body)
	var on_wall_jumped := Callable(visual, &"_on_wall_jumped")
	assert_bool(body.wall_jumped.is_connected(on_wall_jumped)).is_true()
	bus.free()
	visual._physics_process(FRAME)
	remove_child(body)
	assert_bool(body.wall_jumped.is_connected(on_wall_jumped)).is_false()
	body.free()
