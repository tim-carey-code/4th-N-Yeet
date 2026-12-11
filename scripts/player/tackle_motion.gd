# Full bone-level tackle wrap, dive, big-hit, carrier struggle/takedown, and
# grounded hold poses (issue #421). Follows the CarrierMotion pattern (#391/#406):
# PlayerVisual owns one, steps it each physics frame, composes body_transform()
# into the model's transform, and calls pose_bones() during
# AnimationTree.mixer_applied so nothing builds up across frames.
class_name TackleMotion
extends RefCounted

enum Role { NONE, TACKLER, CARRIER }
enum Style { WRAP, DIVE, BIG_HIT }
enum Phase { NONE, ENGAGE, STRUGGLE, TAKEDOWN, DOWNED, RECOVER }

const Channel := CarrierPose.Channel
const DEFAULT_TUNING := preload("res://data/players/tackle_motion_tuning.tres")
const EventsBus := preload("res://scripts/autoload/events.gd")

var tuning: TackleMotionTuning = DEFAULT_TUNING
var role := Role.NONE
var style := Style.WRAP
var phase := Phase.NONE
## The pose on screen, by CarrierPose.Channel.
var current := CarrierPose.neutral()

var _body: PlayerController
var _tackle: Tackle
var _events: EventsBus
var _age_s := 0.0
var _phase_duration_s := 0.0
var _hold_down := false
var _last_attempt := Tackle.Attempt.WRAP
var _key: CarrierPose = null
var _from := CarrierPose.neutral()
var _blend_age_s := INF
var _blend_s := 1.0


func _init(body: PlayerController) -> void:
	_body = body
	for e in tuning.validate():
		push_error("TackleMotion: invalid tuning: %s" % e)


## Disconnects any watched Tackle / Events signals (call on visual _exit_tree).
func disconnect_signals() -> void:
	if is_instance_valid(_tackle):
		if _tackle.tackle_attempted.is_connected(_on_tackle_attempted):
			_tackle.tackle_attempted.disconnect(_on_tackle_attempted)
		if _tackle.tackle_resolved.is_connected(_on_tackle_resolved):
			_tackle.tackle_resolved.disconnect(_on_tackle_resolved)
		if _tackle.wall_pinned.is_connected(_on_wall_pinned):
			_tackle.wall_pinned.disconnect(_on_wall_pinned)
	_tackle = null
	if is_instance_valid(_events):
		if _events.match_phase_changed.is_connected(_on_match_phase_changed):
			_events.match_phase_changed.disconnect(_on_match_phase_changed)
	_events = null


## True while any tackle, struggle, takedown, downed hold, or ease-out is active.
func is_active() -> bool:
	return phase != Phase.NONE or _blend_age_s < _blend_s


## True while this body is in a takedown or holding on the ground (suppresses locomotion).
func is_grounded_or_falling() -> bool:
	return phase in [Phase.STRUGGLE, Phase.TAKEDOWN, Phase.DOWNED]


## Immediately clears the tackle/downed pose back to standing (on next PRE_SNAP / lineup).
func reset() -> void:
	role = Role.NONE
	style = Style.WRAP
	phase = Phase.NONE
	_age_s = 0.0
	_phase_duration_s = 0.0
	_hold_down = false
	_last_attempt = Tackle.Attempt.WRAP
	_key = null
	_from = CarrierPose.neutral()
	current = CarrierPose.neutral()
	_blend_age_s = INF
	_blend_s = 1.0


## Starts a tackler lunge/engage pose. Public so tests can drive it directly.
func start_tackler_attempt(attempt: int) -> void:
	_last_attempt = attempt
	role = Role.TACKLER
	style = _style_for_attempt(attempt)
	_hold_down = false
	_enter_phase(Phase.ENGAGE, tuning.engage_timeout_s)


## Resolves a tackle on this tackler: down outcomes drive through to DOWNED;
## non-down outcomes (BROKEN_TACKLE, STUMBLE, FUMBLE) follow through and recover.
func resolve_tackler(outcome: int, attempt := -1) -> void:
	var resolved_attempt := attempt if attempt >= 0 else _last_attempt
	role = Role.TACKLER
	if outcome == Tackle.Outcome.BIG_HIT:
		style = Style.BIG_HIT
	elif resolved_attempt == Tackle.Attempt.DIVE:
		style = Style.DIVE
	else:
		style = Style.WRAP

	if Tackle.is_down_outcome(outcome as Tackle.Outcome):
		_hold_down = true
		match style:
			Style.WRAP:
				# Stay wrapped & wrestling while the carrier struggles, then drive down.
				_enter_phase(Phase.STRUGGLE, tuning.carrier_struggle_s)
			Style.DIVE:
				_enter_phase(Phase.TAKEDOWN, tuning.tackler_dive_fall_s)
			Style.BIG_HIT:
				_enter_phase(Phase.TAKEDOWN, tuning.tackler_big_hit_fall_s)
	else:
		_hold_down = false
		_enter_phase(Phase.RECOVER, tuning.recover_s)


## Starts the carrier's paired takedown when brought down by contact.
## WRAP/DIVE/WALL_PIN struggle briefly before being dragged down; BIG_HIT knocks
## the carrier straight back and flat onto the turf.
func start_carrier_down(outcome: int, attempt := -1) -> void:
	if not Tackle.is_down_outcome(outcome as Tackle.Outcome):
		return
	var resolved_attempt := attempt if attempt >= 0 else _last_attempt
	role = Role.CARRIER
	_hold_down = true
	if outcome == Tackle.Outcome.BIG_HIT:
		style = Style.BIG_HIT
		_enter_phase(Phase.TAKEDOWN, tuning.carrier_big_hit_fall_s)
	else:
		style = Style.DIVE if resolved_attempt == Tackle.Attempt.DIVE else Style.WRAP
		_enter_phase(Phase.STRUGGLE, tuning.carrier_struggle_s)


func step(delta: float) -> void:
	_watch_tackle()
	if delta < 0.0:
		return
	if phase != Phase.NONE and phase != Phase.DOWNED:
		_age_s += delta
		if _age_s >= _phase_duration_s:
			_advance_phase()
	elif phase == Phase.DOWNED:
		_age_s += delta

	_blend_age_s += delta
	var key := _key_pose()
	if key != _key:
		_key = key
		_fade(_blend_duration_for(key))
	if not is_active():
		current = CarrierPose.neutral()
		return
	var share := smoothstep(0.0, 1.0, _blend_age_s / maxf(_blend_s, 0.0001))
	current = CarrierPose.blend(_from, _target(), share)


## Whole-body transform about the hips, composed by PlayerVisual._write_transform().
func body_transform(pivot_height_m: float) -> Transform3D:
	if not is_active():
		return Transform3D.IDENTITY
	var basis := CarrierMotion.turn_basis(current[Channel.BODY])
	var pivot := Vector3(0.0, pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + current[Channel.SHIFT])


## Poses Spine, Neck, arms, and legs on Skeleton3D during AnimationTree.mixer_applied.
func pose_bones(skeleton: Skeleton3D) -> void:
	if not is_active() or skeleton == null:
		return
	CarrierMotion.turn_bone(skeleton, CarrierMotion.CHEST_BONE,
			CarrierMotion.turn_basis(current[Channel.CHEST]).get_rotation_quaternion())
	CarrierMotion.turn_bone(skeleton, CarrierMotion.HEAD_BONE,
			CarrierMotion.turn_basis(current[Channel.HEAD]).get_rotation_quaternion())
	for limb: Array in CarrierMotion.LIMBS:
		CarrierMotion.aim_bone(skeleton, limb[1], limb[2], current[limb[0]])


func _enter_phase(next: Phase, duration_s: float) -> void:
	phase = next
	_age_s = 0.0
	_phase_duration_s = duration_s
	var key := _key_pose()
	if key != _key:
		_key = key
		_fade(_blend_duration_for(key))


func _advance_phase() -> void:
	match phase:
		Phase.ENGAGE:
			# Timed out without a down outcome -> ease back out cleanly.
			_enter_phase(Phase.RECOVER, tuning.recover_s)
		Phase.STRUGGLE:
			var fall_s := tuning.carrier_wrap_takedown_s if role == Role.CARRIER \
					else tuning.tackler_wrap_takedown_s
			_enter_phase(Phase.TAKEDOWN, fall_s)
		Phase.TAKEDOWN:
			if _hold_down:
				_enter_phase(Phase.DOWNED, INF)
			else:
				_enter_phase(Phase.RECOVER, tuning.recover_s)
		Phase.RECOVER:
			role = Role.NONE
			phase = Phase.NONE
			_key = null
			_fade(tuning.blend_out_s)


func _blend_duration_for(key: CarrierPose) -> float:
	if key == null:
		return tuning.blend_out_s
	if phase == Phase.DOWNED:
		return maxf(tuning.blend_in_s * 1.5, 0.12)
	return tuning.blend_in_s


func _fade(seconds: float) -> void:
	_from = current
	_blend_age_s = 0.0
	_blend_s = maxf(seconds, 0.001)


func _key_pose() -> CarrierPose:
	if role == Role.TACKLER:
		match style:
			Style.WRAP:
				match phase:
					Phase.ENGAGE, Phase.STRUGGLE, Phase.RECOVER:
						return tuning.tackler_wrap_engage
					Phase.TAKEDOWN:
						return tuning.tackler_wrap_drive
					Phase.DOWNED:
						return tuning.tackler_wrap_down
			Style.DIVE:
				match phase:
					Phase.ENGAGE, Phase.TAKEDOWN, Phase.RECOVER:
						return tuning.tackler_dive_engage
					Phase.DOWNED:
						return tuning.tackler_dive_down
			Style.BIG_HIT:
				match phase:
					Phase.ENGAGE, Phase.TAKEDOWN, Phase.RECOVER:
						return tuning.tackler_big_hit_engage
					Phase.DOWNED:
						return tuning.tackler_big_hit_down
	elif role == Role.CARRIER:
		if style == Style.BIG_HIT:
			match phase:
				Phase.TAKEDOWN:
					return tuning.carrier_big_hit_impact
				Phase.DOWNED:
					return tuning.carrier_big_hit_down
		else:
			match phase:
				Phase.STRUGGLE:
					return tuning.carrier_struggle
				Phase.TAKEDOWN:
					return tuning.carrier_wrap_takedown
				Phase.DOWNED:
					return tuning.carrier_wrap_down
	return null


func _target() -> PackedVector3Array:
	if _key == null:
		return CarrierPose.neutral()
	var ball_in_left := _body != null and _body.player_data != null \
			and _body.player_data.dominant_hand == PlayerData.Hand.LEFT
	var out := _key.channels(false, ball_in_left)
	if phase == Phase.STRUGGLE:
		var share := clampf(_age_s / maxf(_phase_duration_s, 0.001), 0.0, 1.0)
		var wave := sin(_age_s * TAU * tuning.carrier_struggle_churn_hz)
		if role == Role.CARRIER:
			# Pumping legs / churning forward slightly while bracing arms against contact.
			var amp := tuning.carrier_struggle_leg_amp
			out[Channel.LEFT_THIGH] = _nudge_dir(out[Channel.LEFT_THIGH], Vector3(0.0, 0.15 * wave * amp, wave * amp))
			out[Channel.RIGHT_THIGH] = _nudge_dir(out[Channel.RIGHT_THIGH], Vector3(0.0, -0.15 * wave * amp, -wave * amp))
			out[Channel.LEFT_SHIN] = _nudge_dir(out[Channel.LEFT_SHIN], Vector3(0.0, 0.0, -0.6 * wave * amp))
			out[Channel.RIGHT_SHIN] = _nudge_dir(out[Channel.RIGHT_SHIN], Vector3(0.0, 0.0, 0.6 * wave * amp))
			out[Channel.CHEST] += Vector3(0.0, tuning.carrier_struggle_rock_deg * wave, tuning.carrier_struggle_rock_deg * 0.5 * wave)
			out[Channel.SHIFT] += Vector3(0.0, 0.0, tuning.carrier_struggle_push_m * share)
		elif role == Role.TACKLER:
			# Tackler wrestles/drives with subtle counter-rock while clamped around the waist.
			out[Channel.CHEST] += Vector3(4.0 * share, -tuning.carrier_struggle_rock_deg * 0.5 * wave, 0.0)
			out[Channel.SHIFT] += Vector3(0.0, -0.05 * share, 0.10 * share)
	elif phase == Phase.TAKEDOWN:
		# Smoothly drive from the contact/takedown peak down into the grounded turf pose.
		var share := smoothstep(0.0, 1.0, _age_s / maxf(_phase_duration_s, 0.001))
		var down_pose: CarrierPose = null
		if role == Role.CARRIER:
			down_pose = tuning.carrier_big_hit_down if style == Style.BIG_HIT else tuning.carrier_wrap_down
		elif role == Role.TACKLER:
			match style:
				Style.DIVE:
					down_pose = tuning.tackler_dive_down
				Style.BIG_HIT:
					down_pose = tuning.tackler_big_hit_down
				_:
					down_pose = tuning.tackler_wrap_down
		if down_pose != null:
			out = CarrierPose.blend(out, down_pose.channels(false, ball_in_left), share)
	return out


static func _nudge_dir(base: Vector3, offset: Vector3) -> Vector3:
	var v := base + offset
	return v.normalized() if v.length_squared() > 0.0001 else base


static func _style_for_attempt(attempt: int) -> Style:
	match attempt:
		Tackle.Attempt.DIVE:
			return Style.DIVE
		Tackle.Attempt.BIG_HIT:
			return Style.BIG_HIT
		_:
			return Style.WRAP


func _watch_tackle() -> void:
	if _body == null:
		return
	var tackle := _body.tackle
	if tackle == _tackle:
		return
	disconnect_signals()
	_tackle = tackle if is_instance_valid(tackle) else null
	if _tackle != null:
		_tackle.tackle_attempted.connect(_on_tackle_attempted)
		_tackle.tackle_resolved.connect(_on_tackle_resolved)
		_tackle.wall_pinned.connect(_on_wall_pinned)
		var bus := _tackle.events if _tackle.events != null else Events
		if is_instance_valid(bus):
			_events = bus
			_events.match_phase_changed.connect(_on_match_phase_changed)


func _is_me(node: Node3D) -> bool:
	return node != null and _body != null and (node == _body or node.get_parent() == _body)


func _on_tackle_attempted(carrier: Node3D, tackler: Node3D, attempt: int) -> void:
	if _is_me(carrier):
		_last_attempt = attempt
	if _is_me(tackler):
		start_tackler_attempt(attempt)


func _on_tackle_resolved(carrier: Node3D, tackler: Node3D, outcome: int) -> void:
	if _is_me(tackler):
		resolve_tackler(outcome)
	if _is_me(carrier) and Tackle.is_down_outcome(outcome as Tackle.Outcome):
		start_carrier_down(outcome)


func _on_wall_pinned(carrier: Node3D, defender: Node3D) -> void:
	if _is_me(defender):
		resolve_tackler(Tackle.Outcome.WALL_PIN, Tackle.Attempt.WRAP)
	if _is_me(carrier):
		start_carrier_down(Tackle.Outcome.WALL_PIN, Tackle.Attempt.WRAP)


func _on_match_phase_changed(match_phase: int, _previous: int, _is_try: bool) -> void:
	if match_phase == MatchStateMachine.Phase.PRE_SNAP:
		reset()
