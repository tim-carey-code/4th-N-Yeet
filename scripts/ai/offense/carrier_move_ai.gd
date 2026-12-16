# When an AI ball carrier jukes, spins, stiff arms, trucks or hurdles (issue #179,
# docs/gdd/07 "Move usage by AI carriers"). One per offense driver. Every
# OffenseAITuning.carrier_move_interval_s, with a defender inside
# carrier_move_trigger_yd, the carrier rolls carrier_move_chance (set from the
# difficulty level) and then presses a move on its PlayerController commands.
# Normal usage picks juke, spin, truck, stiff arm or hurdle by the tuning weights.
# A move may be the style version (carrier_move_style_chance), and a carrier with
# open field ahead may style-run it on turbo (carrier_style_run_chance). Smart usage
# (Legend) picks the move with the best base evade chance against the tackle
# the defender is about to try, so it "counters your tackle":
# - defender with turbo held and in wrap range: a big hit,
# - defender beyond wrap range: a dive tackle,
# - otherwise a wrap.
# The move itself, its cooldown and what it beats are CarrierMoves' job; the
# human's carrier is never touched.
class_name CarrierMoveAI
extends RefCounted

enum Move { NONE, JUKE, SPIN, TRUCK, STIFF_ARM, HURDLE }

var rng := RandomNumberGenerator.new()

var _cooldown := 0.0
var _last_carrier: PlayerController = null
## This carry's style run: rolled once a carry, then on while the field ahead is clear.
var _style_run_rolled := false
var _style_run_wanted := false
var _style_running := false


## A new play: forget the last carrier and decide again right away.
func reset() -> void:
	_end_style_run()
	_cooldown = 0.0
	_last_carrier = null
	_style_run_rolled = false
	_style_run_wanted = false
	_style_running = false


## The move with the best base evade chance against this tackle kind
## (Tackle.Attempt). The truck needs turbo (can_truck). With all_moves the stiff arm
## and the hurdle are in the running too.
static func counter_move(moves: CarrierMoveTuning, attempt: int, can_truck: bool,
		all_moves := false) -> Move:
	var best := Move.JUKE
	var best_chance := moves.juke_evade_chance
	var spin := moves.spin_evade_chance_wrap
	if attempt == Tackle.Attempt.BIG_HIT:
		spin = moves.spin_evade_chance_big_hit
	elif attempt == Tackle.Attempt.DIVE:
		spin = moves.spin_evade_chance_dive
	if spin > best_chance:
		best = Move.SPIN
		best_chance = spin
	if can_truck:
		var truck := moves.truck_evade_chance
		if attempt == Tackle.Attempt.BIG_HIT:
			truck *= moves.truck_big_hit_scale
		if truck > best_chance:
			best = Move.TRUCK
			best_chance = truck
	if all_moves:
		var arm := moves.stiff_arm_evade_chance_wrap
		var hurdle := moves.hurdle_evade_chance_wrap
		if attempt == Tackle.Attempt.BIG_HIT:
			arm = moves.stiff_arm_evade_chance_big_hit
			hurdle = moves.hurdle_evade_chance_big_hit
		elif attempt == Tackle.Attempt.DIVE:
			arm = moves.stiff_arm_evade_chance_dive
			hurdle = moves.hurdle_evade_chance_dive
		if arm > best_chance:
			best = Move.STIFF_ARM
			best_chance = arm
		if hurdle > best_chance:
			best = Move.HURDLE
	return best


## The tackle a defender at this distance (yards) is about to try.
static func expected_attempt(distance_yd: float, defender_turbo: bool, defense: DefenseAITuning) -> int:
	if defense == null:
		return Tackle.Attempt.WRAP
	if distance_yd > defense.wrap_range_yd:
		return Tackle.Attempt.DIVE
	return Tackle.Attempt.BIG_HIT if defender_turbo else Tackle.Attempt.WRAP


## Picks by the tuning weights; roll is 0..1 (a random number in play).
static func weighted_move(tuning: OffenseAITuning, roll: float) -> Move:
	var weights := [tuning.carrier_move_juke_weight, tuning.carrier_move_spin_weight,
			tuning.carrier_move_truck_weight, tuning.carrier_move_stiff_arm_weight,
			tuning.carrier_move_hurdle_weight]
	var moves := [Move.JUKE, Move.SPIN, Move.TRUCK, Move.STIFF_ARM, Move.HURDLE]
	var total := 0.0
	for w: float in weights:
		total += w
	if total <= 0.0:
		return Move.NONE
	var at := roll * total
	var last := Move.NONE
	for i in weights.size():
		if weights[i] <= 0.0:
			continue
		last = moves[i]
		if at < weights[i]:
			return moves[i]
		at -= weights[i]
	return last


## One physics frame for the carrier. Releases last frame's buttons, then maybe
## presses a move. Returns the move pressed, or NONE. A carrier the human
## controls is left alone.
func step(delta: float, carrier: PlayerController, defenders: Array[PlayerController],
		tuning: OffenseAITuning, defense: DefenseAITuning) -> Move:
	if carrier != _last_carrier:
		_end_style_run()
	if carrier == null or carrier.human_controlled:
		return Move.NONE
	release(carrier)
	if carrier != _last_carrier:
		_last_carrier = carrier
		_cooldown = tuning.carrier_move_interval_s
		_style_run_rolled = false
		_style_run_wanted = false
	_step_style_run(carrier, defenders, tuning)
	if tuning.carrier_move_chance <= 0.0:
		return Move.NONE
	_cooldown -= delta
	if _cooldown > 0.0:
		return Move.NONE
	var near: PlayerController = null
	var near_m := tuning.carrier_move_trigger_yd * ArenaData.YARDS_TO_METERS
	for d in defenders:
		if d == null or not is_instance_valid(d):
			continue
		var dist := _flat(d.global_position - carrier.global_position).length()
		if dist < near_m:
			near_m = dist
			near = d
	if near == null:
		return Move.NONE
	_cooldown = tuning.carrier_move_interval_s
	if rng.randf() >= tuning.carrier_move_chance:
		return Move.NONE
	var can_truck := carrier.movement != null and carrier.movement.turbo > 0.0
	var move := Move.NONE
	if tuning.carrier_move_smart:
		var attempt := expected_attempt(near_m / ArenaData.YARDS_TO_METERS,
				near.turbo_command if not near.human_controlled else near.read_turbo_input(), defense)
		move = counter_move(carrier.carrier_tuning, attempt, can_truck, true)
	else:
		move = weighted_move(tuning, rng.randf())
		if move == Move.TRUCK and not can_truck:
			move = Move.STIFF_ARM if tuning.carrier_move_stiff_arm_weight > 0.0 else Move.JUKE
	press(carrier, move, near)
	if tuning.carrier_move_style_chance > 0.0 and rng.randf() < tuning.carrier_move_style_chance:
		carrier.style_command = true
	return move


## Presses the buttons for a move on the carrier's commands.
func press(carrier: PlayerController, move: Move, threat: PlayerController) -> void:
	match move:
		Move.JUKE:
			var right := CarrierMoves.right_of(carrier.velocity)
			var side := _flat(threat.global_position - carrier.global_position)
			# Step away from the defender.
			carrier.juke_command = -1 if right.dot(side) > 0.0 else 1
		Move.SPIN:
			carrier.spin_command = true
		Move.TRUCK:
			carrier.turbo_command = true
			carrier.stiff_arm_command = true
		Move.STIFF_ARM:
			carrier.stiff_arm_command = true
		Move.HURDLE:
			carrier.jump_command = true


## Lets go of every button this brain may have pressed.
func release(carrier: PlayerController) -> void:
	carrier.juke_command = 0
	carrier.spin_command = false
	carrier.jump_command = false
	if not _style_running:
		carrier.style_command = false
	if carrier.stiff_arm_command:
		carrier.stiff_arm_command = false
		if not _style_running:
			carrier.turbo_command = false


## Lets go of the last carrier's style run buttons (a new carrier, or none).
func _end_style_run() -> void:
	if _style_running and _last_carrier != null and is_instance_valid(_last_carrier):
		_last_carrier.style_command = false
		_last_carrier.turbo_command = false
	_style_running = false


## The style run (#394, turbo + style on the run): rolled once a carry; on while
## nobody is within carrier_style_run_clear_yd of him, off (buttons let go) after.
func _step_style_run(carrier: PlayerController, defenders: Array[PlayerController],
		tuning: OffenseAITuning) -> void:
	if not _style_run_rolled:
		_style_run_rolled = true
		_style_run_wanted = tuning.carrier_style_run_chance > 0.0 \
				and rng.randf() < tuning.carrier_style_run_chance
	var clear := false
	if _style_run_wanted and carrier.movement != null and carrier.movement.turbo > 0.0:
		clear = true
		var clear_m := tuning.carrier_style_run_clear_yd * ArenaData.YARDS_TO_METERS
		for d in defenders:
			if d != null and is_instance_valid(d) \
					and _flat(d.global_position - carrier.global_position).length() < clear_m:
				clear = false
				break
	if clear == _style_running:
		return
	_style_running = clear
	carrier.style_command = clear
	carrier.turbo_command = clear


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
