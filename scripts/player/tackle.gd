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
## Emitted just before carrier_down for a WRAP or BIG_HIT (#470): how hard the
## hit landed (a HitTier.Tier value) and how fast the bodies met. Juice and
## sound read this; nothing in the rules does.
signal hit_landed(carrier: Node3D, tackler: Node3D, outcome: int, tier: int, closing_speed_mps: float)
## The same moment as hit_landed, as the shared contact record (#554). Consumers read
## this; hit_landed stays for older listeners.
signal contact_made(event: ContactEvent)
## A carrier move made the tackler whiff (juke, spin, stiff arm, hurdle or
## truck); `move` is CarrierMoves.State. For the shove, the SFX and the HUD. The
## style scorer reads the move's own record instead (#636).
signal move_beat_tackle(carrier: Node3D, tackler: Node3D, move: int)
## A broken tackle with contact mowed the tackler down (tackle feel, Tim
## 2026-12-16): the carrier stiff-arms or trucks through, the tackler hits the
## turf. For the carrier's stiff arm and the tackler's fall.
signal tackler_mowed_down(carrier: Node3D, tackler: Node3D)
## A style stiff arm beat the tackler and tossed them aside (#391).
signal tackler_tossed(carrier: Node3D, tackler: Node3D)
## A broken tackle made contact (#737): the carrier ran through it and the defender was
## knocked back (`armor_bounce` false), or a Yeet armor charge bounced the defender off
## (`armor_bounce` true). Not for evaded moves, wall i-frames or strip misses, which
## report BROKEN_TACKLE without contact. For the carrier's hit_react and the defender's
## big_hit_react animations; nothing in the rules listens.
signal broken_tackle_contact(carrier: Node3D, tackler: Node3D, armor_bounce: bool)
## A BIG_HIT landed right after a forward pass catch and jarred it loose as an
## incomplete pass instead of a live fumble (#462).
signal knockout_drop(carrier: Node3D, tackler: Node3D)

## A hurdle beat the tackler and put him on the turf (issue #514).
signal tackler_hurdled(carrier: Node3D, tackler: Node3D)
## A hurdled tackler is back on his feet (issue #514).
signal tackler_up(tackler: Node3D)

## A one-on-one wrap grabbed the carrier (Haymaker): he has window_s to break
## free or pitch a lateral before he goes down. For the HUD prompt and animations.
signal grab_started(carrier: Node3D, tackler: Node3D, window_s: float)
## A grab ended: escaped true when the carrier broke free, false when he went down
## or the play ended.
signal grab_ended(carrier: Node3D, tackler: Node3D, escaped: bool)
## The grabber threw the carrier to the turf (Haymaker): a big hit that launches
## him. For the throw clips, juice and sound.
signal player_thrown(carrier: Node3D, tackler: Node3D)
## Another defender piled onto a grabbed carrier (Haymaker): the scrum drives on
## for grab_pile_hold_s, then everyone goes down. pile_size counts the joiners.
signal pile_joined(carrier: Node3D, defender: Node3D, pile_size: int)

## A wall jump's i-frames made the tackler whiff (issue #277, the wall juke).
signal wall_iframes_beat_tackle(carrier: Node3D, tackler: Node3D)

## A tackle drove the carrier into a sideline wall (issue #475). `wall` is
## ArenaData.Wall.LEFT_SIDE or RIGHT_SIDE. For the juice, SFX and HUD popups.
signal wall_slam_tackle(carrier: Node3D, tackler: Node3D, wall: int)

## A tackle or a strip knocked the ball loose; the match turns it into a fumble.
## velocity is the loose ball's launch velocity.
signal forced_fumble(carrier: Node3D, tackler: Node3D, velocity: Vector3)

enum Attempt { WRAP, BIG_HIT, DIVE }
## FUMBLE (issue #120): the ball came loose, the carrier is not down.
enum Outcome { NONE, BROKEN_TACKLE, STUMBLE, WRAP, BIG_HIT, WALL_PIN, FUMBLE }

const EventsBus := preload("res://scripts/autoload/events.gd")

@export var tuning: TackleTuning = preload("res://data/rules/tackle_tuning.tres")
## Where hit-size tiers start (#470).
@export var hit_tier_tuning: HitTierTuning = preload("res://data/match/hit_tier_tuning.tres")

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
## Separate RNG for the fumble launch's scatter (issue #680), so drawing it
## never shifts the tackle contests or fumble rolls of seeded games.
var fumble_scatter_rng := RandomNumberGenerator.new()
## Weather (#378): wet turf and a slick ball scale every fumble and strip chance.
## 1 = clear; MatchWeather.preset.fumble_scale in a live match.
var fumble_scale := 1.0
## Arcade Catch-Up (#480): per-team multipliers set by Match before each play.
## All 1.0 when arcade_catch_up is off, leaving baseline gameplay unchanged.
var catch_up_break_tackle_scales: Array[float] = [1.0, 1.0]
var catch_up_offense_fumble_scales: Array[float] = [1.0, 1.0]
var catch_up_defense_fumble_scales: Array[float] = [1.0, 1.0]
## The Yeet Meter (issue #164), set by the match. While a team's cash-in is on
## its carriers break tackles 10% better and shrug off one tackle, and its
## first strip works. Null leaves every contest as it was.
var yeet: YeetMeter = null
## Callable(node: Node3D) -> int: the team of a player body, or -1. The match
## sets it with the Yeet Meter.
var team_of: Callable = Callable()
## The field, for wall-slam tackles (#475): which sideline wall a carrier is
## against. Null turns wall slams off.
var arena: ArenaData = null

## Hurdled tacklers (#514): instance id -> {body, left_s}. left_s counts down from
## hurdle_knockdown_s + hurdle_getup_s; he is flat on the turf until it drops to
## hurdle_getup_s, then slowly gets up.
var _hurdled: Dictionary = {}
## Tacklers recovering from a non-down dive tackle: instance id -> {body, left_s}.
var _dive_recovering: Dictionary = {}
## Carriers recovering from a STUMBLE outcome (#572): instance id -> {body, left_s}.
var _stumbling: Dictionary = {}
## Separate RNG for CPU grab escapes (Haymaker), so grabs never shift the tackle
## contests of seeded games.
var grab_rng := RandomNumberGenerator.new()
## The live grab (Haymaker), empty when none: carrier, tackler, left_s, presses,
## closing (m/s), cpu_escape_at_s (-1 = the CPU carrier will not escape).
var _grab: Dictionary = {}
## Move buttons a human carrier mashes to break free, and last frame's state.
const GRAB_MASH_ACTIONS: Array[StringName] = [&"stiff_arm", &"spin", &"juke_left", &"juke_right", &"jump"]
var _grab_held: Dictionary = {}
## A thrown carrier held overhead until the release (Haymaker): carrier, tackler,
## left_s. Empty when no throw is in the air.
var _throw: Dictionary = {}
## A carrier in the air (a jump, a hurdle) is downed at once, not grabbed. Tests
## with no floor turn it off.
var grab_requires_floor := true
## Off: a plain wrap lands at once, with no grab window. Drills that
## measure the contact itself turn it off.
var grab_enabled := true
## The defenders who piled onto the last grab that went down (Haymaker), so the
## dogpile can drop them on the carrier. Cleared at the next snap.
var _last_pile: Array = []
## True when the owner steps grabs and throws itself (a hand-stepped Match), so
## they run on the same clock as the bodies instead of the engine's.
var manual_grab_step := false
var _live := false
var _down_this_play := false
var _pin_carrier: Node3D = null
var _pin_elapsed_s := 0.0
var _armor_carrier: Node3D = null
## Tackles the carrier broke by contact this play (broken_tackle_repeat_scale).
var _contest_breaks_this_play := 0
var _contest_breaks_carrier: Node3D = null
## One-on-one tackles Yeet mode has bounced this play (yeet_breaks_per_play).
var _yeet_breaks_this_play := 0
var _armor_charges_left := 0
var _connected_bus: EventsBus = null


func _init() -> void:
	fumble_rng.seed = 0x4F00D
	fumble_scatter_rng.seed = 0x5CA77
	grab_rng.seed = 0x6EAB
	set_physics_process(false)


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
## prior_breaks: tackles this carrier already broke by contact this play; each
## one scales the broken-tackle weight by t.broken_tackle_repeat_scale, so he
## can't mow down everyone.
static func outcome_probabilities(carrier: TackleParticipant, tackler: TackleParticipant,
		t: TackleTuning, attempt: Attempt = Attempt.WRAP, nearby_defenders: int = 0,
		prior_breaks: int = 0) -> Dictionary:
	var adv := tackler_advantage(carrier, tackler, t)
	var w_broken := maxf(0.0, t.broken_tackle_base - adv * t.broken_tackle_shift)
	var w_stumble := maxf(0.0, t.stumble_base - adv * t.stumble_shift)
	var w_wrap := maxf(0.0, t.wrap_base + adv * t.wrap_shift)
	var w_big := maxf(0.0, t.big_hit_base + adv * t.big_hit_shift)
	if prior_breaks > 0 and t.broken_tackle_repeat_scale < 1.0:
		w_broken *= pow(maxf(t.broken_tackle_repeat_scale, 0.0), prior_breaks)
	match attempt:
		Attempt.BIG_HIT:
			w_big += t.big_hit_attempt_big_hit_bonus
			w_broken += t.big_hit_attempt_whiff_bonus
		Attempt.DIVE:
			w_broken += t.dive_attempt_whiff_bonus
			w_big *= t.dive_attempt_big_hit_scale
	if nearby_defenders > 0 and t.gang_tackle_wrap_bonus > 0.0:
		w_wrap += float(nearby_defenders) * t.gang_tackle_wrap_bonus
	# Haymaker: a big hit needs speed. A slow tackler's big-hit share wraps instead.
	if t.big_hit_min_tackler_mps > 0.0 and tackler != null \
			and tackler.speed_mps < t.big_hit_min_tackler_mps:
		w_wrap += w_big
		w_big = 0.0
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
		t: TackleTuning, random: RandomNumberGenerator, attempt: Attempt = Attempt.WRAP,
		nearby_defenders: int = 0, prior_breaks: int = 0) -> Outcome:
	var probs := outcome_probabilities(carrier, tackler, t, attempt, nearby_defenders, prior_breaks)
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


## Counts extra defenders (excluding tackler_node) within radius_m of carrier_node
## in the XZ plane for multi-defender gang-tackle resolution (#459).
static func count_nearby_defenders(carrier_node: Node3D, tackler_node: Node3D,
		defenders: Array, radius_m: float) -> int:
	if carrier_node == null or not is_instance_valid(carrier_node) or radius_m <= 0.0:
		return 0
	var r2 := radius_m * radius_m
	var c_pos := carrier_node.global_position
	var count := 0
	for d: Variant in defenders:
		if typeof(d) != TYPE_OBJECT or not is_instance_valid(d) or not (d is Node3D):
			continue
		var body := d as Node3D
		if body == tackler_node or body == carrier_node:
			continue
		var dx := body.global_position.x - c_pos.x
		var dz := body.global_position.z - c_pos.z
		if dx * dx + dz * dz <= r2:
			count += 1
	return count


## Resolves a live tackle attempt. Emits tackle_resolved, and on WRAP or BIG_HIT
## marks the carrier down and requests the whistle via Events.match_play_ended.
## Returns Outcome.NONE if the play is not LIVE or already whistled down.
func attempt_tackle(carrier_node: Node3D, carrier: TackleParticipant,
		tackler_node: Node3D, tackler: TackleParticipant,
		attempt: Attempt = Attempt.WRAP, nearby_defenders: int = 0) -> Outcome:
	if not _live or _down_this_play or tuning == null or not _holds_ball(carrier_node):
		return Outcome.NONE
	if is_grabbing(tackler_node):
		return Outcome.NONE
	if is_piling(tackler_node):
		return Outcome.NONE
	if is_grabbed(carrier_node):
		# Another defender arrives on a grabbed carrier: he piles on (or, with
		# piles off or the pile full, finishes the tackle).
		if blocking != null and blocking.blocks_tackle(tackler_node, carrier_node):
			return Outcome.NONE
		tackle_attempted.emit(carrier_node, tackler_node, attempt)
		if _join_pile(tackler_node):
			return Outcome.NONE
		_finish_grab_down()
		return Outcome.WRAP
	if blocking != null and blocking.blocks_tackle(tackler_node, carrier_node):
		return Outcome.NONE
	if is_hurdled(tackler_node):
		return Outcome.NONE
	if _in_wall_iframes(carrier_node):
		tackle_attempted.emit(carrier_node, tackler_node, attempt)
		tackle_resolved.emit(carrier_node, tackler_node, Outcome.BROKEN_TACKLE)
		wall_iframes_beat_tackle.emit(carrier_node, tackler_node)
		return Outcome.BROKEN_TACKLE
	# Snapshot before any listener runs (#669 lesson, issue #680): a juice or
	# slide listener can change body velocity, and the fumble launch must use
	# the contact moment.
	var snapshot := _fumble_snapshot(carrier_node, tackler_node)
	tackle_attempted.emit(carrier_node, tackler_node, attempt)
	var outcome := Outcome.BROKEN_TACKLE
	var carrier_team := _team_of(carrier_node)
	if _armor_carrier != carrier_node:
		_armor_carrier = carrier_node
		_armor_charges_left = tuning.yeet_armor_charges
	# The cash-in boost goes on a copy: callers reuse one TackleParticipant for
	# every defender who tries, so boosting the caller's object would compound.
	var bt_scale := (yeet.rating_scale(carrier_team) if yeet != null else 1.0) \
			* _catch_up_scale(catch_up_break_tackle_scales, carrier_team)
	var contest_carrier := carrier
	if bt_scale != 1.0 and carrier != null:
		contest_carrier = TackleParticipant.create(carrier.mass_kg, carrier.speed_mps,
				minf(carrier.break_tackle * bt_scale, 100.0),
				carrier.strength, carrier.tackling, carrier.hit_power)
	var evaded := _evaded_by_move(carrier_node, tackler_node, attempt, contest_carrier, tackler)
	var armor_bounced := false
	if not evaded:
		outcome = resolve_contest(contest_carrier, tackler, tuning, rng, attempt, nearby_defenders,
				_contest_breaks_this_play if _contest_breaks_carrier == carrier_node else 0)
		if is_down_outcome(outcome):
			var gang_bypass := nearby_defenders > 0 and tuning.gang_tackle_bypass_armor
			if tuning.yeet_break_every_one_on_one:
				# Yeet mode (#789): every one-on-one tackle bounces off, and the
				# tackler is thrown back as with the armor. It replaces the older
				# one-charge armor and the one unstoppable tackle below.
				if yeet != null and yeet_breaks_tackle(yeet.is_active(carrier_team),
						yeet.is_active(_team_of(tackler_node)), nearby_defenders, tuning) \
						and (tuning.yeet_breaks_per_play <= 0 or _yeet_breaks_this_play < tuning.yeet_breaks_per_play):
					_yeet_breaks_this_play += 1
					_knock_back_defender(carrier_node, tackler_node, tuning.yeet_armor_knockback_mps)
					broken_tackle_contact.emit(carrier_node, tackler_node, true)
					armor_bounced = true
					outcome = Outcome.BROKEN_TACKLE
			elif _is_human_controlled(carrier_node) and tuning.yeet_auto_break_first:
				if not gang_bypass and _has_yeet_armor(carrier_node, carrier_team):
					_armor_charges_left -= 1
					_knock_back_defender(carrier_node, tackler_node, tuning.yeet_armor_knockback_mps)
					broken_tackle_contact.emit(carrier_node, tackler_node, true)
					armor_bounced = true
					outcome = Outcome.BROKEN_TACKLE
			elif yeet != null and yeet.consume_unstoppable(carrier_team):
				outcome = Outcome.BROKEN_TACKLE
	var slam_scale := 1.0
	var slammed := false
	if is_down_outcome(outcome) and outcome != Outcome.WALL_PIN and arena != null:
		var wall := wall_slam_side(carrier_node.global_position, tackler_node.global_position,
				tackler.speed_mps if tackler != null else 0.0, arena.total_width_m() / 2.0, tuning)
		if wall >= 0:
			slam_scale = wall_slam_fumble_scale(tackler.hit_power if tackler != null else 50.0, tuning)
			slammed = true
			wall_slam_tackle.emit(carrier_node, tackler_node, wall)
	var tackler_team := _team_of(tackler_node)
	if outcome == Outcome.BIG_HIT and carrier_node is PlayerController \
			and (carrier_node as PlayerController).is_in_knockout_window():
		var carrier_ctrl := carrier_node as PlayerController
		var stride_tuning: CatchStrideTuning = carrier_ctrl.catch_stride_tuning
		if stride_tuning != null and stride_tuning.knockout_drop_chance > 0.0 \
				and fumble_rng.randf() < stride_tuning.knockout_drop_chance:
			carrier_ctrl.clear_knockout_window()
			var ko_closing := HitTier.closing_speed(carrier_node, tackler_node,
					contest_carrier.speed_mps if contest_carrier != null else 0.0,
					tackler.speed_mps if tackler != null else 0.0)
			var ko_approach_deg := ContactEvent.approach_angle_deg(tackler_node, carrier_node)
			tackle_resolved.emit(carrier_node, tackler_node, Outcome.BIG_HIT)
			var ko_tier := HitTier.classify(ko_closing, tackler_advantage(contest_carrier, tackler, tuning),
					Outcome.BIG_HIT, hit_tier_tuning)
			hit_landed.emit(carrier_node, tackler_node, Outcome.BIG_HIT, ko_tier, ko_closing)
			contact_made.emit(ContactEvent.tackle(tackler_node, carrier_node, Outcome.BIG_HIT, ko_tier,
					ko_closing, ko_approach_deg))
			knockout_drop.emit(carrier_node, tackler_node)
			_knock_back(carrier_node, tackler_node)
			_bus().match_play_ended.emit()
			return Outcome.BIG_HIT
	# The contact telemetry is measured BEFORE tackle_resolved fires: the
	# paired-slide listener (#572) then gives both bodies the same planar
	# velocity, so reading the bodies afterwards reports zero relative speed
	# and every wrap read LIGHT (issue #669). The signal order is unchanged.
	# The fumble launch uses the same closing speed (issue #680).
	var closing := HitTier.closing_speed(carrier_node, tackler_node,
			contest_carrier.speed_mps if contest_carrier != null else 0.0,
			tackler.speed_mps if tackler != null else 0.0)
	var effective_fumble_scale := fumble_scale * slam_scale \
			* _catch_up_scale(catch_up_offense_fumble_scales, carrier_team) \
			* _catch_up_scale(catch_up_defense_fumble_scales, tackler_team) \
			* _yeet_fumble_scale(carrier_team, tackler_team)
	if is_down_outcome(outcome) and outcome != Outcome.WALL_PIN \
			and fumble_rng.randf() < minf(fumble_chance(outcome, attempt, tuning, _turbo_of(carrier_node),
					_is_in_style_move(carrier_node), _is_taunting(carrier_node)) * effective_fumble_scale, 1.0):
		outcome = Outcome.FUMBLE
		tackle_resolved.emit(carrier_node, tackler_node, outcome)
		if tuning.fumble_stumbles_carrier:
			# A tackle fumble stumbles the carrier (issue #680): he must not run
			# onto his own loose ball at full speed. Strips leave him alone.
			_start_stumble(carrier_node)
		_emit_forced_fumble(carrier_node, tackler_node, closing, snapshot, false)
		return outcome
	# Haymaker: a one-on-one wrap that kept the ball grabs first (a wall slam or a
	# fumble above finishes at once).
	if outcome == Outcome.WRAP and not slammed and _can_grab(carrier_node, attempt, nearby_defenders):
		_start_grab(carrier_node, contest_carrier, tackler_node, tackler)
		return Outcome.NONE
	var approach_deg := ContactEvent.approach_angle_deg(tackler_node, carrier_node)
	tackle_resolved.emit(carrier_node, tackler_node, outcome)
	if is_down_outcome(outcome):
		if outcome == Outcome.WRAP or outcome == Outcome.BIG_HIT:
			var tier := HitTier.classify(closing, tackler_advantage(contest_carrier, tackler, tuning),
					outcome, hit_tier_tuning)
			hit_landed.emit(carrier_node, tackler_node, outcome, tier, closing)
			contact_made.emit(ContactEvent.tackle(tackler_node, carrier_node, outcome, tier,
					closing, approach_deg))
		if outcome == Outcome.WRAP and not (carrier_node is PlayerController and (carrier_node as PlayerController).is_tackle_sliding()):
			TackleMotion.start_paired_slide(carrier_node, tackler_node, outcome)
		_mark_down(carrier_node, outcome)
		if outcome == Outcome.BIG_HIT:
			_knock_back(carrier_node, tackler_node, slammed)
			_drive_through(carrier_node, tackler_node)
	else:
		if outcome == Outcome.BROKEN_TACKLE and not evaded and not armor_bounced:
			_knock_back_defender(carrier_node, tackler_node, tuning.broken_tackle_knockback_mps)
			if tuning.broken_tackle_stumbles_carrier:
				# The hit still cost him: he staggers through it (tackle feel).
				_start_stumble(carrier_node)
			if _contest_breaks_carrier != carrier_node:
				_contest_breaks_carrier = carrier_node
				_contest_breaks_this_play = 0
			_contest_breaks_this_play += 1
			if tuning.broken_tackle_knocks_down:
				# He stiff-arms or trucks through and the tackler hits the turf.
				tackler_mowed_down.emit(carrier_node, tackler_node)
				_knock_down(carrier_node, tackler_node, false)
			broken_tackle_contact.emit(carrier_node, tackler_node, false)
		elif outcome == Outcome.STUMBLE:
			_start_stumble(carrier_node)
		if attempt == Attempt.DIVE and outcome != Outcome.NONE and outcome != Outcome.FUMBLE:
			_start_dive_recover(tackler_node)
	return outcome


## Which sideline wall (ArenaData.Wall.LEFT_SIDE at +x, RIGHT_SIDE at -x) a
## tackle drives the carrier into (#475), or -1 for none. The carrier must be
## within wall_slam_proximity_m of the wall, the tackler on the field side of him
## and moving at least wall_slam_min_closing_mps. Pure: positions are world
## meters, half_width_m is half the field's width.
static func wall_slam_side(carrier_pos: Vector3, tackler_pos: Vector3, tackler_speed_mps: float,
		half_width_m: float, t: TackleTuning) -> int:
	if t == null or not t.wall_slam_enabled or half_width_m <= 0.0:
		return -1
	if tackler_speed_mps < t.wall_slam_min_closing_mps:
		return -1
	var side := 1.0 if carrier_pos.x >= 0.0 else -1.0
	if half_width_m - absf(carrier_pos.x) > t.wall_slam_proximity_m:
		return -1
	# He has to push toward the wall: the tackler is on the field side of him.
	if tackler_pos.x * side >= carrier_pos.x * side:
		return -1
	return ArenaData.Wall.LEFT_SIDE if side > 0.0 else ArenaData.Wall.RIGHT_SIDE


## The fumble-chance multiplier of a wall-slam tackle: wall_slam_fumble_multiplier,
## moved by the tackler's hit power (0 to 100, 50 is neutral).
static func wall_slam_fumble_scale(hit_power: float, t: TackleTuning) -> float:
	var swing := (clampf(hit_power, 0.0, 100.0) - 50.0) / 50.0
	return maxf(t.wall_slam_fumble_multiplier * (1.0 + t.wall_slam_hit_power_scale * swing), 1.0)


## The fumble's flat hit direction (unit, issue #680): the tackler-to-carrier
## line, blended with the tackler's own run direction by
## tuning.fumble_hit_velocity_blend, so an angled hit pushes the ball partly
## along the tackler's path. If the two bodies overlap (the line is under 5 cm)
## it falls back to the tackler's run, then the carrier's run, then the
## carrier's facing; no fallback is random. Pure.
static func fumble_hit_direction(carrier_pos: Vector3, tackler_pos: Vector3,
		tackler_velocity: Vector3, carrier_velocity: Vector3, carrier_facing: Vector3,
		t: TackleTuning) -> Vector3:
	var blend := t.fumble_hit_velocity_blend if t != null else 0.0
	var tackler_run := Vector3(tackler_velocity.x, 0.0, tackler_velocity.z)
	var line := Vector3(carrier_pos.x - tackler_pos.x, 0.0, carrier_pos.z - tackler_pos.z)
	if line.length() >= 0.05:
		var d := line.normalized()
		if blend > 0.0 and tackler_run.length_squared() > 0.0001:
			d = (d * (1.0 - blend) + tackler_run.normalized() * blend).normalized()
		return d
	# Overlapping bodies: the contact line is useless, so run the fallbacks.
	if tackler_run.length_squared() > 0.0001:
		return tackler_run.normalized()
	var carrier_run := Vector3(carrier_velocity.x, 0.0, carrier_velocity.z)
	if carrier_run.length_squared() > 0.0001:
		return carrier_run.normalized()
	var facing := Vector3(carrier_facing.x, 0.0, carrier_facing.z)
	if facing.length_squared() > 0.0001:
		return facing.normalized()
	return Vector3.BACK


## The loose ball's launch velocity for a forced fumble (issue #680): the ball
## keeps a share of the carrier's run, gets a push along the hit that grows
## with the closing speed, is scattered by a seeded angle and speed jitter, and
## pops low. A strip scales the push by tuning.fumble_strip_push_scale. Pure:
## exactly two draws from scatter_rng when tuning.fumble_directional is on,
## none when it is off, and rng / fumble_rng are never touched, so every tackle
## contest and fumble roll of a seeded game stays where it was.
static func fumble_launch_velocity(carrier_pos: Vector3, tackler_pos: Vector3,
		carrier_velocity: Vector3, tackler_velocity: Vector3, carrier_facing: Vector3,
		closing_speed_mps: float, is_strip: bool, t: TackleTuning,
		scatter_rng: RandomNumberGenerator) -> Vector3:
	var carry_share := t.fumble_carry_share if t != null else 0.0
	var pop := t.fumble_pop_mps if t != null else 0.0
	if t == null or not t.fumble_directional:
		# Today's formula: only the carrier's run, no hit, no scatter.
		var legacy := Vector3(carrier_velocity.x, 0.0, carrier_velocity.z) * carry_share
		legacy.y = pop
		return legacy
	var flat := Vector3(carrier_velocity.x, 0.0, carrier_velocity.z) * carry_share
	var push := minf(t.fumble_hit_base_mps + t.fumble_hit_closing_share * maxf(closing_speed_mps, 0.0),
			t.fumble_hit_max_mps)
	if is_strip:
		push *= t.fumble_strip_push_scale
	flat += fumble_hit_direction(carrier_pos, tackler_pos, tackler_velocity,
			carrier_velocity, carrier_facing, t) * push
	if t.fumble_max_flat_mps > 0.0 and flat.length() > t.fumble_max_flat_mps:
		flat = flat.normalized() * t.fumble_max_flat_mps
	if scatter_rng != null:
		flat = flat.rotated(Vector3.UP,
				deg_to_rad(scatter_rng.randf_range(-t.fumble_scatter_deg, t.fumble_scatter_deg))) \
				* (1.0 + scatter_rng.randf_range(-t.fumble_speed_jitter, t.fumble_speed_jitter))
	return Vector3(flat.x, pop, flat.z)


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
	if not _live or _down_this_play or tuning == null or not _holds_ball(carrier_node):
		return Outcome.NONE
	if blocking != null and blocking.blocks_tackle(tackler_node, carrier_node):
		return Outcome.NONE
	if is_hurdled(tackler_node):
		return Outcome.NONE
	if _in_wall_iframes(carrier_node):
		strip_attempted.emit(carrier_node, tackler_node)
		tackle_resolved.emit(carrier_node, tackler_node, Outcome.BROKEN_TACKLE)
		wall_iframes_beat_tackle.emit(carrier_node, tackler_node)
		return Outcome.BROKEN_TACKLE
	# Snapshot before any listener runs (issue #680): strip_attempted goes out
	# before the roll, and the launch must use the contact moment.
	var snapshot := _fumble_snapshot(carrier_node, tackler_node)
	var closing := HitTier.closing_speed(carrier_node, tackler_node,
			carrier.speed_mps if carrier != null else 0.0,
			tackler.speed_mps if tackler != null else 0.0)
	strip_attempted.emit(carrier_node, tackler_node)
	var outcome := Outcome.BROKEN_TACKLE
	var guaranteed := yeet != null and yeet.consume_guaranteed_strip(_team_of(tackler_node))
	var effective_fumble_scale := fumble_scale \
			* _catch_up_scale(catch_up_offense_fumble_scales, _team_of(carrier_node)) \
			* _catch_up_scale(catch_up_defense_fumble_scales, _team_of(tackler_node)) \
			* _yeet_fumble_scale(_team_of(carrier_node), _team_of(tackler_node))
	if guaranteed or fumble_rng.randf() < minf(
			strip_chance(carrier, tackler, tuning, _is_taunting(carrier_node)) * effective_fumble_scale, 1.0):
		outcome = Outcome.FUMBLE
	tackle_resolved.emit(carrier_node, tackler_node, outcome)
	if outcome == Outcome.FUMBLE:
		_emit_forced_fumble(carrier_node, tackler_node, closing, snapshot, true)
	return outcome


func _team_of(node: Variant) -> int:
	if not team_of.is_valid() or typeof(node) != TYPE_OBJECT or not is_instance_valid(node):
		return -1
	return int(team_of.call(node))


func _catch_up_scale(scales: Array[float], team: int) -> float:
	if team >= 0 and team < scales.size():
		return scales[team]
	return 1.0


## Reads both bodies' flat positions, velocities and the carrier's facing into
## one snapshot before any listener can change them (issue #680). Freed bodies
## read as zeros.
static func _fumble_snapshot(carrier_node: Node3D, tackler_node: Node3D) -> Dictionary:
	var snapshot := {
		"carrier_pos": Vector3.ZERO,
		"carrier_vel": Vector3.ZERO,
		"carrier_facing": Vector3.BACK,
		"tackler_pos": Vector3.ZERO,
		"tackler_vel": Vector3.ZERO,
	}
	if carrier_node != null and is_instance_valid(carrier_node):
		snapshot["carrier_pos"] = carrier_node.global_position
		snapshot["carrier_facing"] = carrier_node.global_basis.z
		var body := carrier_node as CharacterBody3D
		if body != null:
			snapshot["carrier_vel"] = body.velocity
	if tackler_node != null and is_instance_valid(tackler_node):
		snapshot["tackler_pos"] = tackler_node.global_position
		var tackler_body := tackler_node as CharacterBody3D
		if tackler_body != null:
			snapshot["tackler_vel"] = tackler_body.velocity
	return snapshot


## Builds the launch from the pre-tackle snapshot with the pure function
## (issue #680) and emits it. velocity is the loose ball's launch velocity.
func _emit_forced_fumble(carrier_node: Node3D, tackler_node: Node3D,
		closing_speed_mps: float, snapshot: Dictionary, is_strip: bool) -> void:
	var v := fumble_launch_velocity(snapshot["carrier_pos"], snapshot["tackler_pos"],
			snapshot["carrier_vel"], snapshot["tackler_vel"], snapshot["carrier_facing"],
			closing_speed_mps, is_strip, tuning, fumble_scatter_rng)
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
		if not (carrier is PlayerController and (carrier as PlayerController).is_tackle_sliding()):
			TackleMotion.start_paired_slide(carrier, defender, Outcome.WALL_PIN)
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
	var beaten := false
	if moves.is_evading():
		var lunge_reach := tuning.lunge_reach_m if tuning != null else 0.0
		var range_limit := lunge_reach
		if move == CarrierMoves.State.JUKE and moves.tuning != null:
			range_limit = maxf(moves.freeze_range_m(), lunge_reach)
		elif move == CarrierMoves.State.SPIN and moves.tuning != null:
			range_limit = maxf(moves.tuning.spin_iframe_range_m, lunge_reach)
		beaten = range_limit <= 0.0 or dist <= range_limit
	if not beaten:
		beaten = moves.evades(attempt, dist, rng, 50.0, moves.side_fraction(offset), mass_ratio)
	if beaten:
		var styled := moves.is_style_evade()
		move_beat_tackle.emit(carrier_node, tackler_node, move)
		# The move records the whiff for the style scorer itself (#636), so the
		# record keeps the look and style credit the move had at this moment.
		moves.record_beat_tackle()
		if (move == CarrierMoves.State.JUKE or move == CarrierMoves.State.SPIN) \
				and carrier_node.has_method("reward_ankle_breaker"):
			carrier_node.call("reward_ankle_breaker")
		if move == CarrierMoves.State.STIFF_ARM and moves.is_in_style_move():
			_toss(carrier_node, tackler_node, moves.tuning)
		elif move == CarrierMoves.State.HURDLE \
				or (styled and moves.tuning != null and moves.tuning.style_beat_knocks_down):
			# A style move leaves the beaten tackler on the turf (decision 0022).
			_knock_down(carrier_node, tackler_node)
	return beaten


## True while a hurdle has this tackler flat on the turf (#514), not while he is
## getting up. PlayerVisual shows the fall and the get-up from this.
func is_hurdled(body: Variant) -> bool:
	if typeof(body) != TYPE_OBJECT or not is_instance_valid(body):
		return false
	var entry: Variant = _hurdled.get(body.get_instance_id())
	return entry != null and tuning != null and float(entry["left_s"]) > tuning.hurdle_getup_s


## True from the hurdle until he is fully back up, getting up included.
func is_getting_up_from_hurdle(body: Variant) -> bool:
	if typeof(body) != TYPE_OBJECT or not is_instance_valid(body):
		return false
	return _hurdled.has(body.get_instance_id())


## Speed scale for a hurdled tackler (#514): 0 while flat on the turf,
## hurdle_getup_speed_scale while getting up, or 1 when not hurdled.
func hurdle_hold_scale(body: Variant) -> float:
	if is_hurdled(body):
		return 0.0
	if is_getting_up_from_hurdle(body) and tuning != null:
		return tuning.hurdle_getup_speed_scale
	return 1.0


## A hurdle beat this tackler: down for hurdle_knockdown_s, then slowly up.
func _knock_down(carrier_node: Node3D, tackler_node: Node3D, report_hurdle := true) -> void:
	if tuning.hurdle_knockdown_s <= 0.0 or tackler_node == null \
			or not is_instance_valid(tackler_node) or is_getting_up_from_hurdle(tackler_node):
		return
	_hurdled[tackler_node.get_instance_id()] = {
		"body": tackler_node,
		"left_s": tuning.hurdle_knockdown_s + tuning.hurdle_getup_s,
	}
	_set_hold(tackler_node, 0.0)
	set_physics_process(true)
	if report_hurdle:
		tackler_hurdled.emit(carrier_node, tackler_node)


func _physics_process(delta: float) -> void:
	for id: int in _hurdled.keys():
		var entry: Dictionary = _hurdled[id]
		var body = entry["body"]
		if not is_instance_valid(body):
			_hurdled.erase(id)
			continue
		entry["left_s"] = float(entry["left_s"]) - delta
		if float(entry["left_s"]) <= 0.0:
			_hurdled.erase(id)
			_sync_hold(body)
			tackler_up.emit(body)
		else:
			_sync_hold(body)
	for id: int in _dive_recovering.keys():
		var entry: Dictionary = _dive_recovering[id]
		var body = entry["body"]
		if not is_instance_valid(body):
			_dive_recovering.erase(id)
			continue
		entry["left_s"] = float(entry["left_s"]) - delta
		if float(entry["left_s"]) <= 0.0:
			_dive_recovering.erase(id)
			_sync_hold(body)
		else:
			_sync_hold(body)
	for id: int in _stumbling.keys():
		var entry: Dictionary = _stumbling[id]
		var body = entry["body"]
		if not is_instance_valid(body):
			_stumbling.erase(id)
			continue
		entry["left_s"] = float(entry["left_s"]) - delta
		if float(entry["left_s"]) <= 0.0:
			_stumbling.erase(id)
			_sync_hold(body)
		else:
			_sync_hold(body)
	if not manual_grab_step:
		step_grab(delta)
		step_throw(delta)
	if _hurdled.is_empty() and _dive_recovering.is_empty() and _stumbling.is_empty() \
			and _grab.is_empty() and _throw.is_empty():
		set_physics_process(false)


## Starts post-dive speed debuff for a tackler whose dive tackle did not down the carrier.
func _start_dive_recover(tackler_node: Node3D) -> void:
	if tuning == null or tuning.dive_recover_s <= 0.0 or tackler_node == null \
			or not is_instance_valid(tackler_node):
		return
	_dive_recovering[tackler_node.get_instance_id()] = {
		"body": tackler_node,
		"left_s": tuning.dive_recover_s,
	}
	_sync_hold(tackler_node)
	set_physics_process(true)


## Starts post-stumble speed dip for a carrier after a STUMBLE outcome (#572).
func _start_stumble(carrier_node: Node3D) -> void:
	if tuning == null or tuning.stumble_recover_s <= 0.0 or tuning.stumble_speed_scale >= 1.0 \
			or carrier_node == null or not is_instance_valid(carrier_node):
		return
	_stumbling[carrier_node.get_instance_id()] = {
		"body": carrier_node,
		"left_s": tuning.stumble_recover_s,
	}
	_sync_hold(carrier_node)
	set_physics_process(true)


## True while this tackler has an active post-dive speed debuff.
## The speed cap Tackle puts on this body (#514, #535, #572): the lower of the hurdle
## knockdown / get-up scale, post-dive slowdown, and stumble speed dip, or 1 when none apply.
## Blocking applies it each frame so its own reset never frees a slowed tackler.
func hold_scale_for(body: Variant) -> float:
	var scale := hurdle_hold_scale(body)
	if is_dive_recovering(body) and tuning != null:
		scale = minf(scale, tuning.dive_recover_speed_scale)
	if is_stumbling(body) and tuning != null:
		scale = minf(scale, tuning.stumble_speed_scale)
	if (is_grabbed(body) or is_grabbing(body) or is_piling(body)) and tuning != null:
		scale = minf(scale, tuning.grab_speed_scale)
	return scale


func is_dive_recovering(body: Variant) -> bool:
	if typeof(body) != TYPE_OBJECT or not is_instance_valid(body):
		return false
	return _dive_recovering.has(body.get_instance_id())


## True while this carrier is recovering from a STUMBLE outcome (#572).
func is_stumbling(body: Variant) -> bool:
	if typeof(body) != TYPE_OBJECT or not is_instance_valid(body):
		return false
	return _stumbling.has(body.get_instance_id())


## Puts every hurdled, dive-recovering, or stumbling player back to normal speed now.
func _release_hurdled() -> void:
	var to_sync: Array[Node3D] = []
	for id: int in _hurdled.keys():
		var body = _hurdled[id]["body"]
		if is_instance_valid(body):
			to_sync.append(body)
	for id: int in _dive_recovering.keys():
		var body = _dive_recovering[id]["body"]
		if is_instance_valid(body) and not to_sync.has(body):
			to_sync.append(body)
	for id: int in _stumbling.keys():
		var body = _stumbling[id]["body"]
		if is_instance_valid(body) and not to_sync.has(body):
			to_sync.append(body)
	_hurdled.clear()
	_dive_recovering.clear()
	_stumbling.clear()
	for body in to_sync:
		_sync_hold(body)
	set_physics_process(false)


func _sync_hold(body: Node3D) -> void:
	var scale := 1.0
	if blocking != null and is_instance_valid(blocking) and blocking.is_held(body) \
			and blocking.tuning != null:
		scale = minf(scale, blocking.tuning.held_speed_scale)
	if is_getting_up_from_hurdle(body):
		scale = minf(scale, hurdle_hold_scale(body))
	if is_dive_recovering(body) and tuning != null:
		scale = minf(scale, tuning.dive_recover_speed_scale)
	if is_stumbling(body) and tuning != null:
		scale = minf(scale, tuning.stumble_speed_scale)
	if (is_grabbed(body) or is_grabbing(body) or is_piling(body)) and tuning != null:
		scale = minf(scale, tuning.grab_speed_scale)
	_set_hold(body, scale)


static func _set_hold(body: Node3D, scale: float) -> void:
	var movement: Variant = body.get("movement")
	if movement != null:
		movement.hold_scale = scale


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


## True once Yeet mode has bounced its yeet_breaks_per_play one-on-one tackles
## this play (decision 0023): the next one lands. The glow dims to show it.
func yeet_shrug_spent() -> bool:
	return tuning != null and tuning.yeet_break_every_one_on_one and tuning.yeet_breaks_per_play > 0 \
			and _yeet_breaks_this_play >= tuning.yeet_breaks_per_play


## Yeet mode on offense (#789, decision 0021): true when a down outcome should
## bounce off. The carrier's team is active, the tackler's is not (both active
## cancel out), and the tackle is one-on-one: no other defender within
## gang_tackle_radius_m, unless gang tackles do not beat Yeet mode.
static func yeet_breaks_tackle(carrier_active: bool, tackler_active: bool, nearby_defenders: int,
		t: TackleTuning) -> bool:
	if t == null or not t.yeet_break_every_one_on_one or not carrier_active or tackler_active:
		return false
	return nearby_defenders <= 0 or not t.gang_tackle_bypass_armor


## Yeet mode on defense (#789): the fumble and strip chance multiplier, above 1
## only when the tackler's team is active and the carrier's is not.
static func yeet_defense_fumble_scale(carrier_active: bool, tackler_active: bool, t: TackleTuning) -> float:
	if t == null or not tackler_active or carrier_active:
		return 1.0
	return maxf(t.yeet_defense_fumble_scale, 1.0)


func _yeet_fumble_scale(carrier_team: int, tackler_team: int) -> float:
	if yeet == null:
		return 1.0
	return yeet_defense_fumble_scale(yeet.is_active(carrier_team), yeet.is_active(tackler_team), tuning)


func _has_yeet_armor(carrier_node: Node3D, carrier_team: int) -> bool:
	if not tuning.yeet_auto_break_first or _armor_charges_left <= 0:
		return false
	if yeet == null or not yeet.is_active(carrier_team):
		return false
	return _is_human_controlled(carrier_node)


static func _is_human_controlled(node: Variant) -> bool:
	return typeof(node) == TYPE_OBJECT and is_instance_valid(node) \
			and (node as Object).get(&"human_controlled") == true


## Knocks the defender back away from the carrier at speed_mps (#459, #572).
func _knock_back_defender(carrier_node: Node3D, tackler_node: Node3D, speed_mps: float) -> void:
	if speed_mps <= 0.0 or tackler_node == null \
			or not is_instance_valid(tackler_node) or not tackler_node.has_method(&"apply_knockback"):
		return
	var wall := tackler_node.get(&"wall_moves") as WallMoves
	if wall != null and wall.state != WallMoves.State.NONE:
		return
	var away := Vector3.ZERO
	if carrier_node != null and is_instance_valid(carrier_node):
		away = tackler_node.global_position - carrier_node.global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = carrier_node.global_basis.x if carrier_node != null and is_instance_valid(carrier_node) else Vector3.BACK
	var v := away.normalized() * speed_mps
	tackler_node.call(&"apply_knockback", v)


## A big hit's tackler drives on through the spot where the carrier was (tackle
## feel): he slides on along the hit line at big_hit_drive_through_share of his
## speed (at least big_hit_drive_through_min_mps), steering off, until the
## next snap stops the slide. 0 share leaves him as he was.
func _drive_through(carrier_node: Node3D, tackler_node: Node3D) -> void:
	if tuning.big_hit_drive_through_share <= 0.0 or not (tackler_node is PlayerController) \
			or carrier_node == null or not is_instance_valid(carrier_node):
		return
	var tackler := tackler_node as PlayerController
	if tackler.is_tackle_sliding():
		return
	var wall := tackler.get(&"wall_moves") as WallMoves
	if wall != null and wall.state != WallMoves.State.NONE:
		return
	tackler.start_tackle_slide(drive_through_velocity(carrier_node.global_position,
			tackler.global_position, tackler.velocity, tuning), tuning.big_hit_drive_through_decel_mps2)


## The tackler's follow-through after a big hit: along the tackler-to-carrier
## line (his own run when the bodies overlap) at share x his flat speed, never
## under the minimum. Pure.
static func drive_through_velocity(carrier_pos: Vector3, tackler_pos: Vector3,
		tackler_velocity: Vector3, t: TackleTuning) -> Vector3:
	var run := Vector3(tackler_velocity.x, 0.0, tackler_velocity.z)
	var line := Vector3(carrier_pos.x - tackler_pos.x, 0.0, carrier_pos.z - tackler_pos.z)
	var dir := line.normalized() if line.length() >= 0.05 \
			else (run.normalized() if run.length_squared() > 0.0001 else Vector3.BACK)
	var speed := maxf(run.length() * t.big_hit_drive_through_share, t.big_hit_drive_through_min_mps)
	if t.big_hit_drive_through_max_m > 0.0:
		# v^2 / (2 decel) is how far the slide goes: cap it so the planted clip is not skated across.
		speed = minf(speed, sqrt(2.0 * t.big_hit_drive_through_decel_mps2 * t.big_hit_drive_through_max_m))
	return dir * speed


## A big hit sends the carrier flying along the hit (issue #277): away from the
## tackler on the flat, with an upward pop. A wall slam pops him higher (#785).
func _knock_back(carrier_node: Node3D, tackler_node: Node3D, wall_slam := false) -> void:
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
	if wall_slam and tuning.wall_slam_knockback_pop_mps > 0.0:
		v.y = tuning.wall_slam_knockback_pop_mps
	carrier_node.call(&"apply_knockback", v)


static func _moves_of(carrier_node: Variant) -> CarrierMoves:
	if typeof(carrier_node) != TYPE_OBJECT or not is_instance_valid(carrier_node):
		return null
	return (carrier_node as Object).get("carrier_moves") as CarrierMoves


static func _is_in_style_move(carrier_node: Variant) -> bool:
	var moves := _moves_of(carrier_node)
	if moves != null and moves.is_in_style_move():
		return true
	# A signature style run (Turbo + Style held, issue #394) carries the same risk.
	return typeof(carrier_node) == TYPE_OBJECT and is_instance_valid(carrier_node) \
			and carrier_node is PlayerController and (carrier_node as PlayerController).is_style_running()


## For the defense AI's hunt (#464): the carrier is taunting, or in a style move or run.
static func carrier_is_taunting(carrier_node: Variant) -> bool:
	return _is_taunting(carrier_node)


static func carrier_is_styling(carrier_node: Variant) -> bool:
	return _is_in_style_move(carrier_node)


## The carrier's Turbo bar, 0 to 1 (1 when it has none).
static func carrier_turbo(carrier_node: Variant) -> float:
	return _turbo_of(carrier_node)


static func _is_taunting(carrier_node: Variant) -> bool:
	var moves := _moves_of(carrier_node)
	return moves != null and moves.is_taunting()


# --- Grab and break free (Haymaker) ---

## True while this carrier is held in a grab.
func is_grabbed(body: Variant) -> bool:
	return not _grab.is_empty() and typeof(body) == TYPE_OBJECT and is_instance_valid(body) \
			and _grab["carrier"] == body


## True while this defender holds the carrier in a grab.
func is_grabbing(body: Variant) -> bool:
	return not _grab.is_empty() and typeof(body) == TYPE_OBJECT and is_instance_valid(body) \
			and _grab["tackler"] == body


## True while this defender is piled onto the live grab (not the grabber himself).
func is_piling(body: Variant) -> bool:
	return not _grab.is_empty() and typeof(body) == TYPE_OBJECT and is_instance_valid(body) \
			and (_grab["pile"] as Array).has(body)


## The defenders piled onto the live grab, [] when none.
func pile_bodies() -> Array:
	return [] if _grab.is_empty() else (_grab["pile"] as Array).duplicate()


## The defenders who were on the pile when the last grab went down (Haymaker).
func last_pile() -> Array:
	return _last_pile.filter(func(b): return is_instance_valid(b))


## Presses a human carrier needs to break free now: more with defenders piled on.
func grab_presses_now() -> int:
	if tuning == null:
		return 0
	var pile := 0 if _grab.is_empty() else (_grab["pile"] as Array).size()
	return tuning.grab_presses_needed + pile * tuning.grab_pile_extra_presses


## The live grab's [carrier, tackler], or [] when none.
func grab_bodies() -> Array:
	if _grab.is_empty():
		return []
	return [_grab["carrier"], _grab["tackler"]]


## Seconds left in the live grab, 0 when none.
func grab_left_s() -> float:
	return 0.0 if _grab.is_empty() else float(_grab["left_s"])


## Share of the presses a human carrier has made toward breaking free (0..1).
func grab_progress() -> float:
	if _grab.is_empty() or tuning == null or grab_presses_now() <= 0:
		return 0.0
	return clampf(float(_grab["presses"]) / float(grab_presses_now()), 0.0, 1.0)


## One mash press by the grabbed carrier. Breaks free on the last press needed.
## Public for tests and for any input path that counts presses itself.
func grab_mash() -> void:
	if _grab.is_empty() or tuning == null:
		return
	_grab["presses"] = int(_grab["presses"]) + 1
	if int(_grab["presses"]) >= grab_presses_now():
		_escape_grab()


## One frame of the live grab: reads a human carrier's mash presses, runs a CPU
## carrier's escape, and downs the carrier when the window runs out.
func step_grab(delta: float) -> void:
	if _grab.is_empty():
		return
	var carrier = _grab["carrier"]
	var tackler = _grab["tackler"]
	if not is_instance_valid(carrier) or not is_instance_valid(tackler) or not _live or _down_this_play:
		_clear_grab(false)
		return
	# The carrier pitched the ball away (a lateral) or lost it: the grab is over.
	if carrier.has_method(&"is_carrier") and not carrier.call(&"is_carrier"):
		_clear_grab(false)
		return
	if bool(carrier.get(&"human_controlled")) and carrier.has_method(&"read_action_held"):
		for action: StringName in GRAB_MASH_ACTIONS:
			var held: bool = carrier.call(&"read_action_held", action)
			if held and not bool(_grab_held.get(action, false)):
				grab_mash()
				if _grab.is_empty():
					return
			_grab_held[action] = held
	_grab["left_s"] = float(_grab["left_s"]) - delta
	var elapsed := tuning.grab_window_s - float(_grab["left_s"])
	var escape_at := float(_grab["cpu_escape_at_s"])
	if escape_at >= 0.0 and elapsed >= escape_at:
		_escape_grab()
		return
	var throw_at := float(_grab["cpu_throw_at_s"])
	if throw_at >= 0.0 and elapsed >= throw_at:
		grab_throw()
		return
	if float(_grab["left_s"]) <= 0.0:
		_finish_grab_down()
		return
	_sync_hold(carrier)
	_sync_hold(tackler)
	for body in _grab["pile"]:
		if is_instance_valid(body):
			_sync_hold(body)


func _can_grab(carrier_node: Node3D, attempt: Attempt, nearby_defenders: int) -> bool:
	if not grab_enabled or tuning == null or tuning.grab_window_s <= 0.0 or tuning.grab_presses_needed < 1:
		return false
	# A dive finishes at once; so does one already grabbed, and a gang tackle
	# unless gang grabs are on.
	if attempt == Attempt.DIVE or not _grab.is_empty():
		return false
	if nearby_defenders > 0 and not tuning.grab_gang_tackles:
		return false
	return carrier_node is PlayerController \
			and (not grab_requires_floor or (carrier_node as PlayerController).is_on_floor())


func _start_grab(carrier_node: Node3D, carrier: TackleParticipant, tackler_node: Node3D,
		tackler: TackleParticipant) -> void:
	var closing := HitTier.closing_speed(carrier_node, tackler_node,
			carrier.speed_mps if carrier != null else 0.0, tackler.speed_mps if tackler != null else 0.0)
	var escape_at := -1.0
	if not bool(carrier_node.get(&"human_controlled")) and tuning.grab_cpu_escape_chance > 0.0:
		var bt := carrier.break_tackle if carrier != null else 50.0
		if grab_rng.randf() < clampf(tuning.grab_cpu_escape_chance * bt / 50.0, 0.0, 1.0):
			escape_at = tuning.grab_window_s * grab_rng.randf_range(0.35, 0.8)
	var throw_at := -1.0
	if not bool(tackler_node.get(&"human_controlled")) and tuning.grab_cpu_throw_chance > 0.0 \
			and grab_rng.randf() < tuning.grab_cpu_throw_chance:
		throw_at = tuning.grab_window_s * grab_rng.randf_range(tuning.grab_cpu_throw_min_frac,
				tuning.grab_cpu_throw_max_frac)
	_grab = {"carrier": carrier_node, "tackler": tackler_node, "left_s": tuning.grab_window_s,
			"presses": 0, "closing": closing, "cpu_escape_at_s": escape_at, "cpu_throw_at_s": throw_at,
			"pile": []}
	_grab_held.clear()
	# Presses already held when the grab starts don't count until released.
	if carrier_node.has_method(&"read_action_held"):
		for action: StringName in GRAB_MASH_ACTIONS:
			_grab_held[action] = carrier_node.call(&"read_action_held", action)
	_sync_hold(carrier_node)
	_sync_hold(tackler_node)
	set_physics_process(true)
	grab_started.emit(carrier_node, tackler_node, tuning.grab_window_s)


## A defender reaches the grabbed carrier and piles on (Haymaker). The first one
## cuts the window to grab_pile_hold_s, or sets off a CPU grabber's planned throw
## at once; each one makes a CPU escape less likely. False when piles are off or
## the pile is full.
func _join_pile(defender: Node3D) -> bool:
	if _grab.is_empty() or tuning == null or tuning.grab_pile_hold_s <= 0.0:
		return false
	var pile: Array = _grab["pile"]
	if pile.size() >= tuning.grab_pile_max:
		return false
	# A CPU grabber who meant to throw does it now, as the pile arrives.
	if pile.is_empty() and float(_grab["cpu_throw_at_s"]) >= 0.0:
		grab_throw()
		return true
	pile.append(defender)
	if pile.size() == 1:
		_grab["left_s"] = minf(float(_grab["left_s"]), tuning.grab_pile_hold_s)
	if float(_grab["cpu_escape_at_s"]) >= 0.0 and grab_rng.randf() >= tuning.grab_pile_escape_scale:
		_grab["cpu_escape_at_s"] = -1.0
	_sync_hold(defender)
	pile_joined.emit(_grab["carrier"], defender, pile.size())
	return true


## The carrier broke free: the grabber (and anyone piled on) is thrown off and the
## play goes on.
func _escape_grab() -> void:
	var carrier: Node3D = _grab["carrier"]
	var tackler: Node3D = _grab["tackler"]
	var pile: Array = (_grab["pile"] as Array).duplicate()
	_clear_grab(true)
	if not is_instance_valid(carrier) or not is_instance_valid(tackler):
		return
	tackle_resolved.emit(carrier, tackler, Outcome.BROKEN_TACKLE)
	_knock_back_defender(carrier, tackler, tuning.grab_escape_knockback_mps)
	broken_tackle_contact.emit(carrier, tackler, false)
	for body in pile:
		if is_instance_valid(body):
			_knock_back_defender(carrier, body, tuning.grab_escape_knockback_mps)
			broken_tackle_contact.emit(carrier, body, false)


## The grabber throws the grabbed carrier to the turf: a big hit that launches him
## along the throw. Returns BIG_HIT, or NONE when there is no grab.
func grab_throw() -> Outcome:
	if _grab.is_empty() or _down_this_play:
		return Outcome.NONE
	var carrier: Node3D = _grab["carrier"]
	var tackler: Node3D = _grab["tackler"]
	_clear_grab(false)
	if not is_instance_valid(carrier) or not is_instance_valid(tackler):
		return Outcome.NONE
	tackle_resolved.emit(carrier, tackler, Outcome.BIG_HIT)
	# A throw always lands as a big hit: the tier floor, not the closing speed.
	var tier := hit_tier_tuning.big_hit_min_tier if hit_tier_tuning != null else HitTier.Tier.HEAVY
	var closing := hit_tier_tuning.tier_min_closing_mps[tier - 1] \
			if hit_tier_tuning != null and tier >= 1 and tier - 1 < hit_tier_tuning.tier_min_closing_mps.size() \
			else 0.0
	hit_landed.emit(carrier, tackler, Outcome.BIG_HIT, tier, closing)
	contact_made.emit(ContactEvent.tackle(tackler, carrier, Outcome.BIG_HIT, tier, closing,
			ContactEvent.approach_angle_deg(tackler, carrier)))
	player_thrown.emit(carrier, tackler)
	_mark_down(carrier, Outcome.BIG_HIT)
	# The thrower hoists him first; he launches on the clip's release frame.
	if tuning.grab_throw_release_s > 0.0:
		_throw = {"carrier": carrier, "tackler": tackler, "left_s": tuning.grab_throw_release_s}
		set_physics_process(true)
	else:
		_knock_back(carrier, tackler)
	return Outcome.BIG_HIT


## True while `body` is hoisted overhead by a throw, before the release.
func is_hoisted(body: Node3D) -> bool:
	return not _throw.is_empty() and _throw["carrier"] == body


## Counts a throw's hoist down and launches the carrier at the release.
func step_throw(delta: float) -> void:
	if _throw.is_empty():
		return
	var carrier = _throw["carrier"]
	var tackler = _throw["tackler"]
	if not is_instance_valid(carrier):
		_throw = {}
		return
	_throw["left_s"] = float(_throw["left_s"]) - delta
	if float(_throw["left_s"]) > 0.0:
		return
	_throw = {}
	_knock_back(carrier, tackler if is_instance_valid(tackler) else null)


## The window ran out (or a second defender arrived): the grab ends in a WRAP down.
func _finish_grab_down() -> void:
	var carrier: Node3D = _grab["carrier"]
	var tackler: Node3D = _grab["tackler"]
	var closing := float(_grab["closing"])
	_last_pile = (_grab["pile"] as Array).duplicate()
	_clear_grab(false)
	if not is_instance_valid(carrier) or not is_instance_valid(tackler) or _down_this_play:
		return
	tackle_resolved.emit(carrier, tackler, Outcome.WRAP)
	var tier := HitTier.classify(closing, 0.0, Outcome.WRAP, hit_tier_tuning)
	hit_landed.emit(carrier, tackler, Outcome.WRAP, tier, closing)
	contact_made.emit(ContactEvent.tackle(tackler, carrier, Outcome.WRAP, tier, closing,
			ContactEvent.approach_angle_deg(tackler, carrier)))
	if not (carrier is PlayerController and (carrier as PlayerController).is_tackle_sliding()):
		TackleMotion.start_paired_slide(carrier, tackler, Outcome.WRAP)
	_mark_down(carrier, Outcome.WRAP)


func _clear_grab(escaped: bool) -> void:
	if _grab.is_empty():
		return
	var carrier = _grab["carrier"]
	var tackler = _grab["tackler"]
	var pile: Array = _grab["pile"]
	_grab = {}
	_grab_held.clear()
	for body in [carrier, tackler] + pile:
		if is_instance_valid(body):
			_sync_hold(body)
	grab_ended.emit(carrier if is_instance_valid(carrier) else null,
			tackler if is_instance_valid(tackler) else null, escaped)


func _mark_down(carrier_node: Node3D, outcome: Outcome) -> void:
	_down_this_play = true
	break_wall_pin()
	carrier_down.emit(carrier_node, outcome)
	_bus().match_play_ended.emit()


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE
	_clear_grab(false)
	# A new play never launches last play's thrown carrier.
	if phase == MatchStateMachine.Phase.PRE_SNAP:
		_throw = {}
		_last_pile = []
	_release_hurdled()
	if phase == MatchStateMachine.Phase.PRE_SNAP or phase == MatchStateMachine.Phase.LIVE:
		_down_this_play = false
		_contest_breaks_this_play = 0
		_contest_breaks_carrier = null
		_yeet_breaks_this_play = 0
		_armor_carrier = null
		_armor_charges_left = 0
		break_wall_pin()
	elif not _live:
		_armor_carrier = null
		_armor_charges_left = 0
		break_wall_pin()


func _bus() -> EventsBus:
	return events if events != null else Events


static func _holds_ball(node: Node3D) -> bool:
	if not (node is PlayerController):
		return true
	var pc := node as PlayerController
	if pc.ball == null or not is_instance_valid(pc.ball):
		return true
	return pc.is_carrier()
