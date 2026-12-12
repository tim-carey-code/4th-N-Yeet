# Tests for wall moves on the real capsule player and field (issue #29):
# scenes/match/player_capsule.tscn on scenes/match/field.gd walls. The player
# is AI-steered (move_command, jump_command) and stepped by hand.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const CAPSULE_7V7 := "res://data/arenas/capsule_7v7.tres"
## Radius of the capsule in scenes/match/player_capsule.tscn: wall reach counts from the centre.
const BODY_RADIUS := 0.35

var _bus: Node
var _field: Field
var _player: PlayerController
var _dt: float
var _half_width: float
var _half_length: float


func before_test() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_bus = EventsScript.new()


func after_test() -> void:
	for node: Variant in [_player, _field]:
		if is_instance_valid(node):
			if (node as Node).is_inside_tree():
				(node as Node).get_parent().remove_child(node)
			(node as Node).free()
	_player = null
	_field = null
	_bus.free()


## Builds the 7v7 field (left sideline surface optional) and a player standing
## at (x, z), already running at full speed in direction.
func _setup(x_from_left_wall: float, z: float, direction: Vector3, left_surface: int = -1) -> void:
	var arena := (load(CAPSULE_7V7) as ArenaData).duplicate() as ArenaData
	if left_surface >= 0:
		# Build a new array: writing into the loaded one would change the cached
		# arena resource for every other test.
		var surfaces := PackedInt32Array(arena.wall_surfaces)
		surfaces[ArenaData.Wall.LEFT_SIDE] = left_surface
		arena.wall_surfaces = surfaces
		# A chain-link sideline makes the shipped hotspot on it invalid (issue #516
		# validation), so the surface-override fixtures run hotspot-free.
		arena.hotspots = []
	_field = Field.new()
	_field.arena = arena
	add_child(_field)
	_half_width = arena.total_width_m() / 2.0
	_half_length = arena.total_length_m() / 2.0
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_player.events = _bus
	_player.human_controlled = false
	add_child(_player)
	_player.set_physics_process(false)
	_player.global_position = Vector3(_half_width - x_from_left_wall, 0.0, z)
	await await_idle_frame()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_player.move_command = direction.normalized()
	_player.movement.velocity = direction.normalized() * _player.tuning.top_speed_mps
	_player.velocity = _player.movement.velocity
	# One step on the turf so is_on_floor() is known.
	_player.physics_step(_dt)


## A run at angle_deg toward the left (+X) wall, otherwise downfield (+Z).
func _toward_left(angle_deg: float) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return Vector3(sin(a), 0, cos(a))


func _step(seconds: float) -> void:
	for i in roundi(seconds / _dt):
		_player.physics_step(_dt)


func _press_jump() -> void:
	_player.jump_command = true
	_player.physics_step(_dt)


func _release_jump() -> void:
	_player.jump_command = false
	_player.physics_step(_dt)


func _press_buffered_jump(turbo: bool) -> GameplayInputBuffer:
	_player.human_controlled = true
	var input := GameplayInputBuffer.new()
	_player.gameplay_input = input
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	Input.action_press(&"jump")
	if turbo:
		Input.action_press(&"turbo")
	input.sample(0, [&"jump", &"turbo"])
	input.remember(&"jump", _player.carrier_tuning.input_buffer_s, turbo)
	_player.physics_step(_dt)
	Input.action_release(&"jump")
	Input.action_release(&"turbo")
	return input


func test_wall_run_starts_on_concrete_under_45_degrees() -> void:
	await _setup(0.8, 0.0, _toward_left(30.0), ArenaData.WallSurface.CONCRETE)
	var started: Array[Vector3] = []
	_player.wall_run_started.connect(func(n: Vector3) -> void: started.append(n))
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.OK)
	assert_bool(_player.is_wall_running()).is_true()
	assert_int(started.size()).is_equal(1)
	assert_vector(started[0]).is_equal_approx(Vector3(-1, 0, 0), Vector3(0.01, 0.01, 0.01))
	var z0 := _player.global_position.z
	_step(_player.wall_tuning.wall_run_duration_s * 0.5)
	assert_float(_player.global_position.y).is_greater(_player.wall_tuning.wall_run_peak_height_m * 0.8)
	assert_float(_player.global_position.z).is_greater(z0 + 1.0)


func test_wall_run_starts_on_padded_wall() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0), ArenaData.WallSurface.PADDED)
	_press_jump()
	assert_bool(_player.is_wall_running()).is_true()


func test_wall_run_lands_back_on_the_turf() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	var ended := [0]
	_player.wall_run_ended.connect(func() -> void: ended[0] += 1)
	_press_jump()
	_step(_player.wall_tuning.wall_run_duration_s + 0.3)
	assert_bool(_player.is_wall_running()).is_false()
	assert_bool(_player.is_airborne()).is_false()
	assert_int(ended[0]).is_equal(1)
	assert_float(_player.global_position.y).is_less(0.05)
	assert_float(_player.get_speed()).is_greater(_player.tuning.top_speed_mps * 0.5)


func test_no_wall_run_at_45_degrees_or_more() -> void:
	await _setup(0.8, 0.0, _toward_left(60.0), ArenaData.WallSurface.CONCRETE)
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.TOO_STEEP)
	assert_bool(_player.is_wall_running()).is_false()


func test_no_wall_run_on_chainlink_and_it_bounces() -> void:
	await _setup(0.8, 0.0, _toward_left(30.0), ArenaData.WallSurface.CHAINLINK)
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.CHAINLINK)
	assert_bool(_player.is_wall_running()).is_false()


func test_running_into_chainlink_bounces_back() -> void:
	await _setup(2.0, 0.0, _toward_left(90.0), ArenaData.WallSurface.CHAINLINK)
	var hits: Array[float] = []
	_player.fence_bounced.connect(func(s: float) -> void: hits.append(s))
	var bounced_x := INF
	for i in roundi(1.0 / _dt):
		_player.physics_step(_dt)
		if not hits.is_empty():
			bounced_x = _player.velocity.x
			break
	assert_int(hits.size()).is_equal(1)
	assert_float(hits[0]).is_greater(_player.wall_tuning.fence_min_bounce_speed_mps)
	# Moving back away from the fence (-X) right after the hit.
	assert_float(bounced_x).is_less(-1.0)


func test_wall_impact_fires_once_for_a_fence_bounce() -> void:
	await _check_wall_impact(ArenaData.WallSurface.CHAINLINK)


func test_wall_impact_fires_once_for_a_hard_wall() -> void:
	await _check_wall_impact(ArenaData.WallSurface.CONCRETE)


func _check_wall_impact(surface: int) -> void:
	await _setup(2.0, 0.0, _toward_left(90.0), surface)
	var impacts: Array[float] = []
	var fences: Array[bool] = []
	_player.wall_impact.connect(func(s: float, n: Vector3, f: bool) -> void:
		impacts.append(s)
		fences.append(f)
		assert_float(absf(n.x)).is_greater(0.5))
	# A fence throws the runner back, so a later second contact is a new hit: stop at the first.
	for i in roundi(1.0 / _dt):
		_player.physics_step(_dt)
		if not impacts.is_empty():
			break
	assert_int(impacts.size()).is_equal(1)
	assert_float(impacts[0]).is_greater(3.0)
	assert_bool(fences[0]).is_equal(surface == ArenaData.WallSurface.CHAINLINK)


func test_running_into_concrete_does_not_bounce() -> void:
	await _setup(2.0, 0.0, _toward_left(90.0), ArenaData.WallSurface.CONCRETE)
	var hits := [0]
	_player.fence_bounced.connect(func(_s: float) -> void: hits[0] += 1)
	_step(1.0)
	assert_int(hits[0]).is_equal(0)


# --- Wall hotspots (issue #516) ---

func _hotspot_hits() -> Array:
	var hits: Array = []
	_player.hotspot_hit.connect(func(body: Node3D) -> void: hits.append(body))
	return hits


func test_a_wall_run_through_a_hotspot_fires_the_signal_once() -> void:
	# The shipped capsule hotspot straddles midfield (world z 0), so a run downfield
	# from there starts inside the span and slides out the far end.
	await _setup(0.8, 0.0, _toward_left(20.0))
	var hits := _hotspot_hits()
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.OK)
	assert_bool(_player.is_wall_running()).is_true()
	assert_int(hits.size()).is_equal(1)
	assert_bool(hits[0] == _player).is_true()
	# Running along and out of the span, still one award.
	_step(_player.wall_tuning.wall_run_duration_s * 0.5)
	assert_bool(_player.is_wall_running()).is_true()
	assert_int(hits.size()).is_equal(1)


func test_a_wall_run_outside_the_hotspot_spans_fires_nothing() -> void:
	# Ten meters past the away end of the span, well clear of it.
	await _setup(0.8, 10.0, _toward_left(20.0))
	var hits := _hotspot_hits()
	_press_jump()
	assert_bool(_player.is_wall_running()).is_true()
	_step(_player.wall_tuning.wall_run_duration_s * 0.5)
	assert_int(hits.size()).is_equal(0)


func test_hotspot_contact_reads_the_stamped_spans() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0))
	var seg: Node = _field.get_node("Built/Walls/LeftSide/Middle")
	var inside := {"position": Vector3(_half_width, 1.0, 0.0), "collider": seg}
	var outside := {"position": Vector3(_half_width, 1.0, 10.0), "collider": seg}
	var hits := _hotspot_hits()
	# Entering the span fires once, staying inside does not repeat.
	_player._check_hotspot_contact(inside)
	_player._check_hotspot_contact(inside)
	assert_int(hits.size()).is_equal(1)
	# Leaving resets the latch, so a re-entry fires again.
	_player._check_hotspot_contact(outside)
	assert_int(hits.size()).is_equal(1)
	_player._check_hotspot_contact(inside)
	assert_int(hits.size()).is_equal(2)
	# An empty hit and a non-wall collider do nothing.
	_player._check_hotspot_contact({})
	_player._check_hotspot_contact({"position": Vector3.ZERO, "collider": null})
	assert_int(hits.size()).is_equal(2)
	assert_float(_player.velocity.x).is_greater_equal(-0.01)


func test_no_wall_run_within_corner_zone() -> void:
	# 1 m from the away corner of the left sideline, inside the 2 m zone.
	var corner: float = (load(CAPSULE_7V7) as ArenaData).corner_no_wall_moves_m
	await _setup(0.8, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	_player.global_position.z = _half_length - corner * 0.5
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.CORNER)
	assert_bool(_player.is_wall_running()).is_false()


func test_wall_run_starts_just_outside_corner_zone() -> void:
	var corner: float = (load(CAPSULE_7V7) as ArenaData).corner_no_wall_moves_m
	await _setup(0.8, 0.0, Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(-20.0)), ArenaData.WallSurface.CONCRETE)
	# Running upfield (-Z) toward the home corner, 1 m outside its zone.
	_player.global_position.z = -_half_length + corner + 1.0 + 0.5
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.OK)


func test_wall_run_ends_when_it_reaches_the_corner_zone() -> void:
	var corner: float = (load(CAPSULE_7V7) as ArenaData).corner_no_wall_moves_m
	await _setup(0.8, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	_player.global_position.z = _half_length - corner - 1.0
	var ended := [0]
	_player.wall_run_ended.connect(func() -> void: ended[0] += 1)
	_press_jump()
	assert_bool(_player.is_wall_running()).is_true()
	_step(_player.wall_tuning.wall_run_duration_s * 0.9)
	assert_int(ended[0]).is_equal(1)
	assert_bool(_player.is_wall_running()).is_false()


func test_wall_jump_adds_extra_height_from_data() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	var jumped := [0]
	_player.wall_jumped.connect(func() -> void: jumped[0] += 1)
	_press_jump()
	_player.jump_command = false
	_step(0.1)
	var kick_y := _player.global_position.y
	_press_jump()
	assert_int(jumped[0]).is_equal(1)
	assert_bool(_player.is_airborne()).is_true()
	# Kicks away from the left wall (-X) and keeps running downfield.
	assert_float(_player.velocity.x).is_less(-1.0)
	assert_float(_player.velocity.z).is_greater(1.0)
	var top := _player.global_position.y
	for i in roundi(2.0 / _dt):
		_player.physics_step(_dt)
		top = maxf(top, _player.global_position.y)
	var rise := top - kick_y
	var wt := _player.wall_tuning
	assert_float(rise).is_equal_approx(wt.standing_jump_height_m + wt.wall_jump_extra_height_m, 0.1)
	# Landed again.
	assert_bool(_player.is_airborne()).is_false()
	assert_float(_player.global_position.y).is_less(0.05)


func test_a_wall_jump_refunds_turbo_and_never_past_full() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	_player.movement.turbo = 0.5
	var heard := []
	_player.turbo_changed.connect(func(f: float) -> void: heard.append(f))
	_press_jump()
	_player.jump_command = false
	_step(0.1)
	_press_jump()
	assert_float(_player.movement.turbo).is_greater_equal(0.5 + _player.wall_tuning.wall_jump_turbo_refund - 0.05)
	assert_bool(heard.is_empty()).is_false()
	assert_float(_player.movement.turbo).is_less_equal(1.0)


func test_holding_jump_does_not_wall_jump() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	var jumped := [0]
	_player.wall_jumped.connect(func() -> void: jumped[0] += 1)
	_press_jump()
	_step(0.3)  # still held
	assert_int(jumped[0]).is_equal(0)


func test_jump_away_from_walls_is_a_standing_jump_not_a_wall_move() -> void:
	await _setup(10.0, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	# A human only jumps as the carrier (no ball in this scene).
	_player.carrier_moves_need_ball = false
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.NOT_A_WALL)
	assert_bool(_player.is_wall_running()).is_false()
	# Issue #119: with no wall to run on, Jump is an ordinary standing jump.
	assert_bool(_player.is_airborne()).is_true()


func test_jump_with_no_wall_run_says_why() -> void:
	await _setup(10.0, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	var reasons: Array[int] = []
	_player.wall_run_refused.connect(func(r: int) -> void: reasons.append(r))
	_press_jump()
	assert_array(reasons).contains_exactly([WallMoves.Check.NOT_A_WALL])


func test_wall_run_start_does_not_say_refused() -> void:
	await _setup(0.8, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	var reasons: Array[int] = []
	_player.wall_run_refused.connect(func(r: int) -> void: reasons.append(r))
	_press_jump()
	assert_bool(_player.is_wall_running()).is_true()
	assert_array(reasons).is_empty()


## Distance from the player's centre to the left wall's face.
func _gap_to_left_wall() -> float:
	return _half_width - _player.global_position.x


## Standing jump far enough from the wall that it is not a wall run, then step
## the flight until the wall is within the normal reach.
func _jump_then_near_wall(left_surface: int, turbo: bool = false) -> void:
	await _setup(1.9, 0.0, _toward_left(20.0), left_surface)
	_player.carrier_moves_need_ball = false
	_player.turbo_command = turbo
	_press_jump()
	assert_bool(_player.is_airborne()).is_true()
	assert_bool(_player.is_wall_running()).is_false()
	_release_jump()
	var reach := BODY_RADIUS + _player.wall_tuning.wall_reach_m - 0.1
	for i in roundi(1.0 / _dt):
		if _gap_to_left_wall() <= reach or not _player.is_airborne():
			break
		_player.physics_step(_dt)


func test_jump_in_the_air_near_a_wall_kicks_off_it() -> void:
	await _jump_then_near_wall(ArenaData.WallSurface.CONCRETE)
	assert_bool(_player.is_airborne()).is_true()
	var jumped := [0]
	_player.wall_jumped.connect(func() -> void: jumped[0] += 1)
	var y0 := _player.global_position.y
	_press_jump()
	assert_int(jumped[0]).is_equal(1)
	assert_bool(_player.is_wall_jump_airborne()).is_true()
	# Away from the left wall (-X), upward, and still going downfield.
	assert_float(_player.velocity.x).is_less(-1.0)
	assert_float(_player.velocity.y).is_greater(0.0)
	assert_float(_player.velocity.z).is_greater(1.0)
	var top := y0
	for i in roundi(2.0 / _dt):
		_player.physics_step(_dt)
		top = maxf(top, _player.global_position.y)
	assert_float(top - y0).is_greater(_player.wall_tuning.wall_jump_extra_height_m * 0.5)
	assert_bool(_player.is_airborne()).is_false()


func test_air_kick_off_happens_once_per_flight() -> void:
	await _jump_then_near_wall(ArenaData.WallSurface.CONCRETE)
	var jumped := [0]
	_player.wall_jumped.connect(func() -> void: jumped[0] += 1)
	_press_jump()
	_release_jump()
	_press_jump()
	assert_int(jumped[0]).is_equal(1)


func test_buffered_human_jump_kicks_off_and_consumes_the_press() -> void:
	await _jump_then_near_wall(ArenaData.WallSurface.CONCRETE)
	var input := _press_buffered_jump(false)
	assert_bool(_player.is_wall_jump_airborne()).is_true()
	assert_str(String(input.action)).is_empty()


func test_jump_in_the_air_does_nothing_far_from_a_wall() -> void:
	await _setup(10.0, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	_player.carrier_moves_need_ball = false
	_press_jump()
	_release_jump()
	var jumped := [0]
	_player.wall_jumped.connect(func() -> void: jumped[0] += 1)
	_press_jump()
	assert_int(jumped[0]).is_equal(0)
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.NOT_A_WALL)


func test_jump_in_the_air_near_chainlink_does_not_kick_off() -> void:
	await _jump_then_near_wall(ArenaData.WallSurface.CHAINLINK)
	var jumped := [0]
	_player.wall_jumped.connect(func() -> void: jumped[0] += 1)
	_press_jump()
	assert_int(jumped[0]).is_equal(0)
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.CHAINLINK)


func test_wide_departure_still_starts_a_wall_run() -> void:
	var wt: WallMoveTuning = load("res://data/players/wall_move_tuning.tres")
	await _setup(0.8, 0.0, _toward_left(-(wt.max_departure_angle_deg - 3.0)), ArenaData.WallSurface.CONCRETE)
	_press_jump()
	assert_bool(_player.is_wall_running()).is_true()


func test_turbo_jump_springs_off_the_wall_by_itself() -> void:
	var wt_data: WallMoveTuning = load("res://data/players/wall_move_tuning.tres")
	var mid_gap := BODY_RADIUS + (wt_data.wall_reach_m + wt_data.wall_assist_reach_m) * 0.5
	await _setup(mid_gap, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	var wt := _player.wall_tuning
	# Past the normal reach, inside the assist reach.
	assert_float(_gap_to_left_wall()).is_greater(BODY_RADIUS + wt.wall_reach_m)
	assert_float(_gap_to_left_wall()).is_less(BODY_RADIUS + wt.wall_assist_reach_m)
	var jumped := [0]
	_player.wall_jumped.connect(func() -> void: jumped[0] += 1)
	_player.turbo_command = true
	_press_jump()
	assert_bool(_player.is_wall_running()).is_true()
	_release_jump()
	_step(wt.wall_assist_steps_s * 0.5)
	assert_int(jumped[0]).is_equal(0)
	assert_bool(_player.is_wall_running()).is_true()
	_step(wt.wall_assist_steps_s)
	assert_int(jumped[0]).is_equal(1)
	assert_bool(_player.is_wall_jump_airborne()).is_true()
	assert_float(_player.velocity.x).is_less(-1.0)


func test_turbo_jump_works_running_straight_at_the_wall() -> void:
	await _setup(1.5, 0.0, _toward_left(85.0), ArenaData.WallSurface.CONCRETE)
	_player.turbo_command = true
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.OK)
	assert_bool(_player.is_wall_running()).is_true()


func test_buffered_human_turbo_jump_can_use_the_assisted_reach() -> void:
	var wt_data: WallMoveTuning = load("res://data/players/wall_move_tuning.tres")
	var mid_gap := BODY_RADIUS + (wt_data.wall_reach_m + wt_data.wall_assist_reach_m) * 0.5
	await _setup(mid_gap, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	assert_float(_gap_to_left_wall()).is_greater(BODY_RADIUS + _player.wall_tuning.wall_reach_m)
	var input := _press_buffered_jump(true)
	assert_bool(_player.is_wall_running()).is_true()
	assert_str(String(input.action)).is_empty()


func test_plain_jump_does_not_reach_as_far_as_turbo_jump() -> void:
	var wt_data: WallMoveTuning = load("res://data/players/wall_move_tuning.tres")
	var mid_gap := BODY_RADIUS + (wt_data.wall_reach_m + wt_data.wall_assist_reach_m) * 0.5
	await _setup(mid_gap, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	_player.carrier_moves_need_ball = false
	_press_jump()
	assert_bool(_player.is_wall_running()).is_false()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.NOT_A_WALL)


func test_turbo_jump_far_from_the_wall_does_not_magnet_to_it() -> void:
	var wt: WallMoveTuning = load("res://data/players/wall_move_tuning.tres")
	await _setup(BODY_RADIUS + wt.wall_assist_reach_m + 1.0, 0.0, _toward_left(20.0), ArenaData.WallSurface.CONCRETE)
	_player.carrier_moves_need_ball = false
	_player.turbo_command = true
	_press_jump()
	assert_bool(_player.is_wall_running()).is_false()


func test_turbo_jump_at_chainlink_does_not_wall_run() -> void:
	await _setup(1.5, 0.0, _toward_left(20.0), ArenaData.WallSurface.CHAINLINK)
	_player.turbo_command = true
	_press_jump()
	assert_int(_player.last_wall_check).is_equal(WallMoves.Check.CHAINLINK)
	assert_bool(_player.is_wall_running()).is_false()


func test_jump_action_exists() -> void:
	assert_bool(InputMap.has_action("jump")).is_true()
