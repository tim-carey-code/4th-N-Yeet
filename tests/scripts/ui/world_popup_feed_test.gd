# Tests for WorldPopupFeed and WorldPopupTuning (issue #339).
extends GdUnitTestSuite

const TUNING_PATH := "res://data/ui/world_popup_tuning.tres"

var _feed: WorldPopupFeed
var _tackle: Tackle
var _ball: Ball
var _sacks: SackDetector
var _nodes: Array[Node] = []


func before_test() -> void:
	_feed = WorldPopupFeed.new()
	_feed.tuning = (load(TUNING_PATH) as WorldPopupTuning).duplicate()
	add_child(_feed)
	_tackle = Tackle.new()
	add_child(_tackle)
	_ball = Ball.new()
	add_child(_ball)
	_sacks = SackDetector.new()
	add_child(_sacks)
	_feed.bind(_tackle, _ball, _sacks)
	_nodes = [_feed, _tackle, _ball, _sacks]


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _marker(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	_nodes.append(n)
	return n


func _catcher(pos: Vector3) -> BallCatcher:
	var c := BallCatcher.new()
	add_child(c)
	c.global_position = pos
	_nodes.append(c)
	return c


func test_shipped_tuning_is_valid_and_bad_values_are_reported() -> void:
	assert_array(Array(_feed.tuning.validate())).is_empty()
	var bad := _feed.tuning.duplicate() as WorldPopupTuning
	bad.duration_s = 0.0
	bad.max_active = 0
	bad.pop_peak_scale = 0.5
	bad.fade_out_share = 1.5
	assert_int(bad.validate().size()).is_equal(4)


func test_signals_spawn_popups_above_the_player() -> void:
	var p := _marker(Vector3(3.0, 0.0, -5.0))
	_tackle.carrier_down.emit(p, Tackle.Outcome.WRAP)
	assert_int(_feed.active_count()).is_equal(0)
	_tackle.carrier_down.emit(p, Tackle.Outcome.BIG_HIT)
	assert_int(_feed.active_count()).is_equal(1)
	var lbl := _feed.get_child(0) as Label3D
	assert_vector(lbl.global_position).is_equal_approx(
			p.global_position + Vector3.UP * _feed.tuning.height_offset_m, Vector3.ONE * 0.001)
	assert_str(lbl.text).is_not_empty()
	_tackle.forced_fumble.emit(p, p, Vector3.ZERO)
	_tackle.move_beat_tackle.emit(p, p, CarrierMoves.State.SPIN)
	_tackle.wall_iframes_beat_tackle.emit(p, p)
	var c := _catcher(Vector3(1.0, 0.0, 2.0))
	_ball.wall_caught.emit(c)
	_sacks.sacked.emit(p, p, 4.0)
	assert_int(_feed.active_count()).is_equal(6)


func test_popups_rise_fade_and_free_after_duration() -> void:
	var lbl := _feed.spawn("BIG HIT!", Vector3(0.0, 0.0, 0.0), _feed.tuning.big_hit_color)
	var start_y := lbl.global_position.y
	_feed.step(_feed.tuning.duration_s * 0.5)
	assert_int(_feed.active_count()).is_equal(1)
	assert_float(lbl.global_position.y).is_greater(start_y)
	assert_float(lbl.modulate.a).is_equal_approx(1.0, 0.001)
	_feed.step(_feed.tuning.duration_s * 0.35)
	assert_float(lbl.modulate.a).is_less(1.0)
	_feed.step(_feed.tuning.duration_s * 0.25)
	assert_int(_feed.active_count()).is_equal(0)


func test_max_active_cap_recycles_oldest_popup() -> void:
	_feed.tuning.max_active = 2
	var first := _feed.spawn("ONE", Vector3.ZERO, Color.WHITE)
	_feed.spawn("TWO", Vector3.ZERO, Color.WHITE)
	_feed.spawn("THREE", Vector3.ZERO, Color.WHITE)
	assert_int(_feed.active_count()).is_equal(2)
	assert_bool(is_instance_valid(first)).is_false()


func test_leaving_tree_disconnects_and_clears_popups() -> void:
	_feed.spawn("SACK!", Vector3.ZERO, Color.RED)
	assert_int(_feed.active_count()).is_equal(1)
	remove_child(_feed)
	assert_int(_feed.active_count()).is_equal(0)
	assert_int(_tackle.carrier_down.get_connections().size()).is_equal(0)
	assert_int(_ball.wall_caught.get_connections().size()).is_equal(0)
	assert_int(_sacks.sacked.get_connections().size()).is_equal(0)
	add_child(_feed)


func test_with_the_hud_callouts_moments_go_on_screen_instead_of_3d() -> void:
	# #790: big moments and style moves become on-screen callouts.
	var bus: Node = preload("res://scripts/autoload/events.gd").new()
	var callouts := StyleCallouts.new()
	callouts.events = bus
	callouts.play_sounds = false
	add_child(callouts)
	callouts.set_process(false)
	_feed.screen_callouts = callouts
	var p := _marker(Vector3(3.0, 0.0, -5.0))
	_tackle.move_beat_tackle.emit(p, p, CarrierMoves.State.JUKE)
	var c := _catcher(Vector3(1.0, 0.0, 2.0))
	c.team = 1
	_ball.intercepted.emit(c)
	_sacks.sacked.emit(p, p, 4.0)
	assert_int(_feed.active_count()).is_equal(0)
	assert_int(callouts.active_count()).is_equal(3)
	assert_int(callouts.callout_tier(0)).is_equal(StyleCallouts.Tier.STYLE)
	assert_int(callouts.callout_tier(1)).is_equal(StyleCallouts.Tier.BIG)
	assert_str(callouts.callout_text(1)).is_equal(tr(&"HUD_POPUP_PICKED"))
	assert_int(callouts.callout_tier(2)).is_equal(StyleCallouts.Tier.BIG)
	remove_child(callouts)
	callouts.free()
	bus.free()
