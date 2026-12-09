# The match shows one yellow first-down marker at the line to gain (issue #233),
# and hides it at goal to go.
extends GdUnitTestSuite

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0

var _bus: Node
var _match: Match


func before_test() -> void:
	_bus = EventsScript.new()


func after_test() -> void:
	if is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_match = null
	_bus.free()
	Engine.time_scale = 1.0


func _new_match() -> void:
	_match = MATCH_SCENE.instantiate() as Match
	_match.events = _bus
	_match.auto_run = false
	_match.auto_start = false
	_match.with_hud = false
	_match.human_team = -1
	_match.quarter_length_override_sec = 120.0
	add_child(_match)


func _visible_markers() -> int:
	var n := 0
	for node in _match.field.get_tree().get_nodes_in_group(&"first_down_lines"):
		if node is Node3D and (node as Node3D).is_visible_in_tree() and _match.field.is_ancestor_of(node):
			n += 1
	return n


func test_marker_follows_line_to_gain_through_a_game() -> void:
	_new_match()
	await await_idle_frame()
	await get_tree().physics_frame
	assert_bool(_match.start()).is_true()
	var arena := _match.setup.arena
	var checked := 0
	var seen_offenses := {}
	for i in 60 * 400:
		_match.step(STEP)
		if _match.get_phase() != MatchStateMachine.Phase.LIVE:
			continue
		var gain := _match.rules.get_line_to_gain_yd()
		var los := _match.rules.get_spot_yd()
		if gain >= arena.field_length_yd - 0.001:
			assert_int(_visible_markers()).is_equal(0)
		else:
			# One marker, ahead of the line of scrimmage in the attack direction.
			assert_int(_visible_markers()).is_equal(1)
			var marker_yd := _match.field.first_down_marker.get_meta(&"yards_from_home_goal") as float
			assert_float(marker_yd).is_equal_approx(_match.to_field_yd(gain, _match.offense_team), 0.01)
			assert_float(_match.to_team_yd(marker_yd, _match.offense_team)).is_greater(los)
		seen_offenses[_match.offense_team] = true
		checked += 1
		if checked > 12 and seen_offenses.size() == 2:
			break
	assert_int(checked).is_greater(0)
