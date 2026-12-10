# Tackle contest and down-by-contact resolver (issue #21, docs/gdd/03, 04, 05).
#
# Tackles are resolved by rules, not physics: momentum (mass x speed) plus
# ratings pick broken tackle, stumble, wrap or big hit from data-driven odds
# using an injected RNG. Also enforces the wall-pin rule: a carrier pinned
# against a wall by a defender for tuning.wall_pin_duration_s (1 s) is down.
#
# Down-by-contact outcomes (WRAP, BIG_HIT, WALL_PIN) emit carrier_down and ask
# MatchStateMachine for the whistle via Events.match_play_ended.
class_name Tackle
extends Node

## Emitted whenever a live tackle attempt starts (before outcome resolution,
## #288). For defender tackle/big-hit/dive lunge animations.
signal tackle_attempted(carrier: Node3D, tackler: Node3D, attempt: int)
## Emitted whenever a live strip swipe starts (#288). For defender strip motion.
signal strip_attempted(carrier: Node3D, tackler: Node3D)
## Emitted whenever a contact contest resolves during LIVE play.
signal tackle_resolved(carrier: Node3D, tackler: Node3D, outcome: int)
## Emitted when a wall pin reaches tuning.wall_pin_duration_s.
signal wall_pinned(carrier: Node3D, defender: Node3D)
## Emitted when a tackle or wall pin marks the carrier down (before whistle).
signal carrier_down(carrier: Node3D, outcome: int)
## A carrier move made the tackler whiff (juke, spin, stiff arm, hurdle or
## truck); `move` is CarrierMoves.State. For the shove, the SFX and the HUD.
signal move_beat_tackle(carrier: Node3D, tackler: Node3D, move: int)
## A style stiff arm beat the tackler and tossed them aside (#391).
signal tackler_tossed(carrier: Node3D, tackler: Node3D)

## A wall jump's i-frames made the tackler whiff (issue #277, the wall juke).
signal wall_iframes_beat_tackle(carrier: Node3D, tackler: Node3D)

## A tackle or a strip knocked the ball loose; the match turns it into a fumble.
## velocity is the loose ball's launch velocity.
signal forced_fumble(carrier: Node3D, tackler: Node3D, velocity: Vector3)

## A won fight for yards (issue #423): the carrier drives the tackler forward
## distance_m over duration_s before going down.
signal fight_started(carrier: Node3D, tackler: Node3D, distance_m: float, duration_s: float)
## The fight is over; gained_m is how far the pile moved. The carrier goes down next
## (unless the play already ended, for example on a touchdown).
signal fight_ended(carrier: Node3D, tackler: Node3D, gained_m: float)

enum Attempt { WRAP, BIG_HIT, DIVE }
## FUMBLE (issue #120): the ball came loose, the carrier is not down.
enum Outcome { NONE, BROKEN_TACKLE, STUMBLE, WRAP, BIG_HIT, WALL_PIN, FUMBLE }

const EventsBus := preload("res://scripts/autoload/events.gd")

@export var tuning: TackleTuning = preload("res://data/rules/tackle_tuning.tres")

## The bus to listen and emit on. Null means the Events autoload; tests pass
## their own. Set it before entering the tree.
var events: EventsBus = null
## Block engagement (issue #231): a held defender's tackle does nothing unless
## the carrier runs right past him. Null means no blocks are checked.
var blocking: Blocking = null
## Seeded RNG for repeatable contests in tests and headless AI sims.
var rng := RandomNumberGenerator.new()
## Separate RNG for fumble and strip rolls, so adding them did not shift the
## tackle contests of seeded games.
var fumble_rng := RandomNumberGenerator.new()
## Separate RNG for the fight for yards, so it shifts no other seeded roll.
var fight_rng := RandomNumberGenerator.new()
## Callable(team: int) -> int: the team's attack direction (+1 or -1 along Z). The
## match sets it; without it a fight drives along the carrier's run.
var attack_dir_of: Callable = Callable()
## True: this node steps the fight itself each physics frame (the tutorial and the
## demos). The match turns it off and calls step_fight() from its own step().
var auto_step_fight := true
## Weather (#378): wet turf and a slick ball scale every fumble and strip chance.
## 1 = clear; MatchWeather.preset.fumble_scale in a live match.
var fumble_scale := 1.0
## The Yeet Meter (issue #164), set by the match. While a team's cash-in is on
## its carriers break tackles 10% better and shrug off one tackle, and its
## first strip works. Null leaves every contest as it was.
var yeet: YeetMeter = null
## Callable(node: Node3D) -> int: the team of a player body, or -1. The match
## sets it with the Yeet Meter.
var team_of: Callable = Callable()

var _live := false
var _down_this_play := false
var _pin_carrier: Node3D = null
var _pin_elapsed_s := 0.0
## The fight in progress: carrier, tackler, dir, left_m, left_s, speed, gained_m. Empty when none.
var _fight := {}
var _connected_bus: EventsBus = null


func _init() -> void:
	fumble_rng.seed = 0x4F00D
	fight_rng.seed = 0xF16


func _physics_process(delta: float) -> void:
	if auto_step_fight and not _fight.is_empty():
		step_fight(delta)


func _enter_tree() -> void:
	_connected_bus = _bus()
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null


## True if this outcome ends the play (down by contact).
static func is_down_outcome(outcome: Outcome) -> bool:
	return outcome == Outcome.WRAP or outcome == Outcome.BIG_HIT or outcome == Outcome.WALL_PIN


## Computes the normalized tackler advantage in [-1, 1] from momentum and ratings.
static func tackler_advantage(carrier: TackleParticipant, tackler: TackleParticipant,
		t: TackleTuning) -> float:
	if carrier == null or tackler == null or t == null or t.momentum_scale <= 0.0:
		return 0.0
	var mom_diff := clampf((tackler.momentum() - carrier.momentum()) / t.momentum_scale, -1.0, 1.0)
	var tackler_rating := lerpf(tackler.hit_power, tackler.tackling, t.tackling_rating_share)
	var carrier_rating := lerpf(carrier.strength, carrier.break_tackle, t.break_tackle_rating_share)
	var rating_diff := clampf((tackler_rating - carrier_rating) / 100.0, -1.0, 1.0)
	var total_w := t.momentum_weight + t.rating_weight
	if total_w <= 0.0:
		return 0.0
	return clampf((mom_diff * t.momentum_weight + rating_diff * t.rating_weight) / total_w, -1.0, 1.0)


## Outcome probabilities [BROKEN_TACKLE, STUMBLE, WRAP, BIG_HIT], summing to 1.0.
static func outcome_probabilities(carrier: TackleParticipant, tackler: TackleParticipant,
		t: TackleTuning, attempt: Attempt = Attempt.WRAP) -> Dictionary:
	var adv := tackler_advantage(carrier, tackler, t)
	var w_broken := maxf(0.0, t.broken_tackle_base - adv * t.broken_tackle_shift)
	var w_stumble := maxf(0.0, t.stumble_base - adv * t.stumble_shift)
	var w_wrap := maxf(0.0, t.wrap_base + adv * t.wrap_shift)
	var w_big := maxf(0.0, t.big_hit_base + adv * t.big_hit_shift)
	match attempt:
		Attempt.BIG_HIT:
			w_big += t.big_hit_attempt_big_hit_bonus
			w_broken += t.big_hit_attempt_whiff_bonus
		Attempt.DIVE:
			w_broken += t.dive_attempt_whiff_bonus
			w_big *= t.dive_attempt_big_hit_scale
	var total := w_broken + w_stumble + w_wrap + w_big
	if total <= 0.0:
		return {
			Outcome.BROKEN_TACKLE: 0.0,
			Outcome.STUMBLE: 0.0,
			Outcome.WRAP: 1.0,
			Outcome.BIG_HIT: 0.0,
		}
	return {
		Outcome.BROKEN_TACKLE: w_broken / total,
		Outcome.STUMBLE: w_stumble / total,
		Outcome.WRAP: w_wrap / total,
		Outcome.BIG_HIT: w_big / total,
	}


## Pure seeded contest resolution: picks BROKEN_TACKLE, STUMBLE, WRAP or BIG_HIT.
static func resolve_contest(carrier: TackleParticipant, tackler: TackleParticipant,
		t: TackleTuning, random: RandomNumberGenerator, attempt: Attempt = Attempt.WRAP) -> Outcome:
	var probs := outcome_probabilities(carrier, tackler, t, attempt)
	var roll := random.randf()
	var cursor: float = probs[Outcome.BROKEN_TACKLE]
	if roll < cursor:
		return Outcome.BROKEN_TACKLE
	cursor += float(probs[Outcome.STUMBLE])
	if roll < cursor:
		return Outcome.STUMBLE
	cursor += float(probs[Outcome.WRAP])
	if roll < cursor:
		return Outcome.WRAP
	if float(probs[Outcome.BIG_HIT]) > 0.0:
		return Outcome.BIG_HIT
	if float(probs[Outcome.WRAP]) > 0.0:
		return Outcome.WRAP
	if float(probs[Outcome.STUMBLE]) > 0.0:
		return Outcome.STUMBLE
	return Outcome.BROKEN_TACKLE


## Resolves a live tackle attempt. Emits tackle_resolved, and on WRAP or BIG_HIT
## marks the carrier down and requests the whistle via Events.match_play_ended.
## Returns Outcome.NONE if the play is not LIVE or already whistled down.
func attempt_tackle(carrier_node: Node3D, carrier: TackleParticipant,
		tackler_node: Node3D, tackler: TackleParticipant,
		attempt: Attempt = Attempt.WRAP) -> Outcome:
	if not _live or _down_this_play or tuning == null:
		return Outcome.NONE
	if blocking != null and blocking.blocks_tackle(tackler_node, carrier_node):
		return Outcome.NONE
	if _in_wall_iframes(carrier_node):
		tackle_attempted.emit(carrier_node, tackler_node, attempt)
		tackle_resolved.emit(carrier_node, tackler_node, Outcome.BROKEN_TACKLE)
		wall_iframes_beat_tackle.emit(carrier_node, tackler_node)
		return Outcome.BROKEN_TACKLE
	# Real ratings and weights from the bodies' player data, when they have it (#423).
	carrier = _with_ratings(carrier_node, carrier)
	tackler = _with_ratings(tackler_node, tackler)
	tackle_attempted.emit(carrier_node, tackler_node, attempt)
	var outcome := Outcome.BROKEN_TACKLE
	var carrier_team := _team_of(carrier_node)
	# The cash-in boost goes on a copy: callers reuse one TackleParticipant for
	# every defender who tries, so boosting the caller's object would compound.
	var contest_carrier := carrier
	if yeet != null and carrier != null and yeet.rating_scale(carrier_team) != 1.0:
		contest_carrier = TackleParticipant.create(carrier.mass_kg, carrier.speed_mps,
				minf(carrier.break_tackle * yeet.rating_scale(carrier_team), 100.0),
				carrier.strength, carrier.tackling, carrier.hit_power)
	if not _evaded_by_move(carrier_node, tackler_node, attempt, contest_carrier, tackler):
		outcome = resolve_contest(contest_carrier, tackler, tuning, rng, attempt)
		# The cash-in's unstoppable move is only spent on a tackle that would
		# have brought the carrier down, never on one a move already beat.
		if is_down_outcome(outcome) and yeet != null and yeet.consume_unstoppable(carrier_team):
			outcome = Outcome.BROKEN_TACKLE
	if is_down_outcome(outcome) and outcome != Outcome.WALL_PIN \
			and fumble_rng.randf() < minf(fumble_chance(outcome, attempt, tuning, _turbo_of(carrier_node),
					_is_in_style_move(carrier_node), _is_taunting(carrier_node)) * fumble_scale, 1.0):
		outcome = Outcome.FUMBLE
		tackle_resolved.emit(carrier_node, tackler_node, outcome)
		_emit_forced_fumble(carrier_node, tackler_node)
		return outcome
	tackle_resolved.emit(carrier_node, tackler_node, outcome)
	if outcome == Outcome.WRAP and _start_fight(carrier_node, carrier, tackler_node, tackler):
		return outcome
	if is_down_outcome(outcome):
		_mark_down(carrier_node, outcome)
		if outcome == Outcome.BIG_HIT:
			_knock_back(carrier_node, tackler_node)
	return outcome


## Chance that a tackle with this down outcome knocks the ball loose instead.
## `carrier_turbo` is the carrier's Turbo bar, 0 to 1: a big hit on a carrier
## out of Turbo (issue #277) adds t.low_turbo_fumble_bonus. Mid-style-move and
## mid-taunt carriers take higher fumble risk (issue #270).
static func fumble_chance(outcome: Outcome, attempt: Attempt, t: TackleTuning,
		carrier_turbo := 1.0, in_style_move := false, taunting := false) -> float:
	var chance := t.big_hit_fumble_chance if outcome == Outcome.BIG_HIT else t.wrap_fumble_chance
	if outcome == Outcome.BIG_HIT and carrier_turbo <= t.low_turbo_threshold:
		chance += t.low_turbo_fumble_bonus
	if attempt == Attempt.BIG_HIT:
		chance += t.big_hit_attempt_fumble_bonus
	if taunting:
		chance *= t.taunt_fumble_multiplier
	elif in_style_move:
		chance *= t.style_move_fumble_multiplier
	return clampf(chance, 0.0, 1.0)


## Chance a strip knocks the ball loose, from the tackler's advantage. A taunting
## carrier is easier to strip (issue #270, GDD 03).
static func strip_chance(carrier: TackleParticipant, tackler: TackleParticipant,
		t: TackleTuning, taunting := false) -> float:
	var chance := t.strip_base_chance + tackler_advantage(carrier, tackler, t) * t.strip_advantage_shift
	if taunting:
		chance *= t.taunt_strip_multiplier
	return clampf(chance, 0.0, 1.0)


## A strip (issue #120): a swipe at the ball. On success the ball comes loose
## (FUMBLE) and the play stays live; a miss is BROKEN_TACKLE and does not tackle
## or whistle. Carriers cannot evade it with moves. NONE when not a live play.
func attempt_strip(carrier_node: Node3D, carrier: TackleParticipant,
		tackler_node: Node3D, tackler: TackleParticipant) -> Outcome:
	if not _live or _down_this_play or tuning == null:
		return Outcome.NONE
	carrier = _with_ratings(carrier_node, carrier)
	tackler = _with_ratings(tackler_node, tackler)
	strip_attempted.emit(carrier_node, tackler_node)
	var outcome := Outcome.BROKEN_TACKLE
	var guaranteed := yeet != null and yeet.consume_guaranteed_strip(_team_of(tackler_node))
	if guaranteed or fumble_rng.randf() < minf(
			strip_chance(carrier, tackler, tuning, _is_taunting(carrier_node)) * fumble_scale, 1.0):
		outcome = Outcome.FUMBLE
	tackle_resolved.emit(carrier_node, tackler_node, outcome)
	if outcome == Outcome.FUMBLE:
		_emit_forced_fumble(carrier_node, tackler_node)
	return outcome


func _team_of(node: Variant) -> int:
	if not team_of.is_valid() or typeof(node) != TYPE_OBJECT or not is_instance_valid(node):
		return -1
	return int(team_of.call(node))


func _emit_forced_fumble(carrier_node: Node3D, tackler_node: Node3D) -> void:
	var v := Vector3.ZERO
	var body := carrier_node as CharacterBody3D
	if body != null:
		v = Vector3(body.velocity.x, 0.0, body.velocity.z) * tuning.fumble_carry_share
	v.y = tuning.fumble_pop_mps
	forced_fumble.emit(carrier_node, tackler_node, v)


## Steps the wall-pin timer by delta seconds. Call each physics frame while
## tracking a carrier against a wall with a defender pinning them. Returns true
## on the frame the pin reaches tuning.wall_pin_duration_s and blows the whistle.
## Accepts Variant for the nodes so a freed reference never errors at the call.
func step_wall_pin(delta: float, carrier_node: Variant, defender_node: Variant,
		is_pinned: bool) -> bool:
	if not _live or _down_this_play or tuning == null or delta < 0.0:
		return false
	if not is_pinned or typeof(carrier_node) != TYPE_OBJECT or not is_instance_valid(carrier_node) \
			or not (carrier_node is Node3D) \
			or typeof(defender_node) != TYPE_OBJECT or not is_instance_valid(defender_node) \
			or not (defender_node is Node3D):
		break_wall_pin()
		return false
	var carrier := carrier_node as Node3D
	var defender := defender_node as Node3D
	var moves := _moves_of(carrier)
	if moves != null and moves.frees_from_pin():
		# A spin frees the carrier from the wall (GDD 05, issue #118).
		break_wall_pin()
		return false
	if _pin_carrier != carrier:
		_pin_carrier = carrier
		_pin_elapsed_s = 0.0
	_pin_elapsed_s += delta
	if _pin_elapsed_s >= tuning.wall_pin_duration_s:
		wall_pinned.emit(carrier, defender)
		_mark_down(carrier, Outcome.WALL_PIN)
		return true
	return false


## Cancels an active wall pin (for example when the carrier spins free).
func break_wall_pin() -> void:
	_pin_carrier = null
	_pin_elapsed_s = 0.0


## Current elapsed wall-pin time, in seconds (for HUD / tests).
func get_wall_pin_elapsed() -> float:
	return _pin_elapsed_s


## The carrier's juke, spin, stiff arm, hurdle or truck (issues #118, #119) can make the defender whiff: a
## BROKEN_TACKLE result without the contest. Carriers without moves (anything
## that has no carrier_moves property) never evade.
func _evaded_by_move(carrier_node: Node3D, tackler_node: Node3D, attempt: Attempt,
		carrier: TackleParticipant = null, tackler: TackleParticipant = null) -> bool:
	var moves := _moves_of(carrier_node)
	if moves == null or tackler_node == null:
		return false
	var offset := tackler_node.global_position - carrier_node.global_position
	var dist := Vector2(offset.x, offset.z).length()
	var mass_ratio := 1.0
	if carrier != null and tackler != null and tackler.mass_kg > 0.0:
		mass_ratio = carrier.mass_kg / tackler.mass_kg
	var move := moves.evading_move()
	var beaten := moves.evades(attempt, dist, rng, 50.0, moves.side_fraction(offset), mass_ratio)
	if beaten:
		move_beat_tackle.emit(carrier_node, tackler_node, move)
		if move == CarrierMoves.State.STIFF_ARM and moves.is_in_style_move():
			_toss(carrier_node, tackler_node, moves.tuning)
	return beaten


## True while the carrier is inside the i-frames of a wall jump (issue #277).
## Carriers that never wall jump (no seconds_since_wall_jump) are never immune.
func _in_wall_iframes(carrier_node: Variant) -> bool:
	if tuning.wall_jump_iframe_s <= 0.0 or typeof(carrier_node) != TYPE_OBJECT \
			or not is_instance_valid(carrier_node) \
			or not (carrier_node as Object).has_method(&"seconds_since_wall_jump"):
		return false
	return float((carrier_node as Object).call(&"seconds_since_wall_jump")) < tuning.wall_jump_iframe_s


## The carrier's Turbo bar, 0 to 1; full for anything without one.
static func _turbo_of(carrier_node: Variant) -> float:
	if typeof(carrier_node) != TYPE_OBJECT or not is_instance_valid(carrier_node) \
			or not (carrier_node as Object).has_method(&"get_turbo"):
		return 1.0
	return float((carrier_node as Object).call(&"get_turbo"))


## A style stiff arm throws the beaten tackler away from the carrier (#391). A
## defender already in a wall move keeps it, so the leap still ends normally.
func _toss(carrier_node: Node3D, tackler_node: Node3D, t: CarrierMoveTuning) -> void:
	if t.style_stiff_arm_toss_mps <= 0.0 or not tackler_node.has_method(&"apply_knockback"):
		return
	var wall := tackler_node.get("wall_moves") as WallMoves
	if wall != null and wall.state != WallMoves.State.NONE:
		return
	var away := tackler_node.global_position - carrier_node.global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = carrier_node.global_basis.x
	var v := away.normalized() * t.style_stiff_arm_toss_mps
	v.y = t.style_stiff_arm_toss_pop_mps
	tackler_node.call(&"apply_knockback", v)
	tackler_tossed.emit(carrier_node, tackler_node)


## A big hit sends the carrier flying along the hit (issue #277): away from the
## tackler on the flat, with a small upward pop.
func _knock_back(carrier_node: Node3D, tackler_node: Node3D) -> void:
	if not carrier_node.has_method(&"apply_knockback") or tuning.big_hit_knockback_mps <= 0.0:
		return
	var away := Vector3.ZERO
	if tackler_node != null and is_instance_valid(tackler_node):
		away = carrier_node.global_position - tackler_node.global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		var body := carrier_node as CharacterBody3D
		away = -Vector3(body.velocity.x, 0.0, body.velocity.z) if body != null else Vector3.ZERO
	if away.length_squared() < 0.0001:
		away = Vector3.BACK
	var v := away.normalized() * tuning.big_hit_knockback_mps
	v.y = tuning.big_hit_knockback_pop_mps
	carrier_node.call(&"apply_knockback", v)


static func _moves_of(carrier_node: Variant) -> CarrierMoves:
	if typeof(carrier_node) != TYPE_OBJECT or not is_instance_valid(carrier_node):
		return null
	return (carrier_node as Object).get("carrier_moves") as CarrierMoves


static func _is_in_style_move(carrier_node: Variant) -> bool:
	var moves := _moves_of(carrier_node)
	return moves != null and moves.is_in_style_move()


static func _is_taunting(carrier_node: Variant) -> bool:
	var moves := _moves_of(carrier_node)
	return moves != null and moves.is_taunting()


## A body's real weight and ratings (its PlayerData), keeping the caller's speed. A body
## with no player data (a test node, the sim) keeps the participant it came with.
static func _with_ratings(node: Variant, p: TackleParticipant) -> TackleParticipant:
	if p == null or typeof(node) != TYPE_OBJECT or not is_instance_valid(node):
		return p
	var data := (node as Object).get("player_data") as PlayerData
	if data == null:
		return p
	return TackleParticipant.create(data.mass_kg(), p.speed_mps, float(data.break_tackle),
			float(data.strength), float(data.tackling), float(data.hit_power))


## How far a carrier drives the tackler on a wrap, in meters (0 when the tackler stops him):
## weight, Strength and Break Tackle against weight, Strength and Tackling, plus a seeded swing.
static func fight_distance_m(carrier: TackleParticipant, tackler: TackleParticipant,
		t: TackleTuning, random: RandomNumberGenerator = null) -> float:
	var k := _fight_score(carrier, tackler, t, random)
	if k <= t.fight_stop_threshold:
		return 0.0
	return t.fight_max_m * k


## Seconds the pile takes to move distance_m: a longer drive takes longer.
static func fight_duration_s(distance_m: float, t: TackleTuning) -> float:
	if t.fight_max_m <= 0.0:
		return t.fight_min_s
	return lerpf(t.fight_min_s, t.fight_max_s, clampf(distance_m / t.fight_max_m, 0.0, 1.0))


## The carrier's 0 to 1 fight score: 0.5 for an even matchup.
static func _fight_score(carrier: TackleParticipant, tackler: TackleParticipant,
		t: TackleTuning, random: RandomNumberGenerator) -> float:
	var total := t.fight_weight_mass + t.fight_weight_strength + t.fight_weight_skill
	if carrier == null or tackler == null or t.fight_mass_scale_kg <= 0.0 or total <= 0.0:
		return 0.0
	var mass := clampf((carrier.mass_kg - tackler.mass_kg) / t.fight_mass_scale_kg, -1.0, 1.0)
	var strength := clampf((carrier.strength - tackler.strength) / 100.0, -1.0, 1.0)
	var skill := clampf((carrier.break_tackle - tackler.tackling) / 100.0, -1.0, 1.0)
	var edge := (mass * t.fight_weight_mass + strength * t.fight_weight_strength \
			+ skill * t.fight_weight_skill) / total
	var swing := (random.randf() * 2.0 - 1.0) * t.fight_variance if random != null else 0.0
	return clampf(0.5 + 0.5 * edge + swing, 0.0, 1.0)


## True while a fight for yards is going on for this body (carrier or tackler).
func is_fighting(node: Node) -> bool:
	return fight_role(node) != 0


## 1 for the carrier in the fight, -1 for the tackler, 0 for anyone else.
func fight_role(node: Node) -> int:
	if _fight.is_empty():
		return 0
	if node == _fight["carrier"]:
		return 1
	return -1 if node == _fight["tackler"] else 0


## Starts the fight on a won wrap. Returns false (the carrier goes down at once) when the
## fight is off, the bodies cannot be driven, or the tackler stops him.
func _start_fight(carrier_node: Node3D, carrier: TackleParticipant,
		tackler_node: Node3D, tackler: TackleParticipant) -> bool:
	if tuning == null or not tuning.fight_enabled or not _fight.is_empty():
		return false
	if not (carrier_node is CharacterBody3D) or not (tackler_node is CharacterBody3D):
		return false
	var distance := fight_distance_m(carrier, tackler, tuning, fight_rng)
	if distance <= 0.0:
		return false
	var dir := _fight_dir(carrier_node)
	if dir == Vector3.ZERO:
		return false
	var duration := maxf(fight_duration_s(distance, tuning), 0.05)
	_fight = {"carrier": carrier_node, "tackler": tackler_node, "dir": dir, "left_m": distance,
			"left_s": duration, "speed": distance / duration, "gained_m": 0.0}
	_down_this_play = true
	_set_fight_lock(carrier_node, true)
	_set_fight_lock(tackler_node, true)
	fight_started.emit(carrier_node, tackler_node, distance, duration)
	return true


func _fight_dir(carrier_node: Node3D) -> Vector3:
	if attack_dir_of.is_valid() and team_of.is_valid():
		var team := _team_of(carrier_node)
		if team >= 0:
			return Vector3(0.0, 0.0, float(signi(int(attack_dir_of.call(team)))))
	var v := (carrier_node as CharacterBody3D).velocity
	v.y = 0.0
	return v.normalized()


static func _set_fight_lock(node: Variant, locked: bool) -> void:
	if typeof(node) == TYPE_OBJECT and is_instance_valid(node):
		(node as Object).set("fight_locked", locked)


## Moves the fight for yards along: both bodies drive forward together, walls stop them.
## Call each physics frame. When it finishes the carrier goes down where the pile ended.
func step_fight(delta: float) -> void:
	if _fight.is_empty():
		return
	var carrier := _fight["carrier"] as Node3D
	var tackler := _fight["tackler"] as Node3D
	if not is_instance_valid(carrier) or not is_instance_valid(tackler) or not _live:
		_end_fight(false)
		return
	var step := minf(float(_fight["speed"]) * delta, float(_fight["left_m"]))
	var motion: Vector3 = (_fight["dir"] as Vector3) * step
	(tackler as CharacterBody3D).move_and_collide(motion)
	var start := carrier.global_position
	var hit := (carrier as CharacterBody3D).move_and_collide(motion)
	_fight["gained_m"] = float(_fight["gained_m"]) + (carrier.global_position - start).length()
	_fight["left_m"] = float(_fight["left_m"]) - step
	_fight["left_s"] = float(_fight["left_s"]) - delta
	if hit != null or float(_fight["left_m"]) <= 0.0001 or float(_fight["left_s"]) <= 0.0:
		_end_fight(true)


func _end_fight(down: bool) -> void:
	if _fight.is_empty():
		return
	var carrier := _fight["carrier"] as Node3D
	var tackler := _fight["tackler"] as Node3D
	var gained := float(_fight["gained_m"])
	_fight = {}
	_set_fight_lock(carrier, false)
	_set_fight_lock(tackler, false)
	if is_instance_valid(carrier) and is_instance_valid(tackler):
		fight_ended.emit(carrier, tackler, gained)
	if down and is_instance_valid(carrier):
		_mark_down(carrier, Outcome.WRAP)


func _mark_down(carrier_node: Node3D, outcome: Outcome) -> void:
	_down_this_play = true
	break_wall_pin()
	carrier_down.emit(carrier_node, outcome)
	_bus().match_play_ended.emit()


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE
	if not _live:
		# The play ended mid-fight (a touchdown, the play clock): no late whistle.
		_end_fight(false)
	if phase == MatchStateMachine.Phase.PRE_SNAP or phase == MatchStateMachine.Phase.LIVE:
		_down_this_play = false
		break_wall_pin()
	elif not _live:
		break_wall_pin()


func _bus() -> EventsBus:
	return events if events != null else Events
