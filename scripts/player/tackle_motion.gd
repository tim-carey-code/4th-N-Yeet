# Tackle animation state & procedural fallback (issue #421):
# - Wrap tackles & carrier wrap/wall-pin takedowns play the #508 Blender clips
#   (tackle_wrap_defender / tackle_wrap_carrier) via PlayerVisual's AnimationTree.
# - Big Hit plays the #634 clips as a pair (tackle_big_hit_defender on the tackler,
#   tackle_big_hit_carrier on the carrier, started on the same resolve). The carrier
#   then lies for carrier_getup_delay_s and gets up (PlayerVisual's get_up clip).
#   While `big_hit_clips` is off (a model without them) Big Hit keeps the procedural
#   bone-level fallback poses on Skeleton3D during AnimationTree.mixer_applied.
# - Dive keeps its procedural fallback poses; PlayerVisual plays the dive clips from
#   the controller's lunge.
class_name TackleMotion
extends RefCounted

enum Role { NONE, TACKLER, CARRIER }
enum Style { WRAP, DIVE, BIG_HIT }
enum Phase { NONE, ENGAGE, TAKEDOWN, DOWNED, RECOVER, GETUP }

const Channel := CarrierPose.Channel
const DEFAULT_TUNING := preload("res://data/players/tackle_motion_tuning.tres")
const EventsBus := preload("res://scripts/autoload/events.gd")
const CLIP_WRAP_DEFENDER := &"tackle_wrap_defender"
const CLIP_WRAP_CARRIER := &"tackle_wrap_carrier"
const CLIP_BIG_HIT_DEFENDER := &"tackle_big_hit_defender"
const CLIP_BIG_HIT_CARRIER := &"tackle_big_hit_carrier"
## Throw players (Haymaker): the grabber hoists and heaves the carrier.
const CLIP_THROW_DEFENDER := &"throw_player_defender"
const CLIP_THROWN_CARRIER := &"thrown_player_carrier"

var tuning: TackleMotionTuning = DEFAULT_TUNING
var role := Role.NONE
var style := Style.WRAP
var phase := Phase.NONE
## The big-hit clips are in the model (PlayerVisual sets this each frame, #634).
var big_hit_clips := false
## The wrap-from-behind clips are in the model (PlayerVisual sets this each frame, #754).
var wrap_behind_clips := false
## The dive landing clip is in the model (PlayerVisual sets this each frame): a dive
## that connects lands on the turf in it instead of the procedural dive-down pose,
## which hung the diver at hip height on the carrier.
var dive_land_clip := false
## The throw clips are in the model (PlayerVisual sets this each frame).
var throw_clips := false
## This body is in a throw (thrower or thrown) since player_thrown.
var _thrown := false
var _wrap_from_behind := false
## The procedural fallback pose on screen, by CarrierPose.Channel.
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
		if _tackle.grab_started.is_connected(_on_grab_started):
			_tackle.grab_started.disconnect(_on_grab_started)
		if _tackle.player_thrown.is_connected(_on_player_thrown):
			_tackle.player_thrown.disconnect(_on_player_thrown)
	_tackle = null
	if is_instance_valid(_events):
		if _events.match_phase_changed.is_connected(_on_match_phase_changed):
			_events.match_phase_changed.disconnect(_on_match_phase_changed)
	_events = null


## Name of the #508 Blender wrap clip to play on AnimationTree, or &"" for
## locomotion / procedural fallback.
func active_clip() -> StringName:
	if _thrown:
		if role == Role.TACKLER and phase == Phase.TAKEDOWN:
			return CLIP_THROW_DEFENDER
		if role == Role.CARRIER and phase in [Phase.TAKEDOWN, Phase.DOWNED]:
			return CLIP_THROWN_CARRIER
		return &""
	if _big_hit_clip_mode():
		if role == Role.TACKLER and phase == Phase.TAKEDOWN:
			return CLIP_BIG_HIT_DEFENDER
		if role == Role.CARRIER and phase in [Phase.TAKEDOWN, Phase.DOWNED]:
			return CLIP_BIG_HIT_CARRIER
		return &""
	if style != Style.WRAP or not (phase in [Phase.TAKEDOWN, Phase.DOWNED]):
		return &""
	var from_behind := _wrap_from_behind and wrap_behind_clips
	if role == Role.TACKLER:
		return TacklingClips.TACKLE_WRAP_BEHIND_DEFENDER if from_behind else CLIP_WRAP_DEFENDER
	if role == Role.CARRIER:
		return TacklingClips.TACKLE_WRAP_BEHIND_CARRIER if from_behind else CLIP_WRAP_CARRIER
	return &""


## True while a diver who brought the carrier down lies in the dive landing clip
## (PlayerVisual plays it on the move layer; the procedural pose stays off).
func dive_lands_on_clip() -> bool:
	return dive_land_clip and role == Role.TACKLER and style == Style.DIVE \
			and phase in [Phase.TAKEDOWN, Phase.DOWNED]


## A big hit that plays the paired clips instead of the procedural poses (#634).
func _big_hit_clip_mode() -> bool:
	return big_hit_clips and style == Style.BIG_HIT


## True while any tackle, takedown, downed hold, or procedural ease-out is active.
func is_active() -> bool:
	return phase != Phase.NONE or _blend_age_s < _blend_s


## True while this body is in a takedown or holding on the ground (suppresses locomotion).
func is_grounded_or_falling() -> bool:
	return phase in [Phase.TAKEDOWN, Phase.DOWNED]


## Immediately clears the tackle/downed pose back to standing (on next PRE_SNAP / lineup).
func reset() -> void:
	role = Role.NONE
	style = Style.WRAP
	phase = Phase.NONE
	_thrown = false
	_age_s = 0.0
	_phase_duration_s = 0.0
	_hold_down = false
	_wrap_from_behind = false
	_last_attempt = Tackle.Attempt.WRAP
	_key = null
	_from = CarrierPose.neutral()
	current = CarrierPose.neutral()
	_blend_age_s = INF
	_blend_s = 1.0
	if _body != null:
		_body.stop_tackle_slide()


## Starts a paired momentum slide and front-anchor lerp on both carrier and
## tackler for wrap / wall-pin takedowns (#572).
static func start_paired_slide(carrier_node: Node3D, tackler_node: Node3D, outcome: int,
		t: TackleMotionTuning = DEFAULT_TUNING) -> void:
	if outcome != Tackle.Outcome.WRAP and outcome != Tackle.Outcome.WALL_PIN:
		return
	if t == null or t.tackle_slide_decel_mps2 <= 0.0:
		return
	if not (carrier_node is PlayerController) or not (tackler_node is PlayerController):
		return
	var carrier := carrier_node as PlayerController
	var tackler := tackler_node as PlayerController
	var m_c := carrier.player_data.mass_kg() if carrier.player_data != null else 95.0
	var m_t := tackler.player_data.mass_kg() if tackler.player_data != null else 95.0
	var v_c := Vector3(carrier.velocity.x, 0.0, carrier.velocity.z)
	var v_t := Vector3(tackler.velocity.x, 0.0, tackler.velocity.z)
	var combined_vel := (v_c * m_c + v_t * m_t) / maxf(m_c + m_t, 1.0)
	var facing := Vector3(tackler.global_basis.z.x, 0.0, tackler.global_basis.z.z)
	if facing.length_squared() < 0.0001:
		facing = Vector3(carrier.global_basis.z.x, 0.0, carrier.global_basis.z.z)
	if facing.length_squared() < 0.0001:
		facing = Vector3.BACK
	var anchor_offset := -facing.normalized() * t.tackle_anchor_distance_m
	carrier.start_tackle_slide(combined_vel, t.tackle_slide_decel_mps2)
	tackler.start_tackle_slide(combined_vel, t.tackle_slide_decel_mps2,
			carrier, anchor_offset, t.tackle_anchor_lerp_s)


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
		if _big_hit_clip_mode():
			# The tackler stays on his feet: the clip plays once, then he recovers.
			_hold_down = false
			_enter_phase(Phase.TAKEDOWN, tuning.big_hit_clip_s)
			return
		match style:
			Style.WRAP:
				_enter_phase(Phase.TAKEDOWN, tuning.wrap_clip_s)
			Style.DIVE:
				_enter_phase(Phase.TAKEDOWN, tuning.tackler_dive_fall_s)
			Style.BIG_HIT:
				_enter_phase(Phase.TAKEDOWN, tuning.tackler_big_hit_fall_s)
	else:
		_hold_down = false
		_enter_phase(Phase.RECOVER, tuning.recover_s)


## Starts the carrier's takedown when brought down by contact.
## BIG_HIT uses procedural knockback fallback; wrap/dive/wall-pin outcomes play
## the #508 tackle_wrap_carrier clip.
func start_carrier_down(outcome: int, _attempt := -1) -> void:
	if not Tackle.is_down_outcome(outcome as Tackle.Outcome):
		return
	role = Role.CARRIER
	_hold_down = true
	if outcome == Tackle.Outcome.BIG_HIT:
		style = Style.BIG_HIT
		_enter_phase(Phase.TAKEDOWN, tuning.big_hit_clip_s if big_hit_clips \
				else tuning.carrier_big_hit_fall_s)
	else:
		style = Style.WRAP
		_enter_phase(Phase.TAKEDOWN, tuning.wrap_clip_s)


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
		# After a big hit the carrier lies for a moment, then gets up (#634).
		if role == Role.CARRIER and (_big_hit_clip_mode() or _thrown) \
				and _age_s >= tuning.carrier_getup_delay_s:
			_enter_phase(Phase.GETUP, tuning.carrier_getup_s)

	if active_clip() != &"" or dive_lands_on_clip():
		_key = null
		_from = CarrierPose.neutral()
		current = CarrierPose.neutral()
		_blend_age_s = INF
		return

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


## Whole-body transform about the hips for procedural fallback (Dive / Big Hit).
## Returns IDENTITY when a #508 Blender wrap clip is driving the skeleton.
func body_transform(pivot_height_m: float) -> Transform3D:
	if not is_active() or active_clip() != &"" or dive_lands_on_clip():
		return Transform3D.IDENTITY
	var basis := CarrierMotion.turn_basis(current[Channel.BODY])
	var pivot := Vector3(0.0, pivot_height_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + current[Channel.SHIFT])


## Poses Spine, Neck, arms, and legs on Skeleton3D for procedural fallback
## (Dive / Big Hit). No-op when a #508 Blender wrap clip is active.
func pose_bones(skeleton: Skeleton3D) -> void:
	if not is_active() or active_clip() != &"" or dive_lands_on_clip() or skeleton == null:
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
	if active_clip() != &"":
		_key = null
		_from = CarrierPose.neutral()
		current = CarrierPose.neutral()
		_blend_age_s = INF
		return
	var key := _key_pose()
	if key != _key:
		_key = key
		_fade(_blend_duration_for(key))


func _advance_phase() -> void:
	match phase:
		Phase.ENGAGE:
			# Timed out without a down outcome -> ease back out cleanly.
			_enter_phase(Phase.RECOVER, tuning.recover_s)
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
		Phase.GETUP:
			role = Role.NONE
			phase = Phase.NONE
			_hold_down = false
			_key = null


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
	# The clips carry the body; only the lunge before contact (ENGAGE) is coded.
	if _big_hit_clip_mode() and phase != Phase.ENGAGE:
		return null
	if role == Role.TACKLER:
		match style:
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
	elif role == Role.CARRIER and style == Style.BIG_HIT:
		match phase:
			Phase.TAKEDOWN:
				return tuning.carrier_big_hit_impact
			Phase.DOWNED:
				return tuning.carrier_big_hit_down
	return null


func _target() -> PackedVector3Array:
	if _key == null:
		return CarrierPose.neutral()
	var ball_in_left := _body != null and _body.player_data != null \
			and _body.player_data.dominant_hand == PlayerData.Hand.LEFT
	var out := _key.channels(false, ball_in_left)
	if phase == Phase.TAKEDOWN:
		# Smoothly drive from the contact/takedown peak down into the grounded turf pose.
		var share := smoothstep(0.0, 1.0, _age_s / maxf(_phase_duration_s, 0.001))
		var down_pose: CarrierPose = null
		if role == Role.CARRIER and style == Style.BIG_HIT:
			down_pose = tuning.carrier_big_hit_down
		elif role == Role.TACKLER:
			match style:
				Style.DIVE:
					down_pose = tuning.tackler_dive_down
				Style.BIG_HIT:
					down_pose = tuning.tackler_big_hit_down
		if down_pose != null:
			out = CarrierPose.blend(out, down_pose.channels(false, ball_in_left), share)
	return out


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
		_tackle.grab_started.connect(_on_grab_started)
		_tackle.player_thrown.connect(_on_player_thrown)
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
	if (outcome == Tackle.Outcome.WRAP or outcome == Tackle.Outcome.WALL_PIN) \
			and carrier is PlayerController and tackler is PlayerController \
			and not (carrier as PlayerController).is_tackle_sliding():
		start_paired_slide(carrier, tackler, outcome, tuning)
	if outcome == Tackle.Outcome.WRAP and carrier != null and tackler != null and tuning != null:
		_wrap_from_behind = TacklingClips.is_wrap_from_behind(
				carrier.global_basis.z, carrier.global_position, tackler.global_position,
				tuning.wrap_behind_dot)
	else:
		_wrap_from_behind = false
	if _is_me(tackler):
		resolve_tackler(outcome)
	if _is_me(carrier) and Tackle.is_down_outcome(outcome as Tackle.Outcome):
		start_carrier_down(outcome)


## A grab (Haymaker) holds both bodies in the grab clips PlayerVisual plays: the
## tackler's lunge pose lets go so it does not sit on top of them.
func _on_grab_started(carrier: Node3D, tackler: Node3D, _window_s: float) -> void:
	if _is_me(carrier) or _is_me(tackler):
		reset()


## The grabber throws the carrier (Haymaker): both play the paired throw clips, which
## start together and release on the same frame. The thrown carrier lies on the
## clip's last frame, then gets up as after a big hit.
func start_throw(thrower: bool) -> void:
	if not throw_clips:
		return
	_thrown = true
	style = Style.BIG_HIT
	if thrower:
		role = Role.TACKLER
		_hold_down = false
		_enter_phase(Phase.TAKEDOWN, tuning.throw_clip_s)
	else:
		role = Role.CARRIER
		_hold_down = true
		_enter_phase(Phase.TAKEDOWN, tuning.thrown_clip_s)


func _on_player_thrown(carrier: Node3D, tackler: Node3D) -> void:
	if _is_me(tackler):
		start_throw(true)
	elif _is_me(carrier):
		start_throw(false)


func _on_wall_pinned(carrier: Node3D, defender: Node3D) -> void:
	_wrap_from_behind = false
	if carrier is PlayerController and defender is PlayerController \
			and not (carrier as PlayerController).is_tackle_sliding():
		start_paired_slide(carrier, defender, Tackle.Outcome.WALL_PIN, tuning)
	if _is_me(defender):
		resolve_tackler(Tackle.Outcome.WALL_PIN, Tackle.Attempt.WRAP)
	if _is_me(carrier):
		start_carrier_down(Tackle.Outcome.WALL_PIN, Tackle.Attempt.WRAP)


func _on_match_phase_changed(match_phase: int, _previous: int, _is_try: bool) -> void:
	if match_phase == MatchStateMachine.Phase.PRE_SNAP:
		reset()
