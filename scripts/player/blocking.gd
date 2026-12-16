# Block engagement (issue #231, docs/gdd/07): an offensive blocker who meets a
# defender on the ball's side of him locks him up for a while, so the defender
# can't run straight through him to the carrier.
#
# Before this, BlockerAI steered into rushers and set TACKLE_OR_BLOCK, but
# nothing read it: defenders slid off the blocker's capsule at full speed.
#
# Every live frame:
# - Each running block ticks. It ends when the hold time is up (the defender
#   sheds and can't be picked up again for shed_cooldown_s), when the two drift
#   apart past release_range_m, or when either one gets the ball.
# - Free blockers (offense bodies whose play job is to block: BlockerAI brains
#   in the active AIOffenseDriver, and receivers who pivoted to downfield
#   blocking once the carrier crossed the line, #256; never a receiver still on
#   his route, never the carrier) take on the nearest free
#   defender within engage_range_m who has the blocker between him and the
#   ball. One blocker holds one defender.
# - A held defender's top speed is capped at held_speed_scale, his blocker's
#   at blocker_speed_scale (PlayerMovement.hold_scale), human or AI alike.
#   Tackle asks blocks_tackle() so a held defender can only tackle a carrier
#   who runs right past him (engaged_tackle_reach_m).
# Run plays (#382): a block can also shove the defender back run_pushback_m over
# run_pushback_s (a seeded roll on the ratings, BlockingTuning.pushback_chance),
# and after a shed only that blocker waits run_reblock_cooldown_s; any other
# blocker can pick the defender up after run_shed_cooldown_s. Pass plays keep the
# plain cooldowns.
# The hold time comes from the blocker's Blocking/Strength against the
# defender's Pass Rush/Strength (BlockingTuning.hold_seconds). Values live in
# data/rules/blocking_tuning.tres.
#
# The match binds the Ball and the rosters (index = team) and calls
# step_match() each frame; tests can call step() with bodies directly.
class_name Blocking
extends Node

## A block started: the defender is held for hold_s seconds.
signal block_engaged(blocker: PlayerController, defender: PlayerController, hold_s: float)
## The same moment as block_engaged, as the shared contact record (#554).
signal contact_made(event: ContactEvent)
## A block ended. shed is true when the defender beat it on time, false when
## the two came apart, the play moved on or the blocker won it with a pancake.
## A pancake is the one that is followed at once, in the same tick, by
## defender_pancaked for the same pair.
signal block_ended(blocker: PlayerController, defender: PlayerController, shed: bool)
## A run-play block shoved the defender back.
signal block_pushback(blocker: PlayerController, defender: PlayerController)
## A defender beat his block with this move (ShedMove). knockdown is true for a Power
## move: the blocker is on the ground until blocker_up (issue #393).
signal shed_move(blocker: PlayerController, defender: PlayerController, move: int, knockdown: bool)
## A Power move put this blocker on the ground, and he is back on his feet.
signal blocker_downed(blocker: PlayerController)
signal blocker_up(blocker: PlayerController)
## The blocker won a block outright (PR 717): the defender is on the ground until
## defender_up.
signal defender_pancaked(blocker: PlayerController, defender: PlayerController)
signal defender_up(defender: PlayerController)

## How a defender beat a block (issue #393).
enum ShedMove { SWIM, RIP, POWER }

const EventsBus := preload("res://scripts/autoload/events.gd")


## One running block.
class Engagement:
	var blocker: PlayerController
	var defender: PlayerController
	var hold_s := 0.0
	var elapsed_s := 0.0


@export var tuning: BlockingTuning = preload("res://data/rules/blocking_tuning.tres")

## The bus to listen on. Null means the Events autoload. Set before entering the tree.
var events: EventsBus = null
var ball: Ball = null
## Bodies per team: rosters[team] is that team's Array of PlayerController.
var rosters: Array = []
## Offense drivers per team: their BlockerAI brains say who blocks this play.
var offense_drivers: Array = []

## Running blocks, by the defender's instance id.
var engagements: Dictionary = {}
## Seconds left before each defender (instance id) can be blocked again.
var _defender_cooldown: Dictionary = {}
## Seconds left before each blocker (instance id) can block again.
var _blocker_cooldown: Dictionary = {}
## Seconds left before one blocker can block one defender again (run plays),
## keyed "blocker_id:defender_id".
var _pair_cooldown: Dictionary = {}
## Shoves in progress, by the defender's instance id.
var _pushes: Dictionary = {}
## Rushers chipped recently (Haymaker): instance id -> seconds left.
var _chip_cooldown: Dictionary = {}
## True while the offense runs a handoff play (set by step_match, or by tests).
var run_play := false
var rng := RandomNumberGenerator.new()
## Rolls the shed moves. A separate generator from rng, so adding sheds did not
## shift the seeded run-play shoves (issue #393).
var shed_rng := RandomNumberGenerator.new()
## Rolls the pancakes, on its own generator so they do not shift the other rolls.
var pancake_rng := RandomNumberGenerator.new()
## The defense's Yeet Meter: an active meter makes a Power move likelier (#393).
var yeet: YeetMeter = null
## Tackle resolver (#514): hurdled defenders stay down / slowed through _apply_scales.
var tackle: Tackle = null
## Blockers on the ground after a Power move, by instance id: {body, left_s}.
var _downed: Dictionary = {}
var _live := false
var _connected_bus: EventsBus = null


func _init() -> void:
	# Repeatable even when nobody calls seed_rng() (the match always does).
	shed_rng.seed = 1
	pancake_rng.seed = 1


func _ready() -> void:
	if tuning == null:
		push_error("Blocking: no tuning")
	else:
		for e in tuning.validate():
			push_error("Blocking: invalid tuning: %s" % e)


func _enter_tree() -> void:
	_connected_bus = events if events != null else Events
	_connected_bus.match_phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null
	release_all()


func _physics_process(delta: float) -> void:
	step_match(delta)


func bind(p_ball: Ball, p_rosters: Array, p_offense_drivers: Array = []) -> void:
	ball = p_ball
	rosters = p_rosters
	offense_drivers = p_offense_drivers


## Makes the pushback rolls repeatable.
func seed_rng(seed_value: int) -> void:
	rng.seed = seed_value
	shed_rng.seed = seed_value * 7 + 3
	pancake_rng.seed = seed_value * 11 + 5


## True while a Power move has this blocker, or a pancake this defender, on the ground.
func is_downed(body: Node) -> bool:
	return body != null and _downed.has(body.get_instance_id())


## True when this team's active offense play is a run play (#382): a handoff
## play or a QB run such as QB Draw.
func is_run_play(team: int) -> bool:
	if team < 0 or team >= offense_drivers.size():
		return false
	var driver := offense_drivers[team] as AIOffenseDriver
	return driver != null and driver.active and driver.play != null \
			and driver.play.category == Play.Category.RUN


func is_live() -> bool:
	return _live


## One live frame of the match: ball.team's bodies block the other team's.
func step_match(delta: float) -> void:
	if not _live or ball == null or not is_instance_valid(ball) \
			or ball.team < 0 or ball.team >= rosters.size() or rosters.size() < 2:
		return
	var carrier := _carrier()
	# A takeaway: the old offense isn't blocking for anyone now.
	if carrier != null and _team_of(carrier) != ball.team:
		release_all()
		return
	run_play = is_run_play(ball.team)
	var blockers := play_blockers(ball.team)
	var defenders: Array[PlayerController] = []
	for team in rosters.size():
		if team == ball.team:
			continue
		for body: PlayerController in rosters[team]:
			defenders.append(body)
	step(delta, blockers, defenders, ball.global_position, carrier)


## True when the ball carrier is actively style-running, taunting, or doing a style move (#481).
static func is_carrier_styling(carrier: PlayerController) -> bool:
	if carrier == null or not is_instance_valid(carrier):
		return false
	if carrier.is_style_running():
		return true
	if carrier.carrier_moves != null:
		return carrier.carrier_moves.is_in_style_move() or carrier.carrier_moves.is_taunting()
	return false


## Picks the closest valid pursuit defender to carrier for an escort blocker (#481).
static func pick_escort_defender(blocker: PlayerController, defenders: Array[PlayerController],
		carrier: PlayerController) -> PlayerController:
	var best: PlayerController = null
	var best_dist := INF
	var ref: Node3D = carrier if is_instance_valid(carrier) else blocker
	if ref == null or not is_instance_valid(ref):
		return null
	for d: PlayerController in defenders:
		if not is_instance_valid(d) or d == carrier or d == blocker:
			continue
		var dist := _flat_distance(ref, d)
		if dist < best_dist:
			best_dist = dist
			best = d
	return best


## The bodies of this team whose job this play is to block: those run by a
## BlockerAI brain in the team's active offense driver, plus receivers who pivoted
## to downfield blocking (#256) and are not human-controlled. During a carrier
## style run (#481), any non-carrier AI teammate can escort-block.
func play_blockers(team: int) -> Array[PlayerController]:
	var out: Array[PlayerController] = []
	if team < 0 or team >= offense_drivers.size():
		return out
	var driver := offense_drivers[team] as AIOffenseDriver
	if driver == null or not driver.active or driver.coordinator == null:
		return out
	var carrier := _carrier() if ball != null and is_instance_valid(ball) and ball.team == team else null
	var escorting := is_carrier_styling(carrier)
	for role: StringName in driver.coordinator.brains:
		var brain: PlayerBrain = driver.coordinator.brains[role]
		var receiver := brain as ReceiverAI
		var body: PlayerController = driver.players.get(role)
		if body == null or not is_instance_valid(body) or body == carrier:
			continue
		if escorting and not body.human_controlled:
			out.append(body)
		elif brain is BlockerAI or (receiver != null and receiver.pivoted_to_block):
			if not (receiver != null and body.human_controlled):
				out.append(body)
	return out


## One frame with the bodies given: tick running blocks, start new ones, then
## set every body's hold_scale. anchor is where the ball is (the side a blocker
## must stand on); carrier (may be null) never blocks or gets blocked.
func step(delta: float, blockers: Array[PlayerController], defenders: Array[PlayerController],
		anchor: Vector3, carrier: PlayerController = null) -> void:
	if tuning == null:
		return
	_tick_cooldowns(delta)
	_tick_downed(delta)
	_step_pushes(delta)
	_step_run_drive(delta)
	_step_close(delta)
	for id: int in engagements.keys():
		var e: Engagement = engagements[id]
		if not is_instance_valid(e.blocker) or not is_instance_valid(e.defender) \
				or e.blocker == carrier or e.defender == carrier:
			_end(id, false)
			continue
		e.elapsed_s += delta
		if e.elapsed_s >= e.hold_s:
			if _roll_pancake(e.blocker, e.defender):
				_end(id, false)
				_pancake(e.blocker, e.defender)
			else:
				_end(id, true)
		elif _flat_distance(e.blocker, e.defender) > tuning.release_range_m:
			_end(id, false)
	_start_new(blockers, defenders, anchor, carrier)
	_start_chips(blockers, defenders, anchor, carrier)
	_apply_scales(blockers, defenders)


## True while this defender is held by a block.
func is_held(defender: Node) -> bool:
	return defender != null and engagements.has(defender.get_instance_id())


## True while this body is holding a defender.
func is_blocking(body: Node) -> bool:
	if body == null:
		return false
	for id: int in engagements:
		if (engagements[id] as Engagement).blocker == body:
			return true
	return false


## The blocker holding this defender, or null.
func blocker_of(defender: Node) -> PlayerController:
	if not is_held(defender):
		return null
	return (engagements[defender.get_instance_id()] as Engagement).blocker


## The defender this blocker is holding, or null.
func defender_of(blocker: Node) -> PlayerController:
	if blocker == null:
		return null
	for id: int in engagements:
		var e: Engagement = engagements[id]
		if e.blocker == blocker and is_instance_valid(e.defender):
			return e.defender
	return null


## True when a tackle by this defender must do nothing: he is held and the
## carrier is further than engaged_tackle_reach_m from him.
func blocks_tackle(tackler: Node3D, carrier: Node3D) -> bool:
	if tackler != null and _downed.has(tackler.get_instance_id()):
		return true
	if tuning == null or not is_held(tackler) or carrier == null or not is_instance_valid(carrier):
		return false
	var d := Vector2(tackler.global_position.x - carrier.global_position.x,
			tackler.global_position.z - carrier.global_position.z).length()
	return d > tuning.engaged_tackle_reach_m


## Seconds this blocker would hold this defender, from their ratings.
func hold_seconds_for(blocker: PlayerController, defender: PlayerController) -> float:
	var hold := tuning.hold_seconds(blocker_rating(blocker), defender_rating(defender))
	# Yeet mode on defense (#789): a hot defender sheds fast, unless the blocker's
	# team is in Yeet mode too (both active cancel out).
	if yeet != null and yeet.is_active(_team_of(defender)) and not yeet.is_active(_team_of(blocker)):
		hold *= tuning.yeet_defender_hold_scale
	return hold


func blocker_rating(body: PlayerController) -> float:
	var data := body.player_data if body != null else null
	if data == null:
		return tuning.default_rating
	return lerpf(float(data.strength), float(data.blocking), tuning.blocker_blocking_share)


func defender_rating(body: PlayerController) -> float:
	var data := body.player_data if body != null else null
	if data == null:
		return tuning.default_rating
	return lerpf(float(data.strength), float(data.pass_rush), tuning.defender_rush_share)


## Ends every block and frees every body's speed (between plays).
func release_all() -> void:
	for id: int in engagements.keys():
		_end(id, false, false)
	engagements.clear()
	_defender_cooldown.clear()
	_blocker_cooldown.clear()
	_pair_cooldown.clear()
	_pushes.clear()
	_chip_cooldown.clear()
	for id: int in _downed.keys():
		var downed_body = _downed[id]["body"]
		if is_instance_valid(downed_body):
			if downed_body.movement != null:
				downed_body.movement.hold_scale = 1.0
			(defender_up if _downed[id].get("defender", false) else blocker_up).emit(downed_body)
	_downed.clear()


func _start_new(blockers: Array[PlayerController], defenders: Array[PlayerController],
		anchor: Vector3, carrier: PlayerController) -> void:
	var busy_blockers := {}
	for id: int in engagements:
		busy_blockers[(engagements[id] as Engagement).blocker.get_instance_id()] = true
	var escorting := is_carrier_styling(carrier)
	# Every legal pair: during a style run, prioritize defenders closest to the
	# carrier (pursuit threats) and allow peel-back escort blocks; otherwise nearest
	# in-front contacts lock up first.
	var pairs: Array = []
	for b in blockers:
		if not is_instance_valid(b) or b == carrier or busy_blockers.has(b.get_instance_id()) \
				or _blocker_cooldown.has(b.get_instance_id()) or _downed.has(b.get_instance_id()):
			continue
		for d in defenders:
			if not is_instance_valid(d) or d == carrier or engagements.has(d.get_instance_id()) \
					or _defender_cooldown.has(d.get_instance_id()) or _downed.has(d.get_instance_id()) \
					or _pair_cooldown.has(_pair_key(b, d)):
				continue
			var dist := _flat_distance(b, d)
			if dist > tuning.engage_range_m:
				continue
			if not escorting and not _in_front(b, d, anchor):
				continue
			var priority := _flat_distance(carrier, d) if escorting else dist
			pairs.append([priority, dist, b, d])
	pairs.sort_custom(func(a: Array, c: Array) -> bool:
		if not is_equal_approx(a[0], c[0]):
			return a[0] < c[0]
		return a[1] < c[1])
	for p: Array in pairs:
		var b: PlayerController = p[2]
		var d: PlayerController = p[3]
		if busy_blockers.has(b.get_instance_id()) or engagements.has(d.get_instance_id()):
			continue
		var e := Engagement.new()
		e.blocker = b
		e.defender = d
		e.hold_s = hold_seconds_for(b, d)
		engagements[d.get_instance_id()] = e
		busy_blockers[b.get_instance_id()] = true
		b.lock_partner = d
		d.lock_partner = b
		block_engaged.emit(b, d, e.hold_s)
		contact_made.emit(ContactEvent.block(b, d, e.hold_s))
		if run_play:
			_roll_pushback(b, d)


## Chip shoves (Haymaker): a free blocker shoves aside a free rusher who gets
## within tuning.chip_range_m of him but was not locked up (he came from the side
## or slipped past), so a rusher never runs through a blocker untouched. The shove
## is sideways to the rusher's line to the ball, away from the blocker.
func _start_chips(blockers: Array[PlayerController], defenders: Array[PlayerController],
		anchor: Vector3, carrier: PlayerController) -> void:
	if tuning.chip_range_m <= 0.0 or tuning.chip_shove_m <= 0.0:
		return
	for b in blockers:
		if not is_instance_valid(b) or b == carrier or is_blocking(b) \
				or _blocker_cooldown.has(b.get_instance_id()) or _downed.has(b.get_instance_id()):
			continue
		for d in defenders:
			if not is_instance_valid(d) or d == carrier or engagements.has(d.get_instance_id()) \
					or _downed.has(d.get_instance_id()) or _pushes.has(d.get_instance_id()) \
					or _chip_cooldown.has(d.get_instance_id()):
				continue
			if _flat_distance(b, d) > tuning.chip_range_m or _pair_cooldown.has(_pair_key(b, d)):
				continue
			# A rusher coming at the blocker's front gets a real lock-up as he closes
			# (or after a shed, once his cooldown ends); a chip is for one past him.
			if _in_front(b, d, anchor):
				continue
			var dir := chip_direction(b.global_position, d.global_position, anchor)
			_pushes[d.get_instance_id()] = {"defender": d, "dir": dir, "left_s": tuning.chip_shove_s,
					"m": tuning.chip_shove_m, "s": tuning.chip_shove_s}
			_chip_cooldown[d.get_instance_id()] = tuning.chip_cooldown_s
			block_pushback.emit(b, d)
			break


## The chip shove's direction (unit, flat): across the rusher's line to the ball,
## on the side away from the blocker. Pure.
static func chip_direction(blocker_pos: Vector3, defender_pos: Vector3, anchor: Vector3) -> Vector3:
	var to_ball := Vector3(anchor.x - defender_pos.x, 0.0, anchor.z - defender_pos.z)
	var away := Vector3(defender_pos.x - blocker_pos.x, 0.0, defender_pos.z - blocker_pos.z)
	if to_ball.length_squared() < 0.0001:
		return away.normalized() if away.length_squared() > 0.0001 else Vector3.RIGHT
	var side := Vector3(-to_ball.z, 0.0, to_ball.x).normalized()
	if away.length_squared() > 0.0001 and side.dot(away) < 0.0:
		side = -side
	return side


## True when the blocker stands on the ball's side of the defender.
func _in_front(blocker: PlayerController, defender: PlayerController, anchor: Vector3) -> bool:
	var to_anchor := Vector2(anchor.x - defender.global_position.x, anchor.z - defender.global_position.z)
	var to_blocker := Vector2(blocker.global_position.x - defender.global_position.x,
			blocker.global_position.z - defender.global_position.z)
	if to_anchor.length() < 0.01 or to_blocker.length() < 0.01:
		return true
	return to_anchor.normalized().dot(to_blocker.normalized()) >= tuning.engage_front_cos


func _apply_scales(blockers: Array[PlayerController], defenders: Array[PlayerController]) -> void:
	var scales := {}
	for id: int in engagements:
		var e: Engagement = engagements[id]
		scales[e.defender.get_instance_id()] = tuning.held_speed_scale
		scales[e.blocker.get_instance_id()] = tuning.blocker_speed_scale
	for body in blockers + defenders:
		if is_instance_valid(body) and body.movement != null:
			body.movement.hold_scale = scales.get(body.get_instance_id(), 1.0)
	# A blocker on the ground stays down, whether or not he is a blocker this play.
	for id: int in _downed:
		var downed_body = _downed[id]["body"]
		if is_instance_valid(downed_body) and downed_body.movement != null:
			downed_body.movement.hold_scale = tuning.downed_speed_scale
	# A tackler knocked down by a hurdle (#514) or slowed after a missed dive (#535)
	# keeps Tackle's cap.
	if tackle != null and is_instance_valid(tackle):
		for d in defenders:
			if is_instance_valid(d) and d.movement != null:
				d.movement.hold_scale = minf(d.movement.hold_scale, tackle.hold_scale_for(d))


func _end(id: int, shed: bool, announce := true) -> void:
	var e: Engagement = engagements.get(id)
	engagements.erase(id)
	if e == null:
		return
	for body in [e.blocker, e.defender]:
		if is_instance_valid(body):
			body.lock_partner = null
		if is_instance_valid(body) and body.movement != null:
			if tackle != null and is_instance_valid(tackle):
				body.movement.hold_scale = tackle.hold_scale_for(body)
			else:
				body.movement.hold_scale = 1.0
	if shed:
		if run_play:
			_defender_cooldown[id] = tuning.run_shed_cooldown_s
			if is_instance_valid(e.blocker) and is_instance_valid(e.defender):
				_pair_cooldown[_pair_key(e.blocker, e.defender)] = tuning.run_reblock_cooldown_s
		else:
			_defender_cooldown[id] = tuning.shed_cooldown_s
	if is_instance_valid(e.blocker):
		_blocker_cooldown[e.blocker.get_instance_id()] = tuning.blocker_recover_s
	if announce and is_instance_valid(e.blocker) and is_instance_valid(e.defender):
		block_ended.emit(e.blocker, e.defender, shed)
		if shed:
			_roll_shed_move(e.blocker, e.defender)


func _tick_cooldowns(delta: float) -> void:
	for table: Dictionary in [_defender_cooldown, _blocker_cooldown, _pair_cooldown, _chip_cooldown]:
		for id in table.keys():
			var left: float = table[id] - delta
			if left <= 0.0:
				table.erase(id)
			else:
				table[id] = left


## The move a defender beat his block with (issue #393). Power is rolled first, with
## a bonus while his team's Yeet Meter is active; otherwise Swim or Rip by weight.
## Always draws the same two numbers, so a seeded game stays repeatable.
func _roll_shed_move(blocker: PlayerController, defender: PlayerController) -> void:
	var power := tuning.shed_power_chance
	if yeet != null and yeet.is_active(_team_of(defender)):
		power += tuning.shed_power_yeet_bonus
	var power_roll := shed_rng.randf()
	var style_roll := shed_rng.randf() * (tuning.shed_swim_weight + tuning.shed_rip_weight)
	var move := ShedMove.POWER
	if power_roll >= clampf(power, 0.0, 1.0):
		move = ShedMove.SWIM if style_roll < tuning.shed_swim_weight else ShedMove.RIP
	var knockdown := move == ShedMove.POWER and tuning.power_down_s > 0.0
	if knockdown:
		_downed[blocker.get_instance_id()] = {"body": blocker, "left_s": tuning.power_down_s}
		blocker_downed.emit(blocker)
	shed_move.emit(blocker, defender, move, knockdown)


## True when the blocker wins a block that ran its full time (PR 717). Always
## draws one number, so a seeded game stays repeatable.
func _roll_pancake(blocker: PlayerController, defender: PlayerController) -> bool:
	var roll := pancake_rng.randf()
	var hot := yeet != null and yeet.is_active(_team_of(blocker))
	return roll < tuning.pancake_chance(blocker_rating(blocker), defender_rating(defender), hot)


## Puts the defender on the ground and throws him back off the blocker.
func _pancake(blocker: PlayerController, defender: PlayerController) -> void:
	if not is_instance_valid(blocker) or not is_instance_valid(defender):
		return
	var id := defender.get_instance_id()
	_downed[id] = {"body": defender, "left_s": tuning.pancake_down_s, "defender": true}
	if defender.movement != null:
		defender.movement.hold_scale = tuning.downed_speed_scale
	if tuning.pancake_shove_m > 0.0 and tuning.run_pushback_s > 0.0:
		var away := Vector3(defender.global_position.x - blocker.global_position.x, 0.0,
				defender.global_position.z - blocker.global_position.z)
		if away.length() < 0.001:
			away = Vector3.FORWARD
		_pushes[id] = {"defender": defender, "dir": away.normalized(), "left_s": tuning.run_pushback_s,
				"m": tuning.pancake_shove_m}
	defender_pancaked.emit(blocker, defender)


func _tick_downed(delta: float) -> void:
	for id: int in _downed.keys():
		var entry: Dictionary = _downed[id]
		entry["left_s"] = float(entry["left_s"]) - delta
		var body = entry["body"]
		if not is_instance_valid(body):
			_downed.erase(id)
		elif float(entry["left_s"]) <= 0.0:
			_downed.erase(id)
			if body.movement != null:
				body.movement.hold_scale = 1.0
			(defender_up if entry.get("defender", false) else blocker_up).emit(body)


## Run play: rolls the shove for a block that just started and queues it.
func _roll_pushback(blocker: PlayerController, defender: PlayerController) -> void:
	if tuning.run_pushback_m <= 0.0 or tuning.run_pushback_s <= 0.0:
		return
	if rng.randf() >= tuning.pushback_chance(blocker_rating(blocker), defender_rating(defender)):
		return
	var away := Vector3(defender.global_position.x - blocker.global_position.x, 0.0,
			defender.global_position.z - blocker.global_position.z)
	if away.length() < 0.001:
		away = Vector3.FORWARD
	_pushes[defender.get_instance_id()] = {"defender": defender, "dir": away.normalized(),
			"left_s": tuning.run_pushback_s}
	block_pushback.emit(blocker, defender)


## Moves each shoved defender along his shove; move_and_collide stops him at walls.
func _step_pushes(delta: float) -> void:
	for id: int in _pushes.keys():
		var push: Dictionary = _pushes[id]
		var d: PlayerController = push["defender"]
		if not is_instance_valid(d):
			_pushes.erase(id)
			continue
		var dt := minf(delta, float(push["left_s"]))
		var step_m: float = float(push.get("m", tuning.run_pushback_m)) \
				/ float(push.get("s", tuning.run_pushback_s)) * dt
		d.move_and_collide((push["dir"] as Vector3) * step_m)
		push["left_s"] = float(push["left_s"]) - dt
		if float(push["left_s"]) <= 0.0:
			_pushes.erase(id)


## Run play: while a blocker is actively driving forward, sustain pushback on
## his held defender without pushing past release_range_m.
func _step_run_drive(delta: float) -> void:
	if not run_play or tuning.run_drive_mps <= 0.0 or delta <= 0.0:
		return
	var max_sep := tuning.release_range_m * 0.9
	for id: int in engagements:
		var e: Engagement = engagements[id]
		if not is_instance_valid(e.blocker) or not is_instance_valid(e.defender):
			continue
		var cmd := Vector3(e.blocker.move_command.x, 0.0, e.blocker.move_command.z)
		if cmd.length_squared() < 0.01:
			continue
		var away := Vector3(e.defender.global_position.x - e.blocker.global_position.x, 0.0,
				e.defender.global_position.z - e.blocker.global_position.z)
		var dist := away.length()
		if dist >= max_sep:
			continue
		var drive_dir := cmd.normalized()
		if dist > 0.01 and away.dot(drive_dir) <= 0.0:
			continue
		var rating_scale := clampf(1.0 + (blocker_rating(e.blocker) - defender_rating(e.defender)) * 0.01, 0.5, 1.5)
		var step_m := minf(tuning.run_drive_mps * rating_scale * delta, max_sep - dist)
		if step_m > 0.0:
			e.defender.move_and_collide(drive_dir * step_m)


## Keeps a blocker on his man: while further apart than lockup_gap_m he slides
## toward the defender, so a lockup never reads as two players standing apart.
func _step_close(delta: float) -> void:
	if tuning.lockup_close_mps <= 0.0:
		return
	for id: int in engagements:
		var e: Engagement = engagements[id]
		if not is_instance_valid(e.blocker) or not is_instance_valid(e.defender):
			continue
		var to := e.defender.global_position - e.blocker.global_position
		to.y = 0.0
		var gap := to.length()
		if gap <= tuning.lockup_gap_m:
			continue
		e.blocker.move_and_collide(to / gap * minf(tuning.lockup_close_mps * delta, gap - tuning.lockup_gap_m))


static func _pair_key(blocker: Node, defender: Node) -> String:
	return "%d:%d" % [blocker.get_instance_id(), defender.get_instance_id()]


func _carrier() -> PlayerController:
	if ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		return null
	return ball.holder as PlayerController if ball.holder is PlayerController \
			else ball.holder.get_parent() as PlayerController


func _team_of(body: PlayerController) -> int:
	for team in rosters.size():
		if (rosters[team] as Array).has(body):
			return team
	return -1


static func _flat_distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE
	if not _live:
		release_all()
