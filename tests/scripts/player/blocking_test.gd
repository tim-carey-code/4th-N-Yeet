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
var _records: Array[ContactEvent] = []
var _ended: Array = []


func before_test() -> void:
	_engaged.clear()
	_records.clear()
	_ended.clear()
	_bus = EventsScript.new()
	_blocking = Blocking.new()
	_blocking.events = _bus
	_blocking.set_physics_process(false)
	# Pancakes off unless a test turns them on, so a block that runs out is a shed.
	_blocking.tuning = _blocking.tuning.duplicate()
	_blocking.tuning.pancake_base_chance = 0.0
	add_child(_blocking)
	_blocking.block_engaged.connect(func(b: PlayerController, d: PlayerController, s: float) -> void:
		_engaged.append([b, d, s]))
	_blocking.contact_made.connect(func(e: ContactEvent) -> void: _records.append(e))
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
	# These tests measure the base movement, not the role speed cap.
	b.mode_tuning = null
	b.events = _bus
	b.human_controlled = false
	b.set_physics_process(false)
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
	# The shared record (#554) comes with the same block.
	assert_int(_records.size()).is_equal(1)
	assert_int(_records[0].kind).is_equal(ContactEvent.Kind.BLOCK)
	assert_float(_records[0].hold_s).is_equal_approx(hold, 0.0001)
	assert_object(_records[0].actor).is_same(_engaged[0][0])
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


# --- Run plays (#382) ---

## A tuning copy for a test: pushback always (or never) wins, so rolls are certain.
func _run_tuning(shove_chance: float) -> BlockingTuning:
	var t: BlockingTuning = (load("res://data/rules/blocking_tuning.tres") as BlockingTuning).duplicate()
	t.run_pushback_base_chance = shove_chance
	t.run_pushback_min_chance = shove_chance
	t.run_pushback_max_chance = shove_chance
	# These tests are about shoves and cooldowns, not Power knockdowns.
	t.shed_power_chance = 0.0
	_blocking.tuning = t
	_blocking.run_play = true
	return t


## Steps blocking alone (the bodies stay where they are) for this many frames.
func _hold_frames(blockers: Array[PlayerController], defenders: Array[PlayerController], frames: int) -> void:
	for i in frames:
		_blocking.step(STEP, blockers, defenders, Vector3(0, 0, -20))


func test_run_tuning_is_valid_and_catches_bad_values() -> void:
	var t: BlockingTuning = (load("res://data/rules/blocking_tuning.tres") as BlockingTuning).duplicate()
	assert_array(Array(t.validate())).is_empty()
	t.run_pushback_m = -1.0
	t.run_pushback_max_chance = 1.5
	assert_int(t.validate().size()).is_greater_equal(2)


func test_pushback_chance_follows_ratings_and_stays_clamped() -> void:
	var t: BlockingTuning = load("res://data/rules/blocking_tuning.tres")
	assert_float(t.pushback_chance(60.0, 60.0)).is_equal_approx(t.run_pushback_base_chance, 0.0001)
	assert_float(t.pushback_chance(80.0, 60.0)).is_greater(t.pushback_chance(60.0, 60.0))
	assert_float(t.pushback_chance(40.0, 60.0)).is_less(t.pushback_chance(60.0, 60.0))
	# A strong rusher still wins sometimes, a strong blocker never wins every time.
	assert_float(t.pushback_chance(40.0, 99.0)).is_equal_approx(t.run_pushback_min_chance, 0.0001)
	assert_float(t.pushback_chance(99.0, 40.0)).is_equal_approx(t.run_pushback_max_chance, 0.0001)
	assert_float(t.run_pushback_min_chance).is_greater(0.0)
	assert_float(t.run_pushback_max_chance).is_less(1.0)


func test_a_run_play_block_shoves_the_defender_back_about_half_a_metre() -> void:
	var t := _run_tuning(1.0)
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	var start_z := defender.global_position.z
	var shoves := []
	_blocking.block_pushback.connect(func(b: PlayerController, d: PlayerController) -> void:
		shoves.append([b, d]))
	_hold_frames([blocker], [defender], int((t.run_pushback_s + 0.1) / STEP))
	assert_int(shoves.size()).is_equal(1)
	# Straight away from the blocker (+z here, the ball is at -z).
	assert_float(defender.global_position.z - start_z).is_equal_approx(t.run_pushback_m, 0.05)
	assert_float(defender.global_position.x).is_equal_approx(0.0, 0.001)


func test_a_pass_play_block_never_shoves() -> void:
	var t := _run_tuning(1.0)
	_blocking.run_play = false
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	var start_z := defender.global_position.z
	var shoves := []
	_blocking.block_pushback.connect(func(_b: PlayerController, _d: PlayerController) -> void:
		shoves.append(1))
	_hold_frames([blocker], [defender], int((t.run_pushback_s + 0.2) / STEP))
	assert_int(shoves.size()).is_equal(0)
	assert_float(defender.global_position.z).is_equal_approx(start_z, 0.0001)


func test_a_lost_pushback_roll_does_not_move_the_defender() -> void:
	var t := _run_tuning(0.0)
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	var start_z := defender.global_position.z
	_hold_frames([blocker], [defender], int((t.run_pushback_s + 0.2) / STEP))
	assert_bool(_blocking.is_held(defender)).is_true()
	assert_float(defender.global_position.z).is_equal_approx(start_z, 0.0001)


func test_the_same_blocker_waits_the_reblock_cooldown_but_another_can_pick_the_defender_up() -> void:
	var t := _run_tuning(0.0)
	var first := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	# Shed: the default-rated hold is base_hold_s.
	_hold_frames([first], [defender], int(t.base_hold_s / STEP) + 2)
	assert_int(_ended.size()).is_equal(1)
	assert_bool(_ended[0][2]).is_true()
	assert_bool(_blocking.is_held(defender)).is_false()
	# Past the blocker's own recovery (0.4 s) but inside the pair cooldown (0.6 s): still free.
	_hold_frames([first], [defender], int(0.5 / STEP))
	assert_bool(_blocking.is_held(defender)).is_false()
	# After the pair cooldown the same blocker can block him again.
	_hold_frames([first], [defender], int(0.2 / STEP))
	assert_bool(_blocking.is_held(defender)).is_true()
	assert_object(_blocking.blocker_of(defender)).is_same(first)


func test_a_second_blocker_picks_up_a_shed_defender_after_the_short_run_cooldown() -> void:
	var t := _run_tuning(0.0)
	var first := _body(0.0)
	var second := _body(0.0, 0.6)
	var defender := _body(CONTACT_M + 0.1, 0.0)
	var blockers: Array[PlayerController] = [first, second]
	var defenders: Array[PlayerController] = [defender]
	_hold_frames(blockers, defenders, int(t.base_hold_s / STEP) + 2)
	assert_int(_ended.size()).is_equal(1)
	var first_blocker: PlayerController = _ended[0][0]
	var other := second if first_blocker == first else first
	# Inside run_shed_cooldown_s nobody picks him up; right after, the other blocker does.
	_hold_frames(blockers, defenders, int((t.run_shed_cooldown_s + 0.1) / STEP))
	assert_bool(_blocking.is_held(defender)).is_true()
	assert_object(_blocking.blocker_of(defender)).is_same(other)


func _run_play_driver(play_file: String) -> AIOffenseDriver:
	var driver := AIOffenseDriver.new()
	driver.active = true
	driver.play = load("res://data/plays/offense/".path_join(play_file))
	_nodes.append(driver)
	add_child(driver)
	return driver


## Review of #401: a QB run (QB Draw has no CARRY assignment) is a run play too,
## and a pass play is not.
func test_is_run_play_follows_the_play_category_not_the_carry_role() -> void:
	for file_name: String in ["inside_zone.tres", "qb_draw.tres", "toss_sweep.tres"]:
		_blocking.offense_drivers = [_run_play_driver(file_name)]
		assert_bool(_blocking.is_run_play(0)).override_failure_message(file_name).is_true()
	_blocking.offense_drivers = [_run_play_driver("curl_flat.tres")]
	assert_bool(_blocking.is_run_play(0)).is_false()
	assert_bool(_blocking.is_run_play(1)).is_false()


# --- Pass-rush sheds (issue #393) ---

## An always-active Yeet Meter, whatever the team.
class ActiveYeet extends YeetMeter:
	func is_active(_team: int) -> bool:
		return true


func _shed_tuning(power_chance: float, yeet_bonus := 0.0) -> BlockingTuning:
	var t: BlockingTuning = (load("res://data/rules/blocking_tuning.tres") as BlockingTuning).duplicate()
	t.shed_power_chance = power_chance
	t.shed_power_yeet_bonus = yeet_bonus
	t.pancake_base_chance = 0.0
	_blocking.tuning = t
	return t


## Runs one default-rated block to its shed and returns the shed_move events.
func _shed_once(blocker: PlayerController, defender: PlayerController) -> Array:
	var moves: Array = []
	_blocking.shed_move.connect(func(b: PlayerController, d: PlayerController, m: int, k: bool) -> void:
		moves.append([b, d, m, k]))
	_hold_frames([blocker], [defender], int(_blocking.tuning.base_hold_s / STEP) + 2)
	return moves


func test_shed_tuning_is_valid_and_catches_bad_values() -> void:
	var t: BlockingTuning = (load("res://data/rules/blocking_tuning.tres") as BlockingTuning).duplicate()
	assert_array(Array(t.validate())).is_empty()
	t.shed_power_chance = 1.5
	t.shed_swim_weight = 0.0
	t.shed_rip_weight = 0.0
	t.downed_speed_scale = 2.0
	assert_int(t.validate().size()).is_greater_equal(3)


func test_a_power_shed_knocks_the_blocker_down_and_he_gets_up() -> void:
	_shed_tuning(1.0)
	_blocking.tuning.power_down_s = 0.5
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	var downed: Array = []
	var ups: Array = []
	_blocking.blocker_downed.connect(func(b: PlayerController) -> void: downed.append(b))
	_blocking.blocker_up.connect(func(b: PlayerController) -> void: ups.append(b))
	var moves := _shed_once(blocker, defender)
	assert_int(moves.size()).is_equal(1)
	assert_int(moves[0][2]).is_equal(Blocking.ShedMove.POWER)
	assert_bool(moves[0][3]).is_true()
	assert_bool(_blocking.is_downed(blocker)).is_true()
	assert_int(downed.size()).is_equal(1)
	# On the ground he cannot move or take on a defender.
	_blocking.step(STEP, [blocker], [defender], Vector3(0, 0, -20))
	assert_float(blocker.movement.hold_scale).is_equal(_blocking.tuning.downed_speed_scale)
	_hold_frames([blocker], [defender], int(0.3 / STEP))
	assert_bool(_blocking.is_downed(blocker)).is_true()
	assert_bool(_blocking.is_blocking(blocker)).is_false()
	assert_int(ups.size()).is_equal(0)
	_hold_frames([blocker], [defender], int(0.4 / STEP))
	assert_bool(_blocking.is_downed(blocker)).is_false()
	assert_int(ups.size()).is_equal(1)


func test_a_pancake_puts_the_defender_down_and_he_gets_up() -> void:
	var t := _shed_tuning(0.0)
	t.pancake_base_chance = 1.0
	t.pancake_max_chance = 1.0
	t.pancake_down_s = 0.5
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	var pancakes: Array = []
	var ups: Array = []
	_blocking.defender_pancaked.connect(func(b: PlayerController, d: PlayerController) -> void:
		pancakes.append([b, d]))
	_blocking.defender_up.connect(func(d: PlayerController) -> void: ups.append(d))
	var moves := _shed_once(blocker, defender)
	# The blocker won: no shed move, the defender is down and cannot tackle or be blocked.
	assert_int(moves.size()).is_equal(0)
	assert_int(pancakes.size()).is_equal(1)
	assert_bool(_blocking.is_downed(defender)).is_true()
	assert_bool(_blocking.is_downed(blocker)).is_false()
	assert_bool(_blocking.is_held(defender)).is_false()
	assert_bool(_blocking.blocks_tackle(defender, blocker)).is_true()
	assert_float(defender.movement.hold_scale).is_equal(t.downed_speed_scale)
	_hold_frames([blocker], [defender], int(0.5 / STEP) + 2)
	assert_bool(_blocking.is_downed(defender)).is_false()
	assert_int(ups.size()).is_equal(1)


func test_pancake_chance_follows_the_ratings_and_the_meter() -> void:
	var t: BlockingTuning = (load("res://data/rules/blocking_tuning.tres") as BlockingTuning).duplicate()
	assert_float(t.pancake_chance(60.0, 60.0)).is_equal_approx(t.pancake_base_chance, 0.0001)
	assert_float(t.pancake_chance(80.0, 60.0)).is_greater(t.pancake_chance(60.0, 60.0))
	assert_float(t.pancake_chance(60.0, 60.0, true)).is_greater(t.pancake_chance(60.0, 60.0))
	assert_float(t.pancake_chance(99.0, 1.0, true)).is_equal(t.pancake_max_chance)
	t.pancake_base_chance = 0.0
	assert_float(t.pancake_chance(99.0, 1.0, true)).is_equal(0.0)


func test_no_power_chance_means_swim_or_rip_and_nobody_goes_down() -> void:
	_shed_tuning(0.0)
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	var moves := _shed_once(blocker, defender)
	assert_int(moves.size()).is_equal(1)
	assert_bool(moves[0][2] in [Blocking.ShedMove.SWIM, Blocking.ShedMove.RIP]).is_true()
	assert_bool(moves[0][3]).is_false()
	assert_bool(_blocking.is_downed(blocker)).is_false()


func test_the_weights_pick_swim_or_rip() -> void:
	for swim_only: bool in [true, false]:
		var t := _shed_tuning(0.0)
		t.shed_swim_weight = 1.0 if swim_only else 0.0
		t.shed_rip_weight = 0.0 if swim_only else 1.0
		var blocker := _body(0.0, 5.0 if swim_only else 9.0)
		var defender := _body(CONTACT_M + 0.1, 5.0 if swim_only else 9.0)
		var moves := _shed_once(blocker, defender)
		assert_int(moves[0][2]).is_equal(Blocking.ShedMove.SWIM if swim_only else Blocking.ShedMove.RIP)
		_blocking.release_all()


func test_an_active_yeet_meter_makes_power_likelier() -> void:
	_shed_tuning(0.0, 1.0)
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	var plain := _shed_once(blocker, defender)
	assert_int(plain[0][2]).is_not_equal(Blocking.ShedMove.POWER)
	_blocking.release_all()
	_blocking.yeet = ActiveYeet.new()
	var blocker2 := _body(0.0, 6.0)
	var defender2 := _body(CONTACT_M + 0.1, 6.0)
	var boosted := _shed_once(blocker2, defender2)
	assert_int(boosted[1][2] if boosted.size() > 1 else boosted[0][2]).is_equal(Blocking.ShedMove.POWER)


func test_a_seeded_game_rolls_the_same_sheds_and_the_shove_rng_is_untouched() -> void:
	var picks: Array = []
	for run in 2:
		_blocking.seed_rng(11)
		_shed_tuning(0.5)
		var seq: Array = []
		for i in 6:
			var blocker := _body(0.0, 20.0 + i * 3.0 + run * 40.0)
			var defender := _body(CONTACT_M + 0.1, 20.0 + i * 3.0 + run * 40.0)
			_blocking.release_all()
			seq.append(_shed_once(blocker, defender).back()[2])
		picks.append(seq)
	assert_array(picks[0]).is_equal(picks[1])
	# The shove generator did not move: it is where a fresh one with the same seed is.
	var fresh := RandomNumberGenerator.new()
	fresh.seed = 11
	_blocking.seed_rng(11)
	_blocking.shed_rng.randf()
	assert_int(_blocking.rng.randi()).is_equal(fresh.randi())


func test_leaving_live_stands_a_downed_blocker_up() -> void:
	_shed_tuning(1.0)
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	_shed_once(blocker, defender)
	assert_bool(_blocking.is_downed(blocker)).is_true()
	var ups: Array = []
	_blocking.blocker_up.connect(func(b: PlayerController) -> void: ups.append(b))
	_bus.match_phase_changed.emit(Phase.WHISTLE, Phase.LIVE, false)
	assert_bool(_blocking.is_downed(blocker)).is_false()
	assert_int(ups.size()).is_equal(1)
	assert_float(blocker.movement.hold_scale).is_equal(1.0)


# --- Sustained run drive (issue #415) ---

func test_run_drive_tuning_validates_and_catches_negative() -> void:
	var t: BlockingTuning = (load("res://data/rules/blocking_tuning.tres") as BlockingTuning).duplicate()
	assert_float(t.run_drive_mps).is_greater(0.0)
	assert_array(Array(t.validate())).is_empty()
	t.run_drive_mps = -0.1
	assert_int(t.validate().size()).is_greater_equal(1)


func test_run_block_sustained_drive_pushes_defender_back_without_breaking_hold() -> void:
	# These bodies have no collision shapes, so nothing stops the blocker walking
	# through the defender. How far he got depended on the real frame time (move_and_slide
	# outside a physics frame), so on a slow runner he overshot release_range_m and the
	# hold broke. Keep him behind the defender, as the capsules would in a match.
	var t := _run_tuning(0.0)
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	blocker.move_command = Vector3(0, 0, 1)
	var start_z := defender.global_position.z
	var blockers: Array[PlayerController] = [blocker]
	var defenders: Array[PlayerController] = [defender]
	for i in 30:
		_blocking.step(STEP, blockers, defenders, Vector3(0, 0, -20))
		blocker.physics_step(STEP)
		blocker.global_position.y = 0.0
		# Bare test bodies have no collision shapes; keep the blocker behind the defender's capsule.
		blocker.global_position.z = minf(blocker.global_position.z, defender.global_position.z - CONTACT_M)
	assert_bool(_blocking.is_held(defender)).is_true()
	assert_float(defender.global_position.z - start_z).is_greater(0.3)

	# Pass play does not drive the defender back.
	_blocking.release_all()
	_blocking.run_play = false
	var pass_blocker := _body(0.0, 10.0)
	var pass_defender := _body(CONTACT_M + 0.1, 10.0)
	pass_blocker.move_command = Vector3(0, 0, 1)
	var pass_start_z := pass_defender.global_position.z
	_hold_frames([pass_blocker], [pass_defender], 20)
	assert_bool(_blocking.is_held(pass_defender)).is_true()
	assert_float(pass_defender.global_position.z).is_equal_approx(pass_start_z, 0.0001)


func test_blocker_ai_reaches_tackle_or_block_and_drive_dir_at_capsule_contact() -> void:
	var capsule_scene := preload("res://scenes/match/player_capsule.tscn")
	var arena: ArenaData = load("res://data/arenas/capsule_7v7.tres")
	var ai_tuning: OffenseAITuning = load("res://data/difficulty/offense_ai_default.tres")
	var blocker := capsule_scene.instantiate() as PlayerController
	var defender := capsule_scene.instantiate() as PlayerController
	blocker.mode_tuning = null
	defender.mode_tuning = null
	for b: PlayerController in [blocker, defender]:
		b.events = _bus
		b.human_controlled = false
		add_child(b)
		_nodes.append(b)
	blocker.global_position = Vector3(0.0, 0.0, 0.0)
	defender.global_position = Vector3(0.0, 0.0, 1.5)
	await get_tree().physics_frame

	var brain := BlockerAI.new()
	brain.role = &"C"
	brain.speed_yd_s = ai_tuning.default_player_speed_yd_s
	var ctx := OffenseContext.new()
	ctx.is_run_play = true
	ctx.attack_dir = 1
	ctx.field_length_yd = arena.field_length_yd
	ctx.end_zone_depth_yd = arena.end_zone_depth_yd
	ctx.half_width_yd = arena.field_width_yd / 2.0 + arena.apron_yd
	ctx.qb_position_yd = LiveBallPort.world_to_yd(Vector3(0.0, 0.0, -5.0), arena)

	var reached_contact := false
	for i in 45:
		brain.position_yd = LiveBallPort.world_to_yd(blocker.global_position, arena)
		ctx.defender_positions = [LiveBallPort.world_to_yd(defender.global_position, arena)]
		BlockerAI.steer_block(brain, STEP, ctx, ai_tuning)
		var amount := brain.velocity_yd.length() / brain.speed_yd_s if brain.speed_yd_s > 0.0 else 0.0
		var dir := brain.velocity_yd.normalized() * minf(amount, 1.0) if brain.velocity_yd.length_squared() > 0.0 else Vector2.ZERO
		blocker.move_command = LiveBallPort.yd_dir_to_world(dir)
		blocker.physics_step(STEP)
		defender.physics_step(STEP)
		blocker.global_position.y = 0.0
		defender.global_position.y = 0.0
		if brain.state == PlayerBrain.State.TACKLE_OR_BLOCK:
			reached_contact = true
			break
	var dist_m := Vector2(blocker.global_position.x - defender.global_position.x,
			blocker.global_position.z - defender.global_position.z).length()
	assert_bool(reached_contact).is_true()
	assert_float(dist_m).is_greater_equal(CONTACT_M - 0.02)
	assert_float(brain.velocity_yd.y * float(ctx.attack_dir)).is_greater(0.0)
	assert_float(brain.velocity_yd.length()).is_greater(0.0)


# --- Escort blocking on style runs (#481) ---

func test_is_carrier_styling_detects_style_run_taunt_and_style_moves() -> void:
	var carrier := _body(0.0)
	assert_bool(Blocking.is_carrier_styling(null)).is_false()
	assert_bool(Blocking.is_carrier_styling(carrier)).is_false()
	carrier._style_run = true
	assert_bool(Blocking.is_carrier_styling(carrier)).is_true()
	carrier._style_run = false
	carrier.carrier_moves.start_taunt()
	assert_bool(Blocking.is_carrier_styling(carrier)).is_true()
	carrier.carrier_moves.reset()
	carrier.carrier_moves.start_spin(Vector3(0, 0, 8), true)
	assert_bool(Blocking.is_carrier_styling(carrier)).is_true()


func test_escort_blocking_prioritizes_pursuit_defender_closest_to_styling_carrier() -> void:
	var carrier := _body(0.0, 0.0)
	carrier._style_run = true
	var blocker := _body(-0.5, 0.0)
	# Two defenders within blocker's engage range: far_from_carrier is closer to blocker,
	# but pursuit_threat is right next to the styling carrier.
	var far_from_carrier := _body(-1.0, 0.4)
	var pursuit_threat := _body(-0.1, 0.6)
	var blockers: Array[PlayerController] = [blocker]
	var defenders: Array[PlayerController] = [far_from_carrier, pursuit_threat]
	_blocking.step(STEP, blockers, defenders, carrier.global_position, carrier)
	assert_bool(_blocking.is_held(pursuit_threat)).is_true()
	assert_bool(_blocking.is_held(far_from_carrier)).is_false()


func test_blocker_ai_peels_back_to_escort_nearest_pursuit_defender_when_styling() -> void:
	var ai_tuning: OffenseAITuning = load("res://data/difficulty/offense_ai_default.tres")
	var brain := BlockerAI.new()
	brain.role = &"WR1"
	brain.position_yd = Vector2(0.0, 20.0)
	brain.speed_yd_s = ai_tuning.default_player_speed_yd_s
	var ctx := OffenseContext.new()
	ctx.attack_dir = 1
	ctx.los_yd = 10.0
	ctx.ball_carrier_role = &"RB"
	ctx.carrier_is_styling = true
	ctx.offense_positions[&"RB"] = Vector2(0.0, 15.0)
	# Pursuit defender is outside normal local zone radius from WR1, chasing RB from behind.
	var pursuit := Vector2(0.0, 11.0)
	ctx.defender_positions = [pursuit, Vector2(15.0, 30.0)]
	var target := BlockerAI.steer_block(brain, STEP, ctx, ai_tuning)
	assert_vector(target).is_equal(pursuit)
	# Blocker moves toward the pursuit defender (peeling back) rather than idling forward.
	assert_float(brain.velocity_yd.y).is_less(0.0)


func test_receiver_ai_pivots_to_escort_block_during_carrier_style_run() -> void:
	var ai_tuning: OffenseAITuning = load("res://data/difficulty/offense_ai_default.tres")
	var rec := ReceiverAI.new()
	rec.role = &"WR2"
	rec.position_yd = Vector2(4.0, 12.0)
	rec.speed_yd_s = ai_tuning.default_player_speed_yd_s
	rec.waypoints_yd = PackedVector2Array([Vector2(4.0, 25.0)])
	var ctx := OffenseContext.new()
	ctx.attack_dir = 1
	ctx.los_yd = 10.0
	ctx.ball_carrier_role = &"QB"
	ctx.carrier_is_styling = true
	# Carrier is still behind the LOS, yet styling: receiver should pivot to escort-block.
	ctx.offense_positions[&"QB"] = Vector2(0.0, 8.0)
	var pursuit := Vector2(1.0, 6.0)
	ctx.defender_positions = [pursuit]
	rec.step_receiver(STEP, ctx, ai_tuning)
	assert_bool(rec.pivoted_to_block).is_true()
	assert_vector(rec.target_rusher_yd).is_equal(pursuit)


# --- Facing and closing (issue #732) ---

func test_an_engaged_pair_is_marked_as_partners_until_the_block_ends() -> void:
	var blocker := _body(0.0)
	var defender := _body(1.0)
	_frame(blocker, defender)
	assert_object(blocker.lock_partner).is_same(defender)
	assert_object(defender.lock_partner).is_same(blocker)
	_blocking.release_all()
	assert_object(blocker.lock_partner).is_null()
	assert_object(defender.lock_partner).is_null()


func test_a_locked_body_turns_to_its_partner_unless_a_human_pulls_away() -> void:
	var blocker := _body(0.0)
	var defender := _body(1.0)
	blocker.lock_partner = defender
	# The defender is straight ahead (+Z, yaw 0), so a body running -Z still faces him.
	assert_float(blocker._lock_facing_yaw(Vector3.ZERO)).is_equal_approx(0.0, 0.001)
	assert_float(blocker._lock_facing_yaw(Vector3(0, 0, -3))).is_equal_approx(0.0, 0.001)
	blocker.human_controlled = true
	assert_bool(is_nan(blocker._lock_facing_yaw(Vector3(0, 0, -3)))).is_true()


func test_a_blocker_slides_in_on_a_defender_who_is_out_past_the_gap() -> void:
	var blocker := _body(0.0)
	var defender := _body(1.0)
	var blockers: Array[PlayerController] = [blocker]
	var defenders: Array[PlayerController] = [defender]
	for i in 30:
		_blocking.step(STEP, blockers, defenders, Vector3(0, 0, -20))
	assert_float(defender.global_position.z - blocker.global_position.z) \
			.is_equal_approx(_blocking.tuning.lockup_gap_m, 0.02)


class OneTeamYeet extends YeetMeter:
	var hot := 1

	func is_active(team: int) -> bool:
		return team == hot


func test_a_yeet_mode_defender_sheds_blocks_fast_unless_the_blocker_is_hot_too() -> void:
	var t: BlockingTuning = load("res://data/rules/blocking_tuning.tres")
	assert_float(t.yeet_defender_hold_scale).is_less(1.0)
	var blocker := _body(0.0)
	var defender := _body(CONTACT_M + 0.1)
	_blocking.rosters = [[blocker], [defender]]
	var cold := _blocking.hold_seconds_for(blocker, defender)
	var yeet := OneTeamYeet.new()
	_blocking.yeet = yeet
	assert_float(_blocking.hold_seconds_for(blocker, defender)) \
			.is_equal_approx(cold * _blocking.tuning.yeet_defender_hold_scale, 0.0001)
	yeet.hot = 0
	assert_float(_blocking.hold_seconds_for(blocker, defender)).is_equal_approx(cold, 0.0001)


# --- Chip shove (Haymaker) ---

func test_a_rusher_slipping_past_a_free_blocker_is_shoved_aside() -> void:
	var t := _blocking.tuning
	assert_float(t.chip_range_m).is_greater(t.engage_range_m)
	var blocker := _body(0.0)
	# Just past the blocker's shoulder, outside lock-up range: no block, a chip.
	var defender := _body(-0.3, 1.2)
	var pushes: Array = []
	_blocking.block_pushback.connect(func(b: PlayerController, d: PlayerController) -> void:
		pushes.append([b, d]))
	var start_x := defender.global_position.x
	for i in int(t.chip_shove_s / STEP) + 2:
		_blocking.step(STEP, [blocker] as Array[PlayerController], [defender] as Array[PlayerController],
				Vector3(0, 0, -20))
	assert_bool(_blocking.is_held(defender)).is_false()
	assert_int(pushes.size()).is_equal(1)
	assert_object(pushes[0][1]).is_same(defender)
	# Sideways, away from the blocker, by the chip distance.
	assert_float(defender.global_position.x - start_x).is_equal_approx(t.chip_shove_m, 0.05)


func test_a_rusher_coming_head_on_is_locked_up_not_chipped() -> void:
	var blocker := _body(0.0)
	var defender := _body(1.3)
	var pushes: Array = []
	_blocking.block_pushback.connect(func(b: PlayerController, d: PlayerController) -> void:
		pushes.append(d))
	_blocking.step(STEP, [blocker] as Array[PlayerController], [defender] as Array[PlayerController],
			Vector3(0, 0, -20))
	assert_int(pushes.size()).is_equal(0)


func test_chip_direction_is_across_the_line_to_the_ball_away_from_the_blocker() -> void:
	var dir := Blocking.chip_direction(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, -20))
	assert_float(dir.x).is_greater(0.9)
	dir = Blocking.chip_direction(Vector3(0, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, -20))
	assert_float(dir.x).is_less(-0.9)
