# Tests for catch in stride (issue #232): CatchStride's clean-or-hard call, the
# tuning data, and what PlayerController does with the momentum after a catch.
extends GdUnitTestSuite

const TUNING_PATH := "res://data/players/catch_stride_tuning.tres"
const DT := 1.0 / 60.0
## A receiver running downfield (+z) at 7 m/s.
const RUN := Vector3(0, 0, 7)

var _tuning: CatchStrideTuning
var _nodes: Array[Node] = []


func before_test() -> void:
	_tuning = (load(TUNING_PATH) as CatchStrideTuning).duplicate() as CatchStrideTuning


func after_test() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _body() -> PlayerController:
	var b := PlayerController.new()
	# These tests measure the base movement, not the role speed cap.
	b.mode_tuning = null
	b.human_controlled = false
	b.add_child(BallCatcher.new())
	add_child(b)
	_nodes.append(b)
	return b


## Gets the body running at RUN, then reports its speed after the catch and seconds more.
func _speed_after(on_catch_in_stride: Variant, seconds: float, stick := Vector3.ZERO) -> float:
	var b := _body()
	b.velocity = RUN
	b.movement.sync_velocity(RUN)
	b.move_command = stick
	if on_catch_in_stride != null:
		b.on_catch(on_catch_in_stride as bool)
	for i in roundi(seconds / DT):
		b.physics_step(DT)
	return Vector2(b.movement.velocity.x, b.movement.velocity.z).length()


func test_tuning_loads_valid() -> void:
	assert_object(_tuning).is_not_null()
	assert_array(Array(_tuning.validate())).is_empty()


func test_tuning_validate_catches_bad_values() -> void:
	assert_array(Array(CatchStrideTuning.new().validate())).is_not_empty()
	var bad := _tuning.duplicate() as CatchStrideTuning
	bad.hard_catch_speed_share = bad.in_stride_carry_share
	assert_array(Array(bad.validate())).is_not_empty()
	bad = _tuning.duplicate() as CatchStrideTuning
	bad.in_stride_carry_share = 1.4
	assert_array(Array(bad.validate())).is_not_empty()


# --- The call ---

func test_a_ball_coming_along_his_run_is_in_stride() -> void:
	assert_bool(CatchStride.is_in_stride(RUN, Vector3(0, 0, 14), false, false, _tuning)).is_true()
	# Slightly across him is still fine.
	assert_bool(CatchStride.is_in_stride(RUN, Vector3(6, 0, 10), false, false, _tuning)).is_true()


func test_a_ball_across_or_against_his_run_is_a_hard_catch() -> void:
	# Straight across, and coming back at a receiver running toward the QB.
	assert_bool(CatchStride.is_in_stride(RUN, Vector3(14, 0, 0), false, false, _tuning)).is_false()
	assert_bool(CatchStride.is_in_stride(RUN, Vector3(0, 0, -14), false, false, _tuning)).is_false()


func test_a_contested_or_wall_catch_is_a_hard_catch() -> void:
	assert_bool(CatchStride.is_in_stride(RUN, Vector3(0, 0, 14), true, false, _tuning)).is_false()
	assert_bool(CatchStride.is_in_stride(RUN, Vector3(0, 0, 14), false, true, _tuning)).is_false()


func test_a_receiver_standing_still_is_not_catching_in_stride() -> void:
	assert_bool(CatchStride.is_in_stride(Vector3.ZERO, Vector3(0, 0, 14), false, false, _tuning)).is_false()
	assert_bool(CatchStride.is_in_stride(Vector3(0, 0, _tuning.in_stride_min_speed_mps - 0.5),
		Vector3(0, 0, 14), false, false, _tuning)).is_false()


func test_a_defender_within_the_contest_radius_contests_the_catch() -> void:
	var receiver := BallCatcher.new()
	receiver.team = 0
	add_child(receiver)
	_nodes.append(receiver)
	var defender := BallCatcher.new()
	defender.team = 1
	add_child(defender)
	_nodes.append(defender)
	var mate := BallCatcher.new()
	mate.team = 0
	add_child(mate)
	_nodes.append(mate)
	var all := [receiver, defender, mate]
	defender.global_position = Vector3(_tuning.contest_radius_m + 1.0, 0, 0)
	mate.global_position = Vector3(0.5, 0, 0)
	assert_bool(CatchStride.is_contested(receiver, all, _tuning)).is_false()
	defender.global_position = Vector3(_tuning.contest_radius_m - 0.5, 0, 0)
	assert_bool(CatchStride.is_contested(receiver, all, _tuning)).is_true()


# --- What the body does ---

func test_an_in_stride_catch_keeps_momentum_with_the_stick_neutral() -> void:
	var carried := _speed_after(true, 0.3)
	var braked := _speed_after(null, 0.3)
	assert_float(carried).override_failure_message("carried %.2f m/s" % carried).is_greater(3.0)
	assert_float(carried).is_greater(braked + 1.0)


func test_the_carried_momentum_fades_out_instead_of_running_forever() -> void:
	var late := _speed_after(true, _tuning.carry_time_s + 1.5)
	assert_float(late).is_less(0.5)


func test_a_stick_push_takes_over_after_an_in_stride_catch() -> void:
	var pushed := _speed_after(true, 0.8, Vector3(0, 0, 1))
	# Back to full speed with the stick held.
	assert_float(pushed).is_greater(7.0)


func test_a_hard_catch_slows_him_much_more_than_an_in_stride_one() -> void:
	var clean := _speed_after(true, 0.1)
	var hard := _speed_after(false, 0.1)
	assert_float(hard).override_failure_message("hard %.2f, clean %.2f" % [hard, clean]).is_less(clean * 0.6)
	assert_float(hard).is_less(RUN.length() * (_tuning.hard_catch_speed_share + 0.1))


func test_a_hard_catch_holds_his_speed_down_while_he_recovers() -> void:
	var b := _body()
	b.velocity = RUN
	b.movement.sync_velocity(RUN)
	b.move_command = Vector3(0, 0, 1)
	b.on_catch(false)
	for i in 6:
		b.physics_step(DT)
	assert_bool(b.has_catch_momentum()).is_true()
	assert_float(b.movement.velocity.length()).is_less_equal(
		b.tuning.top_speed_mps * _tuning.hard_catch_speed_share + 0.5)
	for i in roundi((_tuning.hard_catch_recover_s + 0.1) / DT):
		b.physics_step(DT)
	assert_bool(b.has_catch_momentum()).is_false()
