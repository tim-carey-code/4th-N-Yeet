# Headless harness for the defensive AI (issue #25, docs/gdd/07). Mirrors
# OffenseCoordinator: it owns one brain per defender, steps them from a
# snapshot of the offense, and resolves tackles with the #21 tackle math
# (Tackle.resolve_contest). It reads the offense through an OffenseView, so the
# same brains run live: AIDefenseDriver (#91) fills the view from the real bodies
# and sends tackles to the live Tackle node through tackle_resolver.
class_name DefenseCoordinator
extends RefCounted

enum Status { PRE_SNAP, LIVE, TACKLED }
## The attempt value a strip is logged with in tackle_log (the Tackle.Attempt values are 0 to 2).
const STRIP_ATTEMPT := 99

const DEFAULT_TACKLE_TUNING := preload("res://data/rules/tackle_tuning.tres")

var play: Play
var arena: ArenaData
var tuning: DefenseAITuning
var tackle_tuning: TackleTuning = DEFAULT_TACKLE_TUNING
var los_yd: float = 0.0
var offense_attack_dir: int = 1
var ball_x_yd: float = 0.0
var rng := RandomNumberGenerator.new()

var status: Status = Status.PRE_SNAP
## Brains in formation slot order; defender_positions() uses the same order.
var brains: Array[DefenderAI] = []
var elapsed_s: float = 0.0
## Where the carrier went down, and who made the tackle.
var tackle_spot_yd: Vector2 = Vector2.ZERO
var tackled_by_role: StringName = &""
var tackle_outcome: Tackle.Outcome = Tackle.Outcome.NONE
## Every tackle attempt this play: [defender role, Attempt, Outcome].
var tackle_log: Array = []
## Live play: resolves a tackle attempt instead of the built-in seeded contest.
## Called as (defender_role, carrier: TackleParticipant, tackler: TackleParticipant,
## attempt: Tackle.Attempt) -> Tackle.Outcome. Return Outcome.NONE when no
## attempt was made (the defender is human-controlled, the play isn't live).
var tackle_resolver: Callable = Callable()
## Yeet mode for the built-in contest (#789, the headless sim): the offense's
## and this defense's teams are in Yeet mode. The live match goes through
## tackle_resolver and Tackle instead.
var yeet_offense_active := false
var yeet_defense_active := false
## Per-pair cooldown for tackle attempts (#555); null means off. A defender who has
## just tried the same carrier waits out the pair's cooldown, on top of his own
## recover and grace timers. The speed and cone checks are not used here: the
## tackle chooser already gates by range and closing speed.
var contact_gate: ContactGate = null
## Live play (#464): resolves a strip attempt on the live Tackle node. Called as
## (defender_role, carrier: TackleParticipant, tackler: TackleParticipant) ->
## Tackle.Outcome (NONE when no attempt was made). With none set (the headless
## sim, which has no fumbles) defenders never strip.
var strip_resolver: Callable = Callable()
## Which sidelines allow wall moves, as the sign of x in field yards (#464).
var wall_run_sides: Array[int] = []

var _ctx := DefenseContext.new()
var _last_carrier: StringName = &""
var _last_is_run := false
var _last_in_flight := false
var _last_shaking := false
var _view := OffenseView.new()


## Builds one brain per defender from the play. ratings overrides per role:
## {"speed_yd_s", "tackling", "hit_power", "mass_kg"}. Returns false on bad data.
func setup(p_play: Play, p_arena: ArenaData, p_tuning: DefenseAITuning,
		p_los_yd: float, p_offense_attack_dir: int = 1, p_ball_x_yd: float = 0.0,
		seed_value: int = 1, ratings: Dictionary = {}) -> bool:
	if p_play == null or p_arena == null or p_tuning == null or p_play.is_offense():
		return false
	if not p_play.validate().is_empty() or not p_tuning.validate().is_empty():
		return false
	play = p_play
	arena = p_arena
	tuning = p_tuning
	los_yd = p_los_yd
	offense_attack_dir = p_offense_attack_dir
	ball_x_yd = p_ball_x_yd
	rng.seed = seed_value
	brains.clear()
	tackle_log.clear()
	elapsed_s = 0.0
	tackled_by_role = &""
	tackle_outcome = Tackle.Outcome.NONE
	_last_carrier = &""
	_last_is_run = false
	_last_in_flight = false
	_last_shaking = false
	_ctx = DefenseContext.new()
	wall_run_sides = wall_run_sides_of(p_arena)
	status = Status.PRE_SNAP
	# The defense's formation space points back toward its own goal.
	var dir := -offense_attack_dir
	for slot: FormationSlot in play.formation.slots:
		var a := play.assignment_for(slot.role)
		var brain: DefenderAI
		match a.kind:
			PlayAssignment.Kind.MAN:
				var m := ManCoverageAI.new()
				m.target_role = a.target_role
				brain = m
			PlayAssignment.Kind.ZONE:
				var z := ZoneAI.new()
				var raw_mark := Formation.to_field(a.zone_landmark_yd, los_yd, dir, ball_x_yd)
				var half_w := arena.field_width_yd / 2.0 + arena.apron_yd
				z.landmark_yd = Vector2(
					clampf(raw_mark.x, -half_w, half_w),
					clampf(raw_mark.y, -arena.end_zone_depth_yd, arena.field_length_yd + arena.end_zone_depth_yd)
				)
				brain = z
			_:
				var b := BlitzAI.new()
				for pt: Vector2 in play.waypoints_in_formation_space(slot.role):
					b.waypoints_yd.append(Formation.to_field(pt, los_yd, dir, ball_x_yd))
				brain = b
		brain.role = slot.role
		brain.position_yd = Formation.to_field(slot.offset_yd, los_yd, dir, ball_x_yd)
		var r: Dictionary = ratings.get(slot.role, {})
		brain.speed_yd_s = float(r.get("speed_yd_s", tuning.default_speed_yd_s))
		brain.tackling = float(r.get("tackling", tuning.default_tackling))
		brain.hit_power = float(r.get("hit_power", tuning.default_hit_power))
		brain.mass_kg = float(r.get("mass_kg", tuning.default_mass_kg))
		brains.append(brain)
	return true


## Pairs man defenders with receivers. Call once the offense is known, before
## the snap.
## - Formation x runs toward each team's own right, so a play's "CB1 on WR1"
##   would send CB1 across the field. The play data says which receivers are
##   covered; match_up swaps targets between man defenders whenever that
##   shortens their starting distances, so each one takes the man on his side.
## - A man target this offense doesn't have becomes the nearest receiver
##   nobody else is covering.
func match_up(offense: OffenseCoordinator) -> void:
	match_up_view(_view.fill_from_coordinator(offense))


## match_up() for any offense (live bodies included).
func match_up_view(offense: OffenseView) -> void:
	var eligible := offense.eligible_roles
	var taken: Array[StringName] = []
	for b in brains:
		if b is ManCoverageAI and eligible.has((b as ManCoverageAI).target_role):
			taken.append((b as ManCoverageAI).target_role)
	for b in brains:
		if not b is ManCoverageAI or eligible.has((b as ManCoverageAI).target_role):
			continue
		var best := &""
		var best_d := INF
		for role in eligible:
			if taken.has(role):
				continue
			var d := b.position_yd.distance_to(offense.positions[role])
			if d < best_d:
				best_d = d
				best = role
		(b as ManCoverageAI).target_role = best
		if best != &"":
			taken.append(best)
	_pair_by_side(offense)


func _pair_by_side(offense: OffenseView) -> void:
	var men: Array[ManCoverageAI] = []
	for b in brains:
		if b is ManCoverageAI and offense.positions.has((b as ManCoverageAI).target_role):
			men.append(b as ManCoverageAI)
	# Pairwise swaps until none shortens the total; ends because the total only
	# goes down and there are finitely many pairings.
	var improved := true
	while improved:
		improved = false
		for i in men.size():
			for j in range(i + 1, men.size()):
				var a := men[i]
				var b := men[j]
				var pa := offense.positions[a.target_role]
				var pb := offense.positions[b.target_role]
				var now := a.position_yd.distance_to(pa) + b.position_yd.distance_to(pb)
				var swapped := a.position_yd.distance_to(pb) + b.position_yd.distance_to(pa)
				if swapped < now - 0.01:
					var t := a.target_role
					a.target_role = b.target_role
					b.target_role = t
					improved = true


func snap() -> void:
	if status != Status.PRE_SNAP:
		return
	status = Status.LIVE
	for b in brains:
		b.state = PlayerBrain.State.ASSIGNMENT


## The sidelines that allow wall moves (#464), as the sign of x in field yards:
## field +x is the right sideline (the Field scene's -X), field -x the left.
static func wall_run_sides_of(a: ArenaData) -> Array[int]:
	var sides: Array[int] = []
	if a == null or a.wall_surfaces.size() != ArenaData.Wall.size():
		return sides
	if Field.surface_allows_wall_moves(a.wall_surfaces[ArenaData.Wall.RIGHT_SIDE]):
		sides.append(1)
	if Field.surface_allows_wall_moves(a.wall_surfaces[ArenaData.Wall.LEFT_SIDE]):
		sides.append(-1)
	return sides


## Where each defender is, in slot order (what OffenseCoordinator.step() takes).
func defender_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for b in brains:
		out.append(b.position_yd)
	return out


## Moves the defense one step against the offense, then tries tackles on the
## carrier. Returns the status.
func step(delta: float, offense: OffenseCoordinator) -> Status:
	if status != Status.LIVE:
		return status
	return step_view(delta, _view.fill_from_coordinator(offense))


## The QB pump faked to a receiver at spot_yd (#113). Every defender rolls once
## on the seeded rng, in slot order. Returns how many bit.
func pump_fake(spot_yd: Vector2) -> int:
	if status != Status.LIVE:
		return 0
	var bit := 0
	for b in brains:
		if b.try_bite(spot_yd, rng.randf(), tuning):
			bit += 1
	return bit


## step() for any offense (live bodies included).
func step_view(delta: float, offense: OffenseView) -> Status:
	if status != Status.LIVE:
		return status
	elapsed_s += delta
	var ctx := _build_context(delta, offense)
	for b in brains:
		b.step_defender(delta, ctx, tuning)
	_try_tackles(offense, ctx)
	return status


## The tackle a defender tries: a dive from just out of reach when he can't
## close, a big hit when he has the edge and the hitting rating, else a wrap.
## Returns -1 when the carrier is out of reach.
static func choose_tackle(distance_yd: float, closing_speed_yd_s: float, advantage: float,
		hit_power: float, t: DefenseAITuning, carrier_vulnerable := false) -> int:
	if distance_yd <= t.wrap_range_yd:
		var needed := t.big_hit_min_advantage
		# Hunting (#464): a hard hitter lines up a tired, taunting or style-running carrier.
		if carrier_vulnerable and hit_power >= t.hunt_min_hit_power:
			needed -= t.hunt_advantage_drop * t.hunt_level
		if advantage >= needed and hit_power >= t.big_hit_min_rating:
			return Tackle.Attempt.BIG_HIT
		return Tackle.Attempt.WRAP
	if distance_yd <= t.dive_range_yd and closing_speed_yd_s <= t.dive_closing_speed_max_yd_s:
		return Tackle.Attempt.DIVE
	return -1


func _try_tackles(offense: OffenseView, ctx: DefenseContext) -> void:
	var carrier_role := ctx.carrier_role
	if carrier_role == &"" or not offense.positions.has(carrier_role):
		return
	var carrier_pos: Vector2 = offense.positions[carrier_role]
	var carrier_vel: Vector2 = offense.velocities.get(carrier_role, Vector2.ZERO)
	var carrier := TackleParticipant.new()
	carrier.mass_kg = tuning.carrier_mass_kg
	carrier.speed_mps = carrier_vel.length() * ArenaData.YARDS_TO_METERS
	carrier.break_tackle = tuning.carrier_break_tackle
	carrier.strength = tuning.carrier_strength
	for b in brains:
		if b.contact_grace_s > 0.0:
			continue
		# He read the juke or spin: no lunge into it, he waits it out (defender IQ).
		if ctx.carrier_shaking and b.reads_move:
			continue
		if contact_gate != null and not contact_gate.pair_ready(b.role, carrier_role, elapsed_s):
			continue
		var to_carrier := carrier_pos - b.position_yd
		var dist := to_carrier.length()
		var point_blank := dist <= tuning.contact_overlap_yd
		if b.recover_s > 0.0 and not point_blank:
			continue
		if dist > tuning.dive_range_yd:
			continue
		var tackler_vel := b.body_velocity_yd if b.has_body_velocity else b.velocity_yd
		var closing := 0.0
		if dist > 1e-6:
			closing = (tackler_vel - carrier_vel).dot(to_carrier / dist)
		var tackler := TackleParticipant.new()
		tackler.mass_kg = b.mass_kg
		tackler.speed_mps = tackler_vel.length() * ArenaData.YARDS_TO_METERS
		tackler.tackling = b.tackling
		tackler.hit_power = b.hit_power
		if _wants_strip(b, dist, closing, carrier_pos, carrier_vel, to_carrier, ctx):
			b.strip_cooldown_left_s = tuning.strip_cooldown_s
			var strip := strip_resolver.call(b.role, carrier, tackler) as Tackle.Outcome
			if strip != Tackle.Outcome.NONE:
				tackle_log.append([b.role, STRIP_ATTEMPT, strip])
				continue
		var adv := Tackle.tackler_advantage(carrier, tackler, tackle_tuning)
		var attempt: int = Tackle.Attempt.WRAP if (b.recover_s > 0.0 and point_blank) \
			else choose_tackle(dist, closing, adv, b.hit_power, tuning, _carrier_vulnerable(ctx))
		if attempt < 0:
			continue
		var outcome: Tackle.Outcome
		if tackle_resolver.is_valid():
			outcome = tackle_resolver.call(b.role, carrier, tackler, attempt)
			if outcome == Tackle.Outcome.NONE:
				continue
		else:
			var nearby := 0
			var radius_yd := tackle_tuning.gang_tackle_radius_m / ArenaData.YARDS_TO_METERS
			if radius_yd > 0.0:
				for other in brains:
					if other != b and other.position_yd.distance_to(carrier_pos) <= radius_yd:
						nearby += 1
			outcome = Tackle.resolve_contest(carrier, tackler, tackle_tuning, rng, attempt, nearby)
			if Tackle.is_down_outcome(outcome) and Tackle.yeet_breaks_tackle(yeet_offense_active,
					yeet_defense_active, nearby, tackle_tuning):
				outcome = Tackle.Outcome.BROKEN_TACKLE
		tackle_log.append([b.role, attempt, outcome])
		if contact_gate != null:
			contact_gate.mark(b.role, carrier_role, elapsed_s)
		if Tackle.is_down_outcome(outcome):
			status = Status.TACKLED
			tackle_spot_yd = carrier_pos
			tackled_by_role = b.role
			tackle_outcome = outcome
			return
		if attempt == Tackle.Attempt.DIVE and tackle_tuning != null:
			b.recover_s = maxf(tuning.missed_tackle_recover_s, tackle_tuning.dive_tackle_cooldown_s)
		else:
			b.recover_s = tuning.missed_tackle_recover_s
		if point_blank:
			b.contact_grace_s = tuning.contact_grace_s


## A tired, taunting or style-running carrier (#464): the hunt's target.
func _carrier_vulnerable(ctx: DefenseContext) -> bool:
	return tuning.hunt_level > 0.0 and (ctx.carrier_taunting or ctx.carrier_styling \
			or ctx.carrier_turbo <= tuning.hunt_tired_turbo)


## Whether this defender goes for the ball now (#464): hunting is on, there is a
## live strip resolver, he is off cooldown and right behind a carrier who is
## running away from him, closing no faster than strip_max_closing_yd_s. He
## rolls strip_attempts_per_s (times the level) on the seeded rng.
func _wants_strip(b: DefenderAI, dist: float, closing: float, carrier_pos: Vector2,
		carrier_vel: Vector2, to_carrier: Vector2, ctx: DefenseContext) -> bool:
	if tuning.hunt_level <= 0.0 or not strip_resolver.is_valid() or b.strip_cooldown_left_s > 0.0:
		return false
	if dist > tuning.strip_range_yd or dist <= 1e-6 or closing > tuning.strip_max_closing_yd_s:
		return false
	if carrier_vel.dot(to_carrier / dist) <= 0.0 or b.hit_power < tuning.hunt_min_hit_power:
		return false
	return rng.randf() < tuning.strip_attempts_per_s * tuning.hunt_level * ctx.step_s


func _build_context(delta: float, offense: OffenseView) -> DefenseContext:
	var ctx := _ctx
	ctx.los_yd = los_yd
	ctx.offense_attack_dir = offense_attack_dir
	ctx.ball_x_yd = ball_x_yd
	ctx.field_length_yd = arena.field_length_yd
	ctx.end_zone_depth_yd = arena.end_zone_depth_yd
	ctx.half_width_yd = arena.field_width_yd / 2.0 + arena.apron_yd
	ctx.time_s = elapsed_s
	ctx.step_s = delta
	ctx.rng = rng
	ctx.qb_role = offense.qb_role
	ctx.eligible_roles = offense.eligible_roles.duplicate()
	ctx.carrier_role = offense.carrier_role
	ctx.ball_in_flight = offense.ball_in_flight
	ctx.ball_landing_yd = offense.ball_landing_yd
	ctx.ball_target_role = offense.ball_target_role
	ctx.carrier_turbo = offense.carrier_turbo
	ctx.carrier_taunting = offense.carrier_taunting
	ctx.carrier_styling = offense.carrier_styling
	ctx.carrier_shaking = offense.carrier_shaking
	if ctx.carrier_shaking and not _last_shaking:
		# A new juke or spin: each defender reads it or bites (defender IQ).
		var chance := tuning.move_read_chance * tuning.iq_level
		for b in brains:
			b.reads_move = chance > 0.0 and rng.randf() < chance
	elif not ctx.carrier_shaking:
		for b in brains:
			b.reads_move = false
	_last_shaking = ctx.carrier_shaking
	ctx.qb_scrambling = offense.qb_scrambling
	ctx.wall_run_sides = wall_run_sides
	if ctx.ball_in_flight and not _last_in_flight:
		ctx.ball_thrown_s = elapsed_s
	_last_in_flight = ctx.ball_in_flight
	# A run: anyone but a QB still in the pocket has the ball.
	var is_run := ctx.carrier_role != &"" and (ctx.carrier_role != ctx.qb_role \
		or offense.qb_scrambling)
	if is_run and (not _last_is_run or ctx.carrier_role != _last_carrier):
		ctx.run_started_s = elapsed_s
	ctx.is_run = is_run
	_last_is_run = is_run
	_last_carrier = ctx.carrier_role
	ctx.offense_positions.clear()
	ctx.offense_velocities.clear()
	var max_age := tuning.reaction_delay_s + delta * 2.0
	for role: StringName in offense.positions:
		var p := offense.positions[role]
		ctx.offense_positions[role] = p
		ctx.offense_velocities[role] = offense.velocities.get(role, Vector2.ZERO)
		if not ctx.tracks.has(role):
			ctx.tracks[role] = DelayedTrack.new()
		ctx.tracks[role].max_age_s = max_age
		ctx.tracks[role].push(elapsed_s, p)
	return ctx
