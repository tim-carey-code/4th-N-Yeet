# When an AI ball carrier juke, spins or trucks (issue #179, docs/gdd/07 "Move
# usage by AI carriers"). One per offense driver. Every
# OffenseAITuning.carrier_move_interval_s, with a defender inside
# carrier_move_trigger_yd, the carrier rolls carrier_move_chance (set from the
# difficulty level) and then presses a move on its PlayerController commands.
# Normal usage picks juke, spin or truck by the tuning weights. Smart usage
# (Legend) picks the move with the best base evade chance against the tackle
# the defender is about to try, so it "counters your tackle":
# - defender with turbo held and in wrap range: a big hit,
# - defender beyond wrap range: a dive tackle,
# - otherwise a wrap.
# The move itself, its cooldown and what it beats are CarrierMoves' job; the
# human's carrier is never touched.
class_name CarrierMoveAI
extends RefCounted

enum Move { NONE, JUKE, SPIN, TRUCK }

var rng := RandomNumberGenerator.new()

var _cooldown := 0.0
var _last_carrier: PlayerController = null


## A new play: forget the last carrier and decide again right away.
func reset() -> void:
	_cooldown = 0.0
	_last_carrier = null


## The move with the best base evade chance against this tackle kind
## (Tackle.Attempt). The truck needs turbo (can_truck).
static func counter_move(moves: CarrierMoveTuning, attempt: int, can_truck: bool) -> Move:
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
	var total := tuning.carrier_move_juke_weight + tuning.carrier_move_spin_weight + tuning.carrier_move_truck_weight
	if total <= 0.0:
		return Move.NONE
	var at := roll * total
	if at < tuning.carrier_move_juke_weight:
		return Move.JUKE
	if at < tuning.carrier_move_juke_weight + tuning.carrier_move_spin_weight:
		return Move.SPIN
	return Move.TRUCK


## One physics frame for the carrier. Releases last frame's buttons, then maybe
## presses a move. Returns the move pressed, or NONE. A carrier the human
## controls is left alone.
func step(delta: float, carrier: PlayerController, defenders: Array[PlayerController],
		tuning: OffenseAITuning, defense: DefenseAITuning) -> Move:
	if carrier == null or carrier.human_controlled:
		return Move.NONE
	release(carrier)
	if carrier != _last_carrier:
		_last_carrier = carrier
		_cooldown = tuning.carrier_move_interval_s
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
		move = counter_move(carrier.carrier_tuning, attempt, can_truck)
	else:
		move = weighted_move(tuning, rng.randf())
		if move == Move.TRUCK and not can_truck:
			move = Move.JUKE
	press(carrier, move, near)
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


## Lets go of every button this brain may have pressed.
func release(carrier: PlayerController) -> void:
	carrier.juke_command = 0
	carrier.spin_command = false
	if carrier.stiff_arm_command:
		carrier.stiff_arm_command = false
		carrier.turbo_command = false


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
