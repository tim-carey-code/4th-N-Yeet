# Tests for Blocking and BlockingTuning (issue #231): an offensive blocker who
# meets a defender locks him up for a rating-scaled hold, then he sheds.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const STEP := 1.0 / 60.0
const Phase := MatchStateMachine.Phase
## Centre-to-centre distance of two touching player capsules, near enough.
const CONTACT_M := 0.7

var _bus: Node
var _blocking: Blocking
var _nodes: Array = []
var _engaged: Array = []
var _ended: Array = []


func before_test() -> void:
	_engaged.clear()
	_ended.clear()
	_bus = EventsScript.new()
	_blocking = Blocking.new()
	_blocking.events = _bus
	_blocking.set_physics_process(false)
	add_child(_blocking)
	_blocking.block_engaged.connect(func(b: PlayerController, d: PlayerController, s: float) -> void:
		_engaged.append([b, d, s]))
	_blocking.block_ended.connect(func(b: PlayerController, d: PlayerController, shed: bool) -> void:
		_ended.append([b, d, shed]))
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)


func after_test() -> void:
	for n in _nodes + [_blocking]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(z: float, x := 0.0) -> PlayerController:
	var b := PlayerController.new()
	b.events = _bus
	b.human_controlled = false
	add_child(b)
	b.global_position = Vector3(x, 0, z)
	_nodes.append(b)
	return b


func _data(blocking: int, strength: int, pass_rush: int) -> PlayerData:
	var d := PlayerData.new()
	d.blocking = blocking
	d.strength = strength
	d.pass_rush = pass_rush
	return d


func _flat_speed(b: PlayerController) -> float:
	return Vector2(b.velocity.x, b.velocity.z).length()


## One frame: blocking first (as in Match.step), then both bodies move. These
## bare bodies have no collision shapes, so while held the defender is kept at
## the blocker's front (CONTACT_M ahead), as the capsules would keep him.
func _frame(blocker: PlayerController, defender: PlayerController, anchor := Vector3(0, 0, -20)) -> void:
	var blockers: Array[PlayerController] = [blocker]
	var defenders: Array[PlayerController] = [defender]
	_blocking.step(STEP, blockers, defenders, anchor)
	blocker.physics_step(STEP)
	defender.physics_step(STEP)
	for b: PlayerController in [blocker, defender]:
		b.global_position.y = 0.0
	if _blocking.is_held(defender) and defender.global_position.z < blocker.global_position.z + CONTACT_M:
		defender.global_position.z = blocker.global_position.z + CONTACT_M


# --- Tuning ---

func test_shipped_tuning_is_valid() -> void:
	var t: BlockingTuning = load("res://data/rules/blocking_tuning.tres")
	assert_array(Array(t.validate())).is_empty()


func test_validate_catches_bad_values() -> void:
	var t: BlockingTuning = (load("res://data/rules/blocking_tuning.tres") as BlockingTuning).duplicate()
	t.release_range_m = t.engage_range_m - 0.1
	t.held_speed_scale = 1.5
	assert_int(t.validate().size()).is_greater_equal(2)


func test_hold_scales_with_ratings_and_is_clamped() -> void:
	var t: BlockingTuning = load("res://data/rules/blocking_tuning.tres")
	assert_float(t.hold_seconds(60.0, 60.0)).is_equal_approx(t.base_hold_s, 0.0001)
	assert_float(t.hold_seconds(80.0, 60.0)).is_greater(t.hold_seconds(60.0, 60.0))
	assert_float(t.hold_seconds(40.0, 60.0)).is_less(t.hold_seconds(60.0, 60.0))
	assert_float(t.hold_seconds(99.0, 40.0)).is_equal_approx(t.max_hold_s, 0.0001)
	assert_float(t.hold_seconds(40.0, 99.0)).is_equal_approx(t.min_hold_s, 0.0001)


# --- Engagement ---

func test_a_defender_running_into_a_blocker_is_held_for_the_hold_window() -> void:
	var t := _blocking.tuning
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	defender.move_command = Vector3(0, 0, -1)
	var hold := t.base_hold_s
	var cap := defender.tuning.top_speed_mps * t.held_speed_scale + 0.01
	var frames := int(hold / STEP) - 2
	for i in frames:
		_frame(blocker, defender)
		assert_bool(_blocking.is_held(defender)).is_true()
		assert_float(_flat_speed(defender)).is_less_equal(cap)
	assert_int(_engaged.size()).is_equal(1)
	assert_float(_engaged[0][2]).is_equal_approx(hold, 0.0001)
	# Unblocked, the same run gets him well past the held speed.
	var free_runner := _body(0.0, 30.0)
	free_runner.move_command = Vector3(0, 0, -1)
	for i in frames:
		free_runner.physics_step(STEP)
	assert_float(_flat_speed(free_runner)).is_greater(cap * 3.0)


func test_after_shedding_the_defender_resumes_full_pursuit_speed() -> void:
	var t := _blocking.tuning
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	defender.move_command = Vector3(0, 0, -1)
	var frames := int(t.base_hold_s / STEP) + 2
	for i in frames:
		_frame(blocker, defender)
	assert_bool(_blocking.is_held(defender)).is_false()
	assert_int(_ended.size()).is_equal(1)
	assert_bool(_ended[0][2]).is_true()
	assert_float(defender.movement.hold_scale).is_equal(1.0)
	# Give him time to accelerate back up; the shed cooldown keeps him free.
	for i in 90:
		_frame(blocker, defender)
	assert_int(_engaged.size()).is_equal(1)
	assert_float(_flat_speed(defender)).is_equal_approx(defender.tuning.top_speed_mps, 0.05)


func test_a_higher_rated_blocker_holds_longer() -> void:
	var strong := _body(0.0, 0.0)
	strong.player_data = _data(90, 85, 60)
	var weak := _body(0.0, 10.0)
	weak.player_data = _data(45, 45, 60)
	var rusher_a := _body(0.8, 0.0)
	rusher_a.player_data = _data(60, 60, 60)
	var rusher_b := _body(0.8, 10.0)
	rusher_b.player_data = _data(60, 60, 60)
	var blockers: Array[PlayerController] = [strong, weak]
	var defenders: Array[PlayerController] = [rusher_a, rusher_b]
	var held_a := 0.0
	var held_b := 0.0
	for i in 240:
		_blocking.step(STEP, blockers, defenders, Vector3(0, 0, -20))
		if _blocking.is_held(rusher_a):
			held_a += STEP
		if _blocking.is_held(rusher_b):
			held_b += STEP
		if not _blocking.is_held(rusher_a) and not _blocking.is_held(rusher_b) and i > 0:
			break
	assert_float(held_a).is_greater(held_b + 0.3)
	assert_float(_blocking.hold_seconds_for(strong, rusher_a)).is_greater(_blocking.hold_seconds_for(weak, rusher_b))


func test_a_blocker_behind_the_defender_cannot_block_him() -> void:
	# The defender is already past: the blocker is on the far side from the ball.
	var blocker := _body(0.5)
	var defender := _body(0.0)
	_frame(blocker, defender, Vector3(0, 0, -20))
	assert_bool(_blocking.is_held(defender)).is_false()


func test_one_blocker_holds_one_defender() -> void:
	var blocker := _body(0.0)
	var d1 := _body(0.7, 0.2)
	var d2 := _body(0.7, -0.4)
	var blockers: Array[PlayerController] = [blocker]
	var defenders: Array[PlayerController] = [d1, d2]
	_blocking.step(STEP, blockers, defenders, Vector3(0, 0, -20))
	assert_int(_blocking.engagements.size()).is_equal(1)
	assert_bool(_blocking.is_held(d1)).is_true()


func test_the_carrier_never_blocks_or_is_blocked() -> void:
	var carrier := _body(0.0)
	var defender := _body(0.7)
	var blockers: Array[PlayerController] = [carrier]
	var defenders: Array[PlayerController] = [defender]
	_blocking.step(STEP, blockers, defenders, carrier.global_position, carrier)
	assert_bool(_blocking.is_held(defender)).is_false()


func test_the_block_breaks_when_they_drift_apart() -> void:
	var blocker := _body(0.0)
	var defender := _body(0.7)
	_frame(blocker, defender)
	assert_bool(_blocking.is_held(defender)).is_true()
	defender.global_position = Vector3(0, 0, _blocking.tuning.release_range_m + 1.0)
	_frame(blocker, defender)
	assert_bool(_blocking.is_held(defender)).is_false()
	assert_bool(_ended[0][2]).is_false()


func test_leaving_live_releases_every_block() -> void:
	var blocker := _body(0.0)
	var defender := _body(0.7)
	_frame(blocker, defender)
	assert_float(defender.movement.hold_scale).is_less(1.0)
	_bus.match_phase_changed.emit(Phase.WHISTLE, Phase.LIVE, false)
	assert_bool(_blocking.is_held(defender)).is_false()
	assert_float(defender.movement.hold_scale).is_equal(1.0)
	assert_float(blocker.movement.hold_scale).is_equal(1.0)


# --- Tackles by a held defender ---

func test_a_held_defender_cannot_tackle_a_carrier_out_of_reach() -> void:
	var tackle := Tackle.new()
	tackle.events = _bus
	add_child(tackle)
	_nodes.append(tackle)
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	tackle.blocking = _blocking
	var blocker := _body(0.0)
	var defender := _body(0.7)
	_frame(blocker, defender)
	var far := _body(-(_blocking.tuning.engaged_tackle_reach_m + 0.7) - 0.5, 0.0)
	var c := TackleParticipant.new()
	var tk := TackleParticipant.new()
	assert_int(tackle.attempt_tackle(far, c, defender, tk)).is_equal(Tackle.Outcome.NONE)
	var near := _body(0.7 + _blocking.tuning.engaged_tackle_reach_m * 0.5, 0.0)
	assert_int(tackle.attempt_tackle(near, c, defender, tk)).is_not_equal(Tackle.Outcome.NONE)
