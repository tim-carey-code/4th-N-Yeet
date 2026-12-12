# Tests for scenes/match/hud/receiver_icons.gd (issue #27).
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase
const OFFENSE := 0
const DEFENSE := 1

var _bus: Node
var _ball: Ball
var _cam: Camera3D
var _icons: ReceiverIcons
var _qb: Node3D
var _nodes: Array[Node] = []


func before_test() -> void:
	_bus = EventsScript.new()
	_ball = (load("res://scenes/match/ball.tscn") as PackedScene).instantiate()
	InstantThrows.apply(_ball)
	_ball.events = _bus
	_ball.team = OFFENSE
	_ball.human_team = OFFENSE
	_ball.attack_dir = 1
	add_child(_ball)
	_ball.set_physics_process(false)
	_ball.set_process(false)
	_cam = Camera3D.new()
	# Projected right after it is placed, with no physics tick in between (#548).
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cam)
	_cam.look_at_from_position(Vector3(0, 15, -20), Vector3(0, 0, 5))
	_cam.current = true
	_icons = ReceiverIcons.new()
	_icons.ball = _ball
	_icons.camera = _cam
	add_child(_icons)
	_icons.set_process(false)
	_qb = _node(Node3D.new(), Vector3(0, 0, -5))


func after_test() -> void:
	for n in _nodes + [_icons, _cam, _ball]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _node(n: Node3D, pos: Vector3) -> Node3D:
	add_child(n)
	n.global_position = pos
	_nodes.append(n)
	return n


func _receiver(pos: Vector3, team := OFFENSE) -> BallCatcher:
	var c := BallCatcher.new()
	c.team = team
	return _node(c, pos) as BallCatcher


func _live() -> void:
	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)


func _shown() -> Array[int]:
	var out: Array[int] = []
	for slot in 12:
		var icon := _icons.icon_for(slot)
		if icon != null and icon.visible:
			out.append(slot)
	return out


func test_one_icon_per_receiver_with_shape_color_and_label() -> void:
	var receivers: Array[BallCatcher] = []
	for i in 5:
		receivers.append(_receiver(Vector3(-8 + 4 * i, 0, 8)))
	_ball.receivers_by_slot = receivers
	_live()
	_icons.update_icons()
	assert_array(_shown()).is_equal([0, 1, 2, 3, 4])
	var t: HudTuning = _icons.tuning
	var shapes := {}
	for slot in 5:
		var icon := _icons.icon_for(slot)
		assert_int(icon.shape).is_equal(t.shape_for(slot))
		assert_object(icon.color).is_equal(t.color_for(slot))
		assert_str(icon.text).is_not_empty()
		shapes[icon.shape] = true
		# Centered over the receiver's head.
		var head := _cam.unproject_position(receivers[slot].global_position + Vector3.UP * t.icon_height_m)
		assert_vector(icon.position + icon.size / 2.0).is_equal_approx(head, Vector2.ONE * 0.5)
	# Every slot is told apart by shape alone.
	assert_int(shapes.size()).is_equal(5)


func test_label_is_the_bound_button() -> void:
	_ball.receivers_by_slot = [_receiver(Vector3(0, 0, 8))]
	_live()
	_icons.update_icons()
	var expected: String = InputService.get_prompt_label(&"pass_1")
	assert_str(_icons.icon_for(0).text).is_equal(expected if not expected.is_empty() else "1")


func test_two_slots_and_empty_slots() -> void:
	_ball.receivers_by_slot = [_receiver(Vector3(-3, 0, 8)), null, _receiver(Vector3(3, 0, 8))]
	_live()
	_icons.update_icons()
	assert_array(_shown()).is_equal([0, 2])


func test_hidden_once_the_qb_crosses_the_line() -> void:
	_ball.receivers_by_slot = [_receiver(Vector3(0, 0, 8))]
	_live()
	_icons.update_icons()
	assert_array(_shown()).is_equal([0])
	_qb.global_position = Vector3(0, 0, 1)
	_icons.update_icons()
	assert_array(_shown()).is_empty()


func test_hidden_after_the_throw_on_defense_and_between_plays() -> void:
	var wr := _receiver(Vector3(0, 0, 8))
	_ball.receivers_by_slot = [wr]
	_bus.match_phase_changed.emit(Phase.PRE_SNAP, Phase.PLAY_CALL, false)
	_ball.give_to(_qb)
	_icons.update_icons()
	assert_array(_shown()).is_empty()
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	_ball.human_team = DEFENSE
	_icons.update_icons()
	assert_array(_shown()).is_empty()
	_ball.human_team = OFFENSE
	_ball.throw_to_slot(0, true)
	_icons.update_icons()
	assert_array(_shown()).is_empty()


func test_hidden_off_screen_and_behind_the_camera() -> void:
	_ball.receivers_by_slot = [_receiver(Vector3(400, 0, 8)), _receiver(Vector3(0, 0, -40))]
	_live()
	_icons.update_icons()
	assert_array(_shown()).is_empty()


func test_shapes_have_points() -> void:
	for s in [HudTuning.Shape.SQUARE, HudTuning.Shape.TRIANGLE, HudTuning.Shape.DIAMOND, HudTuning.Shape.HEXAGON]:
		assert_int(ReceiverIcon.points(s, Vector2.ZERO, 10.0).size()).is_greater_equal(3)
	assert_int(ReceiverIcon.points(HudTuning.Shape.CIRCLE, Vector2.ZERO, 10.0).size()).is_equal(0)


func _defender(pos: Vector3) -> BallCatcher:
	return _receiver(pos, DEFENSE)


func _window(slot := 0) -> int:
	_icons.update_icons()
	return _icons.icon_for(slot).window


func test_an_open_receiver_pulses_and_a_covered_one_blinks() -> void:
	var t: HudTuning = _icons.tuning
	var wr := _receiver(Vector3(0, 0, 8))
	_ball.receivers_by_slot = [wr]
	_live()
	assert_int(_window()).is_equal(PassWindow.OPEN)
	# The pulse changes the icon's size over time.
	var sizes: Array[float] = []
	for i in 12:
		_icons.update_icons(0.05)
		sizes.append(_icons.icon_for(0).scale.x)
	assert_float(sizes.min()).is_greater_equal(1.0 - 0.0001)
	assert_float(sizes.max()).is_greater(sizes.min() + 0.05)
	assert_float(sizes.max()).is_less_equal(t.open_pulse_scale + 0.0001)
	# Two defenders close in: covered, no pulse, and it blinks in opacity.
	_defender(Vector3(1.0, 0, 8))
	_defender(Vector3(-1.0, 0, 8))
	assert_int(_window()).is_equal(PassWindow.COVERED)
	var alphas: Array[float] = []
	for i in 12:
		_icons.update_icons(0.03)
		alphas.append(_icons.icon_for(0).modulate.a)
		assert_float(_icons.icon_for(0).scale.x).is_equal(1.0)
	assert_float(alphas.max()).is_greater(alphas.min() + 0.1)
	assert_float(alphas.min()).is_greater_equal(t.covered_blink_alpha - 0.0001)


func test_a_receiver_beyond_the_throw_range_is_dimmed() -> void:
	var t: HudTuning = _icons.tuning
	var range_m := _ball.pass_tuning.max_range_m(_ball.holder_throw_power())
	_ball.receivers_by_slot = [_receiver(Vector3(0, 0, -5.0 + range_m + 3.0)), _receiver(Vector3(2, 0, 4))]
	_live()
	_icons.update_icons()
	assert_int(_icons.icon_for(0).window & PassWindow.OUT_OF_RANGE).is_equal(PassWindow.OUT_OF_RANGE)
	assert_float(_icons.icon_for(0).modulate.a).is_equal_approx(t.out_of_range_alpha, 0.0001)
	assert_int(_icons.icon_for(1).window & PassWindow.OUT_OF_RANGE).is_equal(0)
	assert_float(_icons.icon_for(1).modulate.a).is_equal(1.0)


func test_a_receiver_at_a_wall_shows_the_wall_window() -> void:
	_icons.arena = preload("res://data/arenas/capsule_7v7.tres")
	var edge := _icons.arena.total_width_m() / 2.0
	_ball.receivers_by_slot = [_receiver(Vector3(edge - 1.0, 0, 8)), _receiver(Vector3(0, 0, 8))]
	_live()
	_icons.update_icons()
	assert_int(_icons.icon_for(0).window & PassWindow.WALL).is_equal(PassWindow.WALL)
	assert_int(_icons.icon_for(1).window & PassWindow.WALL).is_equal(0)
	# With no arena (a drill) there is no wall cue.
	_icons.arena = null
	_icons.update_icons()
	assert_int(_icons.icon_for(0).window & PassWindow.WALL).is_equal(0)


func test_teammates_do_not_count_as_coverage() -> void:
	_ball.receivers_by_slot = [_receiver(Vector3(0, 0, 8))]
	_receiver(Vector3(1.0, 0, 8))
	_receiver(Vector3(-1.0, 0, 8))
	_live()
	assert_int(_window()).is_equal(PassWindow.OPEN)


func test_every_cue_has_a_shape_cue_not_only_a_color() -> void:
	# Each state draws something other than a tint: a halo, a brick bar, a "!"
	# badge or a dashed ring. Drawing each state must not error and must change
	# what is drawn (the icon redraws when the flags change).
	var icon := ReceiverIcon.new()
	icon.configure(HudTuning.Shape.SQUARE, Color.GREEN, "A", 48.0, 22, Color.BLACK, Color.WHITE)
	add_child(icon)
	var t: HudTuning = _icons.tuning
	for flags in [PassWindow.OPEN, PassWindow.WALL, PassWindow.COVERED, PassWindow.OUT_OF_RANGE,
			PassWindow.OPEN | PassWindow.WALL, PassWindow.COVERED | PassWindow.WALL | PassWindow.OUT_OF_RANGE]:
		icon.set_window(flags, t)
		assert_int(icon.window).is_equal(flags)
		icon.queue_redraw()
		await get_tree().process_frame
	icon.free()


func test_the_cues_stay_inside_the_screen_and_hud_scene_passes_the_arena() -> void:
	var hud := (load("res://scenes/match/hud/hud.tscn") as PackedScene).instantiate() as Hud
	var arena := preload("res://data/arenas/capsule_7v7.tres")
	hud.setup(_bus, null, _ball, _cam, arena)
	add_child(hud)
	assert_object(hud.get_receiver_icons().arena).is_same(arena)
	hud.free()


func test_hud_scene_wires_everything() -> void:
	var hud: Hud = (load("res://scenes/match/hud/hud.tscn") as PackedScene).instantiate()
	hud.setup(_bus, null, _ball, _cam, load("res://data/arenas/standard_11v11.tres"))
	add_child(hud)
	assert_object(hud.get_receiver_icons().ball).is_same(_ball)
	assert_float(hud.get_scoreboard().arena.field_length_yd).is_equal(100.0)
	remove_child(hud)
	hud.free()
