# The football (issue #20, docs/gdd/05-core-gameplay-and-controls.md).
#
# Held by a player, thrown on a solved arc (PassSolver, #19), and resolved on
# arrival by CatchResolver: catch, incomplete or interception.
# - Pressing a receiver's pass button (pass_1, pass_2 .. by roster slot) throws
#   to them. A tap throws a lob, a hold past tuning.hold_threshold_s a bullet.
#   Pass buttons share controller buttons with snap, jump and tackles, so the
#   ball only listens while the local human's team (human_team) holds it and a
#   throw is allowed, and only marks input handled when it uses it.
# - Pump fake (#113): the pump_fake modifier (LB) held while a receiver button is
#   pressed calls pump_fake(slot): `pump_faked` fires, the ball stays in hand and
#   the QB can throw or fake again. The AI defense listens (AIDefenseDriver).
# - One forward pass per play, until the ball crosses the line of scrimmage.
# - A catch or an interception keeps the play live; possession and downs are the
#   rules' job (#22), which listen to the signals below. An incomplete pass
#   makes the ball dead and asks for the whistle (Events.match_play_ended).
#
# - Laterals (#31): lateral() pitches to the nearest trailing or level teammate
#   (Lateral.pick_target), any time in a live play, by anyone, without using up
#   the forward pass. A dropped lateral comes loose: the ball hands over to its
#   Loose rigid body (oblong, high bounce, GDD 04) until a player of either team
#   picks it up. fumble() is public so tackle fumbles can reuse it.
# - The ball makes no decisions: when an AI pitches, throws or hands off is
#   decided in scripts/ai (CarrierDecision, OffenseCoordinator, #72), which
#   call lateral(), throw_to_slot() and give_to().
#
# - Wall catches (#32): while a pass flies, a leaping receiver of the throwing
#   team (BallCatcher.begin_leap) who can reach the ball over their head plays
#   it then and there, before it lands, and `wall_caught` fires with `caught`.
#
# - Wall throw (#172): a QB who hangs in the air off a wall jump
#   (PlayerController.is_wall_jump_airborne) throws on the receiver button
#   press itself, floated as a lob, with the landing straying from the receiver
#   by up to pass_tuning.wall_throw_scatter_m and `wall_thrown` carrying the
#   style bonus for the Yeet Meter. The line-of-scrimmage and one-forward-pass
#   rules are the same as any forward pass.
#
# - Spiral spin (#216): while a thrown pass is in flight, the ball model spins
#   about its long axis so the pass reads as a spiral, not a tumble. Cosmetic
#   only: the spin turns the Mesh child, never the ball node or the Loose body,
#   so the flight path, the landing point and every catch roll are unchanged.
#   The rate is tuning.spiral_spin_rad_per_s.
#
# The match sets team, line_of_scrimmage_z, attack_dir and receivers_by_slot
# before each snap, and gives the ball to the QB with give_to(). Throws are only
# taken while the match is LIVE (Events.match_phase_changed).
class_name Ball
extends Node3D

## Thrown to a receiver. is_lob is false for a bullet.
signal thrown(receiver: BallCatcher, is_lob: bool)
## A pass was caught by the throwing team. The play stays live.
signal caught(catcher: BallCatcher)
## A pass was caught by a leaping receiver over their head at a wall (#32).
## Fires just before `caught` for the same catch, for the announcer and stats.
signal wall_caught(catcher: BallCatcher)
## A pass fell incomplete (dropped, or nobody could reach it). The ball is dead.
signal incomplete
## A pass was caught by the other team. The play stays live. The ball's team
## is not changed here: the rules (#22) flip possession and set `team`.
signal intercepted(catcher: BallCatcher)
## A lateral was pitched from one teammate to another.
signal lateraled(from: BallCatcher, to: BallCatcher)
## A lateral was caught. The play stays live.
signal lateral_caught(catcher: BallCatcher)
## The ball came loose (a dropped lateral, later tackle fumbles). The play
## stays live; anyone can pick it up.
signal fumbled
## A loose ball exited the stadium/arena bounds (#690): blows the whistle
## immediately at the clamped spot and returns possession to `fumbling_team`.
signal fumbled_out_of_bounds(spot: Vector3, fumbling_team: int)
## A loose ball was picked up. by_defense is true when the player is not on
## the team that had the ball at the snap (`team`): a turnover, returnable.
## Like `intercepted`, possession is left to the rules (#22).
signal recovered(catcher: BallCatcher, by_defense: bool)

## The QB pump faked to this receiver (#113): the ball stays in his hand.
signal pump_faked(receiver: BallCatcher)

## The QB threw the ball away (#112). It lands, then `incomplete` fires.
signal thrown_away(landing: Vector3)

## A wall throw went up (#172): the QB pressed a receiver's button while hanging
## in the air off a wall jump, behind the line. Fires just after the ball leaves
## his hand; `style_bonus` is pass_tuning.wall_throw_style_bonus, for the Yeet
## Meter, SFX and announcer.
signal wall_thrown(receiver: BallCatcher, style_bonus: float)
## A style pass (a wall throw, or a throw released with Style held) was caught
## by the throwing team (#461). `style_bonus` is the tuning's style points for
## it (pass_tuning.wall_throw_style_bonus), for the Yeet Meter.
signal style_passed(catcher: BallCatcher, style_bonus: float)
## A banked pass struck a sideline wall (#458), at world position `at`.
signal bank_bounced(at: Vector3)
## A banked pass was caught by the throwing team (#458); `style_bonus` is
## pass_tuning.bank_pass_style_bonus, for the Yeet Meter.
signal bank_passed(catcher: BallCatcher, style_bonus: float)

## A leaping defender tipped an incomplete pass and the ball is live again on a
## short deflected arc (#476); `by` is the defender. It then ends as a catch, an
## interception or an incomplete pass like any other arrival.
signal tipped(by: BallCatcher)

## The QB started a throw and is winding up (#263): the ball leaves his hand
## windup_s seconds from now. For his throw animation and the defense's cue.
signal throw_started(thrower: Node3D, windup_s: float)
## Sent right after throw_started (#388) with where the pass is going: `aim` is the
## flat direction from the thrower toward the landing spot (zero if there is none)
## and `style` is true when the human thrower holds the Style modifier, for the
## trick-throw motion. A separate signal so throw_started's listeners are unchanged.
signal throw_aimed(thrower: Node3D, aim: Vector3, style: bool)
## The ball left the hand (every throw, including a throw-away and the wall
## throw), after any windup.
signal throw_released(thrower: Node3D)
## The windup ended without a release: a tackle, sack or fumble, the play ending
## or the QB crossing the line first. The ball is still in his hand.
signal throw_cancelled(thrower: Node3D)

enum State { DEAD, HELD, IN_FLIGHT, LATERAL, LOOSE }

## What a throw in its windup (#263) will do at the release.
enum Throw { SLOT, WALL, AWAY }

const EventsBus := preload("res://scripts/autoload/events.gd")
const LOOSE_SPAWN_WALL_INSET_M := 0.25
const LOOSE_OUT_MARGIN_M := 0.35
const LOOSE_VOID_Y_M := -0.5

@export var tuning: BallTuning = preload("res://data/rules/ball_tuning.tres")
@export var pass_tuning: PassTuning = preload("res://data/rules/pass_tuning.tres")
@export var lateral_tuning: LateralTuning = preload("res://data/rules/lateral_tuning.tres")

## The bus to listen and emit on. Null means the Events autoload; tests pass
## their own. Set it before the ball enters the tree.
var events: EventsBus = null
## Random numbers for catch rolls. Seed it for repeatable sims and tests.
var rng := RandomNumberGenerator.new()
## Weather (#378): the live match sets these; null / 1 is clear and changes nothing.
## Catch chance scale (wet hands) and the wind that drifts a pass in the air.
var catch_chance_scale := 1.0
var weather: MatchWeather = null
## The offense this play: passes caught by this team are completions.
var team: int = 0
## Z of the line of scrimmage, in meters (Field axes).
var line_of_scrimmage_z: float = 0.0
## Which way the offense attacks: +1 toward +Z, -1 toward -Z.
var attack_dir: int = 1
## Receivers by roster slot: index 0 is pass_1. Null entries are empty slots.
var receivers_by_slot: Array[BallCatcher] = []
## The team the local human plays; pass buttons only work while this team has
## the ball. -1 means no human (AI vs AI), so the ball ignores input.
var human_team: int = -1
## The teammate a pitch goes to first when he can take it (#477): the option back.
## Null leaves the pitch to the nearest trailing or level teammate.
var preferred_lateral_target: BallCatcher = null
## True on a run try: no forward pass may be thrown (docs/gdd/03). Laterals are
## still allowed. The match sets it before each snap.
var forward_passes_disabled := false
## The InputService player slot whose device throws; -1 takes any device.
var input_player_slot: int = -1
## The field, for the throw-away (nearest wall). Null: the throw-away just
## grounds the ball where the QB stands.
var arena: ArenaData = null

var state: State = State.DEAD
## Live state the ball was in when a non-ball whistle ended the play (#816).
var ended_live_state: State = State.DEAD
## Who has the ball while HELD.
var holder: Node3D = null

var _live := false
var _throwing_away := false
var _forward_pass_thrown := false
var _ball_crossed_los := false
var _from := Vector3.ZERO
var _velocity := Vector3.ZERO
var _gravity := 0.0
var _flight_time := 0.0
var _t := 0.0
## True while the pass in the air is a style pass (#461); it pays on a catch.
var _style_flight := false
var _bank_active := false
var _settled_arrival_velocity := Vector3.ZERO
var _has_settled_arrival_velocity := false
## True while a tipped pass (#476) is on its deflected arc; a pass tips once.
var _tipped := false
var _bank_bounced := false
var _loose_prev_vy := 0.0
## True while a dead ball (an incomplete pass) still falls and tumbles on the
## Loose body: cosmetic, nobody can recover it and the play is already over.
var _dead_tumble := false
## Times this pass has been knocked up live (#866), and who last had a go at
## the current arc (instance id -> flight time of the touch).
var _tips := 0
var _touched: Dictionary = {}
## What is flying (for the trail look): &"bullet", &"lob", &"away", &"pitch",
## &"tip", or &"" when nothing is in the air.
var flight_kind: StringName = &""
var _flight_air_drag := 0.0
var _bounce_point := Vector3.ZERO
var _bounce_time := 0.0
var _post_bounce_velocity := Vector3.ZERO
var _press_slot := -1
## Game seconds the pass button has been held (#145): counted in advance(), which
## stops while the tree is paused, so a pause never counts as hold time.
var _press_held_s := 0.0
## True while the pump fake modifier is held (#113).
var _pump_held := false
## The modifier shares LB with the lateral: a lateral press waits for the release
## so LB + receiver button can fake instead. True until the release or a fake.
var _lateral_pending := false
## Active Yeet Meter per team (updated by MatchYeetMeter), used for designed toss odds (#384).
var yeet_active_teams: Array[bool] = [false, false]
## Arcade Catch-Up (#480): per-throwing-team catch chance scale set by Match.
## [1.0, 1.0] when arcade_catch_up is off, leaving baseline gameplay unchanged.
var catch_up_catch_scales: Array[float] = [1.0, 1.0]
## Override catch chance for a designed toss lateral (-1 means normal lateral rules).
var _designed_toss_catch_chance: float = -1.0
## Game seconds left of the QB's fake motion (the animation state, #113).
var _pump_fake_left_s := 0.0
## The throw in its windup (#263): what to throw, the plan made when it started
## (the fallback if the release cannot re-plan) and the seconds left.
var _windup_req := {}
var _windup_plan := {}
var _windup_left_s := 0.0
var _connected_bus: EventsBus = null
var _flight_target: BallCatcher = null
## The team of the last player to hold the ball, for while nobody holds it
## (pitched or loose). -1 means nobody has held it since the snap.
var _last_holding_team := -1
var _loose_origin := Vector3.ZERO
var _has_loose_origin := false
@onready var _loose_body: RigidBody3D = get_node_or_null(^"Loose")
## The football model, for the cosmetic spiral spin (#216).
@onready var _mesh: Node3D = get_node_or_null(^"Mesh")
var _carry_body: Node3D
var _carry_skeleton: Skeleton3D
const GRIP_HAND := 0
const GRIP_TUCK := 1
const GRIP_PALM := 2
## Drawn outside the holder's hand (a handoff, a ball still on the turf, #755).
const GRIP_AWAY := 3

var _carry_bone := -1
var _carry_left := false
var _carry_forearm := -1
## How the held ball sits (GRIP_*), and the blend from the grip before it: the
## ball's last place against the hand, and seconds of the blend left.
var _grip := -1
var _grip_from := Transform3D.IDENTITY
var _grip_last := Transform3D.IDENTITY
var _grip_blend_left_s := 0.0
var _carry_chest := -1
var _carry_upper_arm := -1
## The holder's torso and thigh segments [from bone, to bone, is thigh], by bone index (#741).
var _carry_body_segments: Array = []
var _carry_visual: Node
## The drawn spike celebration bounce (visual only, #738, Decision 1): once the
## holder's spike celebration runs past flair.spike_release_s, the ball mesh
## leaves the hand on a scripted path — fall, one bounce, roll to rest — while
## Ball.holder and Ball.state never change. The drawing resets on give_to() or
## the next play. Age counts from the release; -1 before it starts.
var _spike_draw_age_s := -1.0
var _spike_draw_from := Vector3.ZERO
var _spike_draw_basis := Basis.IDENTITY
var _spike_draw_roll_dir := Vector3.ZERO
## A handoff drawn in the giver's hand (#755, visual only): his hand bone, the ball
## against it at the handoff and against his palm, and its age; -1 when none.
var _away_skeleton: Skeleton3D
var _away_bone := -1
var _away_from := Transform3D.IDENTITY
var _away_to := Transform3D.IDENTITY
var _away_age_s := -1.0
## A recovered ball drawn where it lay until the recovering hand reaches it.
var _on_turf := false
var _turf_spot := Transform3D.IDENTITY

## The snap drawing (#739), looks only: the holder stays the QB while the model
## lies on the turf before the snap and then flies to him from the center.
enum Snap { NONE, SET, FLY }
## The center's body while his snap is drawn, or null.
var snapper: Node3D = null
var _snap := Snap.NONE
var _snap_age_s := 0.0
## The arrival time, fixed as the snap leaves so the catch and the CPU toss meet it.
var _snap_arrival_s := 0.0
var _snap_skeleton: Skeleton3D
## The ball against the center's right hand, taken as the snap starts.
var _snap_in_hand := Transform3D.IDENTITY
var _snap_from := Transform3D.IDENTITY
var _snap_gripped := false


func _enter_tree() -> void:
	# The held ball is drawn again each rendered frame, after the bodies' animation.
	process_priority = 100
	_connected_bus = _bus()
	_connected_bus.match_phase_changed.connect(_on_phase_changed)
	_connected_bus.match_play_ended.connect(cancel_windup)


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus.match_play_ended.disconnect(cancel_windup)
		_connected_bus = null


## Puts the ball in someone's hands (the QB at the snap, a catcher after a catch).
func give_to(new_holder: Node3D) -> void:
	_style_flight = false
	cancel_windup()
	_track_holder_crossing()
	_press_slot = -1
	_pump_fake_left_s = 0.0
	_flight_target = null
	_bank_active = false
	_bank_bounced = false
	_settled_arrival_velocity = Vector3.ZERO
	_has_settled_arrival_velocity = false
	_has_loose_origin = false
	_reset_spike_draw()
	_reset_away_draw()
	_set_loose(false)
	_reset_visual_spin()
	_end_snap()
	holder = new_holder
	_find_carry_hand()
	var carrier := _catcher_of(new_holder)
	_last_holding_team = carrier.team if carrier != null else team
	state = State.HELD
	if is_inside_tree():
		global_basis = Basis.IDENTITY
	_follow_holder()


## Jars the ball loose from the receiver right after a catch as an incomplete pass (#818).
func knockout_drop() -> void:
	_on_turf = false
	_reset_spike_draw()
	_reset_away_draw()
	_reset_visual_spin()
	holder = null
	_find_carry_hand()
	state = State.DEAD
	_start_dead_tumble(Vector3(0.0, 2.5, 0.0))
	incomplete.emit()


## A handoff: give_to(), and the two bodies show it (#755). The ball stays drawn
## in the giver's hand until the clip's release, then eases into the back's.
func hand_off(new_holder: Node3D) -> void:
	var giver := _carry_visual
	var giver_skeleton := _carry_skeleton
	if state != State.HELD or new_holder == holder or not is_instance_valid(giver) \
			or not is_instance_valid(giver_skeleton) or not giver.has_method(&"play_handoff_give"):
		give_to(new_holder)
		return
	var bone := _carry_bone
	var held := _grip_last
	var in_palm := _palm_local()
	giver.play_handoff_give(new_holder)
	give_to(new_holder)
	if is_instance_valid(_carry_visual) and _carry_visual.has_method(&"play_handoff_take"):
		_carry_visual.play_handoff_take()
	_away_skeleton = giver_skeleton
	_away_bone = bone
	_away_from = held
	_away_to = in_palm
	_away_age_s = 0.0
	_update_held_mesh()


## Draws the ball in the hand it is leaving, or on the turf until the recovering
## hand reaches it (#755). True while it does; the holder's grip then eases it in.
func _away_draw(hand: Transform3D, smooth: bool) -> bool:
	var world: Transform3D
	if _away_age_s >= 0.0:
		if not smooth:
			_away_age_s += get_physics_process_delta_time()
		if _away_age_s >= BallPlayClips.HANDOFF_RELEASE_S or not is_instance_valid(_away_skeleton):
			_away_age_s = -1.0
			return false
		var root := _away_skeleton.get_global_transform_interpolated() if smooth \
				else _away_skeleton.global_transform
		var giver_hand := (root * _away_skeleton.get_bone_global_pose(_away_bone)).orthonormalized()
		world = giver_hand * _away_from.interpolate_with(_away_to,
				clampf(_away_age_s / (BallPlayClips.HANDOFF_RELEASE_S * 0.5), 0.0, 1.0))
	elif _on_turf and is_instance_valid(_carry_visual) and _carry_visual.is_ball_on_turf():
		world = _turf_spot
	else:
		_on_turf = false
		return false
	_grip = GRIP_AWAY
	_grip_blend_left_s = 0.0
	_grip_last = hand.affine_inverse() * world
	_place_held_mesh(world, smooth)
	return true


func _reset_away_draw() -> void:
	_away_age_s = -1.0
	_away_skeleton = null
	_on_turf = false


## The Visual of the body this catcher belongs to, or null.
func _visual_of(catcher: BallCatcher) -> Node:
	if not is_instance_valid(catcher) or catcher.get_parent() == null:
		return null
	return catcher.get_parent().get_node_or_null(^"Visual")


## Draws the ball on the turf in front of `center` until the snap, then flying
## from his hand to the holder (#739). Call after give_to(); null draws the ball in
## the holder's hand as usual. Possession and every rule are unchanged.
func ready_snap(center: Node3D) -> void:
	_end_snap()
	if _dead_tumble:
		_set_loose(false)
	if center == null or not is_instance_valid(center) or state != State.HELD:
		return
	snapper = center
	_snap = Snap.SET
	_snap_skeleton = null
	for skeleton: Skeleton3D in center.find_children("*", "Skeleton3D", true, false):
		if skeleton.find_bone("RightHand") >= 0:
			_snap_skeleton = skeleton
			break
	if _mesh != null:
		_mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_follow_holder()


## Seconds from the snap until the ball reaches the holder, from the two bodies'
## positions and tuning alone; 0 with no center. Once the ball is snapped it does
## not change, though the holder drops back: the ball homes on his hand in that time.
func snap_arrival_s() -> float:
	if _snap == Snap.FLY:
		return _snap_arrival_s
	if not is_instance_valid(snapper) or not is_instance_valid(_carry_body):
		return 0.0
	var a := snapper.global_position
	var b := _carry_body.global_position
	return SnapAirClips.snap_time_s(Vector2(a.x - b.x, a.z - b.z).length(), tuning)


## True from the line-up to the catch, while the model is not in the holder's hand.
func is_snap_drawn() -> bool:
	return _snap != Snap.NONE


func _end_snap() -> void:
	_snap = Snap.NONE
	snapper = null
	_snap_skeleton = null


## Ends the snap drawing once it has arrived, or as soon as the ball is doing
## something else (a throw winding up, a pitch, a fumble, the play over).
func _step_snap(delta: float) -> void:
	if _snap == Snap.NONE:
		return
	if state != State.HELD or is_winding_up() or not is_instance_valid(snapper) \
			or not is_instance_valid(_carry_body):
		_end_snap()
		return
	if _snap != Snap.FLY:
		return
	_snap_age_s += delta
	if _snap_age_s >= snap_arrival_s():
		_end_snap()
		# Caught in the palms: what grip follows eases from there.
		_grip = GRIP_PALM
		_grip_last = _palm_local()
		_grip_blend_left_s = 0.0


## The ball on the turf in front of the center.
func _snap_turf(smooth: bool) -> Transform3D:
	var body := snapper.get_global_transform_interpolated() if smooth and snapper.is_inside_tree() \
			else snapper.global_transform
	var facing := body.basis.orthonormalized()
	return Transform3D(facing, body.origin + facing * tuning.snap_ball_local_m)


func _snap_hand(smooth: bool) -> Transform3D:
	var root := _snap_skeleton.get_global_transform_interpolated() if smooth \
			else _snap_skeleton.global_transform
	return (root * _snap_skeleton.get_bone_global_pose(_snap_skeleton.find_bone("RightHand"))).orthonormalized()


## Where the ball sits against the holder's palm, in the hand bone's space.
func _palm_local() -> Transform3D:
	var palm := Vector3.RIGHT if _carry_left else Vector3.LEFT
	var twist := deg_to_rad(tuning.carry_hold_twist_deg) * (-1.0 if _carry_left else 1.0)
	var nose := Vector3.UP.rotated(palm, twist)
	var basis := _laces_to_fingers(Basis(nose.cross(palm), -palm, nose).orthonormalized(),
			Transform3D.IDENTITY, palm, tuning.grip_lace_roll_deg)
	return Transform3D(basis, Vector3.UP * tuning.carry_palm_along_m + palm * tuning.carry_palm_out_m)


## The snapped ball's model: on the turf, riding the center's hand to the release,
## then a low arc to the holder's palm, spiralling about its long axis.
func _draw_snap(smooth: bool) -> void:
	var has_hand := is_instance_valid(_snap_skeleton)
	var turf := _snap_turf(smooth)
	if _snap == Snap.SET:
		_snap_gripped = false
		_snap_from = turf
		_place_held_mesh(turf, smooth)
		return
	var age := _snap_age_s
	if smooth:
		age += Engine.get_physics_interpolation_fraction() * get_physics_process_delta_time()
	var release := SnapAirClips.CENTER_SNAP_RELEASE_S
	if age < release:
		if has_hand:
			if not _snap_gripped:
				_snap_in_hand = _snap_hand(smooth).affine_inverse() * _snap_from
				_snap_gripped = true
			_snap_from = _snap_hand(smooth) * _snap_in_hand
		_place_held_mesh(_snap_from, smooth)
		return
	var target := Transform3D(_ready_basis(smooth), global_position)
	if is_instance_valid(_carry_skeleton):
		var root := _carry_skeleton.get_global_transform_interpolated() if smooth \
				else _carry_skeleton.global_transform
		target = (root * _carry_skeleton.get_bone_global_pose(_carry_bone)).orthonormalized() * _palm_local()
	var u := clampf((age - release) / maxf(snap_arrival_s() - release, 0.001), 0.0, 1.0)
	var at := _snap_from.origin.lerp(target.origin, u) + Vector3.UP * (tuning.snap_arc_m * 4.0 * u * (1.0 - u))
	# The long axis lines up with the flight, whichever end is nearer, so it never flips.
	var basis := _snap_from.basis.orthonormalized()
	var line := (target.origin - _snap_from.origin).normalized()
	if line.is_normalized():
		if basis.z.dot(line) < 0.0:
			line = -line
		var turn := Quaternion(basis.z.normalized(), line)
		basis = Basis(Quaternion.IDENTITY.slerp(turn, smoothstep(0.0, 0.35, u))) * basis
	basis = basis.rotated(basis.z.normalized(), (age - release) * tuning.spiral_spin_rad_per_s)
	basis = basis.orthonormalized().slerp(target.basis.orthonormalized(), smoothstep(0.75, 1.0, u))
	_place_held_mesh(Transform3D(basis, at), smooth)


## The team of whoever has the ball: `team` until a takeaway. While the ball is
## pitched or loose, the team of the last player who held it.
func holding_team() -> int:
	var carrier := _catcher_of(holder)
	if carrier != null:
		return carrier.team
	return _last_holding_team if _last_holding_team >= 0 else team


## The way the holding team attacks: `attack_dir` for the offense, the other
## way after an interception or a recovery by the defense.
func holding_dir() -> int:
	return attack_dir if holding_team() == team else -attack_dir


## Pitches the ball to the nearest trailing or level teammate of the carrier.
## Any time in a live play, past the line or not, and it doesn't use up the
## forward pass. Returns false, and changes nothing, if nobody can take it.
func lateral() -> bool:
	if not _live or state != State.HELD or is_winding_up() or lateral_tuning == null or pass_tuning == null or tuning == null:
		return false
	var carrier := _catcher_of(holder)
	if carrier == null or not carrier.is_inside_tree():
		return false
	var catchers := _catchers()
	var direction := holding_dir()
	var target: BallCatcher = null
	if preferred_lateral_target != null and is_instance_valid(preferred_lateral_target) \
			and Lateral.can_take(carrier, preferred_lateral_target, direction, lateral_tuning):
		target = preferred_lateral_target
	else:
		target = Lateral.pick_target(carrier, catchers, direction, lateral_tuning)
	if target == null:
		return false
	var from := holder.global_position + Vector3.UP * tuning.catch_height_m
	var aim := Lateral.lead_aim(from, target.global_position + Vector3.UP * tuning.catch_height_m,
			target.get_velocity(), lateral_tuning, pass_tuning)
	var pressured := Lateral.is_threatened(carrier, catchers, lateral_tuning)
	var gravity := pass_tuning.ball_gravity()
	# A carrier running upfield may pitch to where his teammate will be, ahead of the
	# release point but never ahead of the carrier when the ball arrives (#477).
	var rough := PassSolver.solve_lob(from, aim, lateral_tuning.pitch_speed_mps, gravity,
			from.y + lateral_tuning.pitch_min_rise_m)
	var allow := Lateral.forward_allowance_m(carrier.get_velocity(), direction,
			rough.flight_time if rough.valid else 0.0, lateral_tuning)
	var to := Lateral.pitch_target(from, aim, direction, pressured, lateral_tuning, rng, allow)
	var solution := PassSolver.solve_lob(from, to, lateral_tuning.pitch_speed_mps,
			gravity, from.y + lateral_tuning.pitch_min_rise_m)
	if not solution.valid:
		return false
	_record_los_crossing(from)
	_loose_origin = holder.global_position
	_has_loose_origin = true
	_start_flight(from, solution.velocity, gravity, solution.flight_time, target)
	flight_kind = &"pitch"
	_designed_toss_catch_chance = -1.0
	state = State.LATERAL
	preferred_lateral_target = null  # only the first pitch of an option run goes to the back
	lateraled.emit(carrier, target)
	return true


## Pitches a designed toss lateral to a swinging teammate (e.g. Toss Sweep, #384).
## Zero random scatter, leads the swinging runner slightly (never forward), and
## uses Lateral.designed_toss_catch_chance() for near-100% reliability unless the
## QB has very low throw_accuracy or the defense has an active Yeet Meter.
func pitch_designed_toss(target: BallCatcher) -> bool:
	if not _live or state != State.HELD or is_winding_up() or lateral_tuning == null or pass_tuning == null or tuning == null:
		return false
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return false
	var carrier := _catcher_of(holder)
	if carrier == null or not carrier.is_inside_tree() or target == carrier or target.team != carrier.team:
		return false
	var from := holder.global_position + Vector3.UP * tuning.catch_height_m
	var target_vel := Vector3.ZERO
	var target_body := target.get_parent() as CharacterBody3D
	if target_body != null:
		target_vel = Vector3(target_body.velocity.x, 0.0, target_body.velocity.z)
	var aim := target.global_position + target_vel * lateral_tuning.toss_lead_time_s + Vector3.UP * tuning.catch_height_m
	var direction := holding_dir()
	if (aim.z - from.z) * direction > 0.0:
		aim.z = from.z
	if Vector2(aim.x - from.x, aim.z - from.z).length() > lateral_tuning.max_range_m:
		return false
	var gravity := pass_tuning.ball_gravity()
	var solution := PassSolver.solve_lob(from, aim, lateral_tuning.pitch_speed_mps,
			gravity, from.y + lateral_tuning.pitch_min_rise_m)
	if not solution.valid:
		return false
	var def_team := 1 - holding_team()
	var def_yeet := def_team >= 0 and def_team < yeet_active_teams.size() and yeet_active_teams[def_team]
	_designed_toss_catch_chance = Lateral.designed_toss_catch_chance(
			holder_throw_accuracy(), def_yeet, lateral_tuning)
	_record_los_crossing(from)
	_loose_origin = holder.global_position
	_has_loose_origin = true
	_start_flight(from, solution.velocity, gravity, solution.flight_time, target)
	flight_kind = &"pitch"
	state = State.LATERAL
	lateraled.emit(carrier, target)
	return true


## Launches an already-solved pass (issue #669): starts the flight from `from`
## along `velocity` under `gravity` for `flight_time` seconds and puts the ball
## IN_FLIGHT in one call, with no throw windup and no signal. Tools and tests
## solve their lob with PassSolver and hand the solution here, the way the
## wall-catch demo and the drill runner do.
func launch_solved_pass(from: Vector3, velocity: Vector3, gravity: float,
		flight_time: float, air_drag := 0.0) -> void:
	_start_flight(from, velocity, gravity, flight_time, null, air_drag)
	flight_kind = &"lob"
	_tips = 0
	state = State.IN_FLIGHT


## Knocks the ball loose with this velocity: the Loose rigid body takes over
## and anyone can pick it up. The play stays live.
func fumble(velocity := Vector3.ZERO) -> void:
	if not _live or lateral_tuning == null:
		return
	cancel_windup()
	_track_holder_crossing()
	_record_los_crossing(global_position)
	_press_slot = -1
	_flight_target = null
	_reset_visual_spin()
	if not _has_loose_origin:
		_loose_origin = holder.global_position if holder != null and is_instance_valid(holder) else global_position
		_has_loose_origin = true
	holder = null
	state = State.LOOSE
	_set_loose(true, velocity)
	fumbled.emit()


## True while a forward pass can still be thrown this play.
func can_throw() -> bool:
	return not is_winding_up() and _throw_allowed()


## can_throw() without the windup rule: the release asks this, since the throw
## it is releasing is the one winding up.
func _throw_allowed() -> bool:
	return _live and state == State.HELD and not _forward_pass_thrown and not forward_passes_disabled \
		and holding_team() == team \
		and tuning != null and pass_tuning != null \
		and holder != null and is_instance_valid(holder) and holder.is_inside_tree() \
		and not has_crossed_los()


## Also sample the holder here, since input or AI can ask between ball steps.
func has_crossed_los() -> bool:
	_track_holder_crossing()
	return _ball_crossed_los


func _track_holder_crossing() -> void:
	if _live and state == State.HELD and is_instance_valid(holder) and holder.is_inside_tree():
		_record_los_crossing(holder.global_position)


func _record_los_crossing(position_m: Vector3) -> void:
	if _live and not _ball_crossed_los and not is_behind_line(position_m):
		_ball_crossed_los = true


## True if a point is behind (or on) the line of scrimmage for the offense.
func is_behind_line(point: Vector3) -> bool:
	return (point.z - line_of_scrimmage_z) * attack_dir <= 0.0


## A button press of this many seconds throws a lob (true) or a bullet (false).
static func is_lob_press(duration_s: float, t: BallTuning) -> bool:
	return duration_s < t.hold_threshold_s


## Throws the forward pass to the receiver in this roster slot. With
## `allow_underthrow` off (the AI) a pass beyond the QB's throw range is refused;
## on (a human) it falls short (#265). `lead_dir` is the QB's stick as a flat
## world direction (length 0 to 1, #275): it moves the landing point by up to
## pass_tuning.stick_lead_max_m, kept inside the walls. Zero (AI, neutral stick)
## is the plain throw. Returns false, and changes nothing, if the throw isn't
## allowed or can't reach them.
func throw_to_slot(slot: int, is_lob: bool, allow_underthrow := true, lead_dir := Vector3.ZERO, bank := false) -> bool:
	if not can_throw():
		return false
	return _begin_throw({"kind": Throw.SLOT, "slot": slot, "is_lob": is_lob,
			"allow_underthrow": allow_underthrow, "lead_dir": lead_dir, "bank": bank})


## The wall throw (#172, docs/gdd/05): the forward pass thrown while the QB
## hangs in the air off a wall jump, behind the line. Thrown at once from the
## press (no tap or hold), floated as a lob, and the landing may stray from the
## receiver by up to pass_tuning.wall_throw_scatter_m — the accuracy penalty.
## Pays pass_tuning.wall_throw_style_bonus style points on `wall_thrown` for
## the Yeet Meter. Returns false, and changes nothing, if the throw isn't
## allowed or can't reach the receiver. Has the same windup as any throw (#263).
func throw_wall_to_slot(slot: int) -> bool:
	if not can_throw():
		return false
	return _begin_throw({"kind": Throw.WALL, "slot": slot})


## True while a throw is winding up (#263): the ball is still in the hand.
func is_winding_up() -> bool:
	return not _windup_req.is_empty()


## Seconds until the windup releases the ball; 0 when not winding up.
func windup_left_s() -> float:
	return _windup_left_s if is_winding_up() else 0.0


## True while the throw winding up is a lob (#704: the QB's throw clip follows it).
func windup_is_lob() -> bool:
	return bool(_windup_req.get("is_lob", false))


## Drops a throw that is winding up (a tackle, sack or fumble got there first):
## the ball stays in the hand and the forward pass is not used up.
func cancel_windup() -> void:
	if _windup_req.is_empty():
		return
	var thrower := holder
	_windup_req = {}
	_windup_plan = {}
	_windup_left_s = 0.0
	throw_cancelled.emit(thrower)


## Checks the throw can be made, then releases it now, or starts the windup.
## Returns false, changing nothing, if it can't be made.
func _begin_throw(req: Dictionary) -> bool:
	var plan := _plan_throw(req)
	if plan.is_empty():
		return false
	var windup_s := tuning.throw_windup_s
	if windup_s > 0.0 and tuning.throw_windup_set_s > 0.0 and _holder_pocket_set():
		# Set in the pocket after his drop (#439): a quick release from the stance.
		windup_s = minf(windup_s, tuning.throw_windup_set_s)
	if windup_s <= 0.0:
		_release_throw(req, plan)
		return true
	_windup_req = req
	_windup_plan = plan
	_windup_left_s = windup_s
	throw_started.emit(holder, windup_s)
	throw_aimed.emit(holder, _aim_of(plan), _style_held())
	return true


## True when the holder is a QB set in the pocket after his dropback (issue #439).
func _holder_pocket_set() -> bool:
	if holder == null or not is_instance_valid(holder):
		return false
	var body: Object = holder if holder.has_method(&"read_move_input") else holder.get_parent()
	return body != null and is_instance_valid(body) and body.get(&"pocket_set") == true


## The flat direction from the holder toward where this plan lands.
func _aim_of(plan: Dictionary) -> Vector3:
	var landing: Vector3 = plan["landing"] if plan["receiver"] == null else (plan["solution"] as PassSolution).target
	var flat := Vector3(landing.x - holder.global_position.x, 0.0, landing.z - holder.global_position.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.ZERO


## True while the human thrower holds the Style modifier (LT / Ctrl). A CPU QB
## never does. Reads the same slot the pass buttons use.
func _style_held() -> bool:
	if holder == null or not is_instance_valid(holder):
		return false
	var body: Object = holder if holder.has_method(&"read_move_input") else holder.get_parent()
	if body == null or not is_instance_valid(body) or body.get(&"human_controlled") != true:
		return false
	var action := InputService.action_name(maxi(input_player_slot, 0), &"style")
	return InputMap.has_action(action) and Input.is_action_pressed(action)


## Ticks the windup and releases at the end. The throw is planned again from
## where everyone is now; if that no longer works the first plan stands. A QB
## who has gone over the line meanwhile keeps the ball.
func _step_windup(delta: float) -> void:
	_windup_left_s -= delta
	if _windup_left_s > 0.0:
		return
	var req := _windup_req
	var plan := _windup_plan
	if not _throw_allowed():
		cancel_windup()
		return
	var fresh := _plan_throw(req)
	_windup_req = {}
	_windup_plan = {}
	_windup_left_s = 0.0
	_release_throw(req, plan if fresh.is_empty() else fresh)


## What a throw would do from here: {from, solution, receiver, landing}, or an
## empty dictionary when it can't be made. A throw-away always has a plan.
func _plan_throw(req: Dictionary) -> Dictionary:
	var from := holder.global_position + Vector3.UP * tuning.release_height_m
	if req["kind"] == Throw.AWAY:
		var landing := throw_away_landing(holder.global_position)
		var away := PassSolver.throw_to(from, landing, Vector3.ZERO, pass_tuning, true,
				pass_tuning.max_range_m(holder_throw_power()), true)
		return {"from": from, "solution": away, "receiver": null, "landing": landing}
	var slot: int = req["slot"]
	if slot < 0 or slot >= receivers_by_slot.size():
		return {}
	var receiver := receivers_by_slot[slot]
	if receiver == null or not is_instance_valid(receiver) or not receiver.is_inside_tree() \
			or receiver.team != team:
		return {}
	var aim := receiver.global_position + Vector3.UP * tuning.catch_height_m
	var solution: PassSolution
	if req["kind"] == Throw.WALL:
		aim += _wall_throw_scatter()
		solution = PassSolver.throw_to(from, aim, receiver.get_velocity(), pass_tuning, true,
				pass_tuning.max_range_m(holder_throw_power()), true)
	else:
		var is_lob: bool = req["is_lob"]
		aim += _run_throw_scatter()
		if req.get("bank", false):
			var bank_wall_x := _nearest_bank_wall_x(from)
			if not is_nan(bank_wall_x):
				var wall_height := arena.wall_height_m if arena != null else INF
				var bank_sol := PassSolver.solve_bank_pass(from, aim, receiver.get_velocity(),
						bank_wall_x, pass_tuning.bullet_speed, pass_tuning, holder_throw_power(), wall_height)
				if bank_sol.valid and (arena == null or absf(bank_sol.bounce_point.z) <= arena.total_length_m() / 2.0 - arena.corner_no_wall_moves_m):
					solution = bank_sol
		if solution == null or not solution.valid:
			solution = PassSolver.throw_to(from, aim, receiver.get_velocity(), pass_tuning, is_lob,
					pass_tuning.max_range_m(holder_throw_power()), req["allow_underthrow"])
			var plain_target := solution.target
			if solution.valid:
				solution = _led(solution, from, aim, receiver.get_velocity(), is_lob,
						req["lead_dir"], req["allow_underthrow"])
			if solution.valid and weather != null:
				solution = _windblown(solution, plain_target, from, aim, receiver.get_velocity(),
						is_lob, req["allow_underthrow"])
	if not solution.valid:
		return {}
	return {"from": from, "solution": solution, "receiver": receiver, "landing": Vector3.ZERO}


## The ball leaves the hand on this plan.
func _release_throw(req: Dictionary, plan: Dictionary) -> void:
	var thrower := holder
	var solution: PassSolution = plan["solution"]
	var from: Vector3 = plan["from"]
	if req["kind"] == Throw.AWAY:
		_release_away(from, plan["landing"], solution)
		throw_released.emit(thrower)
		return
	var receiver: BallCatcher = plan["receiver"]
	# Every throw from here counts as the play's forward pass, even a backward
	# one. Laterals (#31) get their own path that doesn't use it up.
	_forward_pass_thrown = true
	_tips = 0
	var style_pass: bool = req["kind"] == Throw.WALL or _style_held()
	_start_flight(from, solution.velocity, pass_tuning.ball_gravity(), solution.flight_time, receiver, pass_tuning.air_drag)
	flight_kind = &"lob" if req["kind"] == Throw.WALL or (req.get("is_lob", false) and not solution.is_bank) else &"bullet"
	_style_flight = style_pass and not solution.is_bank
	if solution.is_bank:
		_bank_active = true
		_bank_bounced = false
		_bounce_point = solution.bounce_point
		_bounce_time = solution.bounce_time
		_post_bounce_velocity = solution.post_bounce_velocity
	state = State.IN_FLIGHT
	# `thrown` first so the AI, incoming-pass wiring and SFX see a normal pass,
	# then the wall-throw extra (same dual-signal pattern as caught/wall_caught).
	if req["kind"] == Throw.WALL:
		thrown.emit(receiver, true)
		wall_thrown.emit(receiver, pass_tuning.wall_throw_style_bonus)
	else:
		thrown.emit(receiver, false if solution.is_bank else req["is_lob"])
	throw_released.emit(thrower)


## X coordinate of the nearest wall-move-enabled sideline wall within
## pass_tuning.bank_pass_max_wall_dist_m, or NAN if none is reachable (#458).
func _nearest_bank_wall_x(from_pos: Vector3) -> float:
	if arena == null or pass_tuning == null or pass_tuning.bank_pass_max_wall_dist_m <= 0.0:
		return NAN
	var half_w := arena.total_width_m() / 2.0
	var max_dist := pass_tuning.bank_pass_max_wall_dist_m
	var best_x := NAN
	var best_dist := INF
	var candidates := [
		[half_w, ArenaData.Wall.LEFT_SIDE],
		[-half_w, ArenaData.Wall.RIGHT_SIDE],
	]
	for entry: Array in candidates:
		var wall_x: float = entry[0]
		var wall_idx: int = entry[1]
		if arena.wall_surfaces.size() == ArenaData.Wall.size() \
				and not Field.surface_allows_wall_moves(arena.wall_surfaces[wall_idx]):
			continue
		if is_inside_tree() and get_world_3d() != null:
			var space := get_world_3d().direct_space_state
			if space != null:
				var probe_y := maxf(from_pos.y, 0.5)
				var query := PhysicsRayQueryParameters3D.create(
						Vector3(from_pos.x, probe_y, from_pos.z),
						Vector3(wall_x + signf(wall_x) * 0.5, probe_y, from_pos.z),
						Field.WALL_COLLISION_MASK)
				var hit := space.intersect_ray(query)
				if not hit.is_empty() and not Field.allows_wall_moves(hit["collider"]):
					continue
		var dist := absf(wall_x - from_pos.x)
		if dist <= max_dist and dist < best_dist:
			best_dist = dist
			best_x = wall_x
	return best_x


## The current thrower's roster rating. A bare holder uses the tuning fallback.
func holder_throw_power() -> int:
	if not is_instance_valid(holder):
		return -1
	var body := holder as PlayerController
	if holder is BallCatcher:
		body = holder.get_parent() as PlayerController
	return body.player_data.throw_power if body != null and body.player_data != null else -1


func holder_throw_accuracy() -> int:
	if not is_instance_valid(holder):
		return -1
	var body := holder as PlayerController
	if holder is BallCatcher:
		body = holder.get_parent() as PlayerController
	return body.player_data.throw_accuracy if body != null and body.player_data != null else -1


## Weather wind (#378): the pass lands where the wind carries it, so the arc is
## solved for the drifted spot (the landing ring and the AI stay consistent).
## The stick lead already in the solution is kept.
func _windblown(solution: PassSolution, plain_target: Vector3, from: Vector3, aim: Vector3,
		receiver_vel: Vector3, is_lob: bool, allow_underthrow: bool) -> PassSolution:
	var wind := weather.pass_wind_offset(solution.flight_time, is_lob)
	if wind.length_squared() < 0.0001:
		return solution
	var led_shift := Vector3(solution.target.x - plain_target.x, 0.0, solution.target.z - plain_target.z)
	var drifted := PassSolver.throw_to(from, aim + led_shift + wind, receiver_vel, pass_tuning, is_lob,
			pass_tuning.max_range_m(holder_throw_power()), allow_underthrow)
	return drifted if drifted.valid else solution


## Lead passing (#275): re-solves `plain` so it lands `lead_dir` (flat, length 0
## to 1) times pass_tuning.stick_lead_max_m from where the plain throw lands,
## clamped inside the walls. Returns `plain` itself when there is no lead, or
## when the led throw can't be made.
func _led(plain: PassSolution, from: Vector3, aim: Vector3, receiver_vel: Vector3,
		is_lob: bool, lead_dir: Vector3, allow_underthrow: bool) -> PassSolution:
	var flat := Vector3(lead_dir.x, 0.0, lead_dir.z)
	if flat.length_squared() < 0.0001 or pass_tuning.stick_lead_max_m <= 0.0:
		return plain
	if flat.length() > 1.0:
		flat = flat.normalized()
	var base := plain.target
	var led := lead_landing_clamp(base + flat * pass_tuning.stick_lead_max_m)
	var shift := Vector3(led.x - base.x, 0.0, led.z - base.z)
	var solution := PassSolver.throw_to(from, aim + shift, receiver_vel, pass_tuning, is_lob,
			pass_tuning.max_range_m(holder_throw_power()), allow_underthrow)
	return solution if solution.valid else plain


## Keeps a led landing (#275) inside the walls, pass_tuning.stick_lead_wall_inset_m
## from them. Unchanged when there is no arena.
func lead_landing_clamp(point: Vector3) -> Vector3:
	if arena == null:
		return point
	var max_x := maxf(arena.total_width_m() / 2.0 - pass_tuning.stick_lead_wall_inset_m, 0.0)
	var max_z := maxf(arena.total_length_m() / 2.0 - pass_tuning.stick_lead_wall_inset_m, 0.0)
	return Vector3(clampf(point.x, -max_x, max_x), point.y, clampf(point.z, -max_z, max_z))


## The human QB's stick as a flat world direction (#275), length 0 to 1. Zero for
## a holder with no stick: AI, or a bare BallCatcher. Asks the holder, or its
## parent when the holder is a body component.
func human_lead_dir() -> Vector3:
	if holder == null or not is_instance_valid(holder):
		return Vector3.ZERO
	var body: Object = holder if holder.has_method(&"read_move_input") else holder.get_parent()
	if body == null or not is_instance_valid(body) or not body.has_method(&"read_move_input") \
			or body.get(&"human_controlled") != true:
		return Vector3.ZERO
	var dir: Vector3 = body.call(&"read_move_input")
	dir.y = 0.0
	return dir.limit_length(1.0)


## True while the holder hangs in the air straight after a wall jump (#172), so
## a receiver button press is a wall throw. Asks the holder, or its parent when
## the holder is a body component; anything without the answer, such as a bare
## BallCatcher, says no.
func holder_wall_airborne() -> bool:
	if holder == null or not is_instance_valid(holder) or not (holder is Node):
		return false
	if holder.has_method(&"is_wall_jump_airborne"):
		return holder.call(&"is_wall_jump_airborne")
	var body := (holder as Node).get_parent()
	return body != null and is_instance_valid(body) and body.has_method(&"is_wall_jump_airborne") \
		and body.call(&"is_wall_jump_airborne")


## Flat landing offset for a wall throw (#172): uniform over a disc of
## pass_tuning.wall_throw_scatter_m radius, drawn from the seeded rng so sims
## and tests repeat.
func _wall_throw_scatter() -> Vector3:
	var radius := pass_tuning.wall_throw_scatter_m * sqrt(rng.randf())
	var angle := rng.randf() * TAU
	return Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)


## The thrower's horizontal speed in m/s: 0 for a holder that is not a body.
func _holder_flat_speed() -> float:
	if holder == null or not is_instance_valid(holder):
		return 0.0
	var body := holder as PlayerController
	if body == null and holder is BallCatcher:
		body = holder.get_parent() as PlayerController
	return Vector2(body.velocity.x, body.velocity.z).length() if body != null else 0.0


## Flat landing offset for a throw made on the run (#461): a disc whose radius
## grows from 0 at run_throw_min_speed_mps to run_throw_scatter_m at
## run_throw_full_speed_mps. A set QB gets none and draws nothing from the rng.
func _run_throw_scatter() -> Vector3:
	if pass_tuning.run_throw_scatter_m <= 0.0:
		return Vector3.ZERO
	var min_speed := pass_tuning.run_throw_min_speed_mps
	var span := pass_tuning.run_throw_full_speed_mps - min_speed
	var over := _holder_flat_speed() - min_speed
	var share := 0.0
	if over > 0.0:
		share = 1.0 if span <= 0.0 else clampf(over / span, 0.0, 1.0)
	if share <= 0.0:
		return Vector3.ZERO
	var radius := pass_tuning.run_throw_scatter_m * share * sqrt(rng.randf())
	var angle := rng.randf() * TAU
	return Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)


## Pump fake (#113): the QB shows the throw to this roster slot without letting
## go. The ball stays in his hand, the forward pass is not used up, and he can
## throw or fake again at once. Returns false, changing nothing, if he can't throw
## or nobody is in that slot.
func pump_fake(slot: int) -> bool:
	if not can_throw() or slot < 0 or slot >= receivers_by_slot.size():
		return false
	var receiver := receivers_by_slot[slot]
	if receiver == null or not is_instance_valid(receiver) or not receiver.is_inside_tree() \
			or receiver.team != team:
		return false
	_pump_fake_left_s = tuning.pump_fake_s
	if is_instance_valid(_carry_visual) and _carry_visual.has_method(&"play_pump_fake"):
		_carry_visual.play_pump_fake(tuning.pump_fake_s)
	pump_faked.emit(receiver)
	return true


## True while the QB is mid-fake (for his animation state).
func is_pump_faking() -> bool:
	return _pump_fake_left_s > 0.0


## True while the local human QB can throw the ball away.
func accepts_throw_away_input() -> bool:
	return human_team >= 0 and team == human_team and can_throw()


## The QB throws the ball out of play toward the nearest wall (a lob that uses
## up the forward pass, #112). When it lands nobody can catch it: the play is
## dead as an incomplete pass, so no turnover and the down counts. Returns
## false, and changes nothing, if the QB cannot throw now.
func throw_away() -> bool:
	if not can_throw():
		return false
	return _begin_throw({"kind": Throw.AWAY})


## Immediately grounds a throw-away as an incomplete pass (used by LiveBallPort.flush_whistle, #832).
func ground_throw_away() -> bool:
	if not can_throw():
		return false
	_forward_pass_thrown = true
	var landing := holder.global_position if is_instance_valid(holder) else global_position
	holder = null
	global_position = landing
	_settle_thrown_away(landing)
	return true


func _release_away(from: Vector3, landing: Vector3, solution: PassSolution) -> void:
	_forward_pass_thrown = true
	if not solution.valid:
		# Out of reach of any arc: ground it at his feet.
		landing = holder.global_position
		holder = null
		global_position = landing
		_settle_thrown_away(landing)
		return
	_throwing_away = true
	_start_flight(from, solution.velocity, pass_tuning.ball_gravity(), solution.flight_time, null, pass_tuning.air_drag)
	flight_kind = &"away"
	state = State.IN_FLIGHT


## Where a throw-away from here comes down: on the ground, on the nearest wall
## (sideline or end) less pass_tuning.throw_away_inset_m. Straight down at the
## QB's feet when there is no arena.
func throw_away_landing(from: Vector3) -> Vector3:
	if arena == null:
		return Vector3(from.x, 0.0, from.z)
	var half_w := arena.total_width_m() / 2.0
	var half_l := arena.total_length_m() / 2.0
	var inset := pass_tuning.throw_away_inset_m
	var to_side := half_w - absf(from.x)
	var to_end := half_l - absf(from.z)
	if to_side <= to_end:
		return Vector3(signf(from.x if from.x != 0.0 else 1.0) * (half_w - inset), 0.0, from.z)
	return Vector3(from.x, 0.0, signf(from.z if from.z != 0.0 else float(attack_dir)) * (half_l - inset))


func _settle_thrown_away(landing: Vector3) -> void:
	var fall_velocity := arrival_velocity() if state == State.IN_FLIGHT else Vector3.ZERO
	_throwing_away = false
	state = State.DEAD
	_reset_visual_spin()
	_start_dead_tumble(fall_velocity)
	thrown_away.emit(landing)
	incomplete.emit()
	_bus().match_play_ended.emit()


## Moves the ball on by delta seconds. Called every physics frame; tests call it
## directly to step a flight without waiting.
func advance(delta: float) -> void:
	if _press_slot >= 0:
		_press_held_s += delta
	_pump_fake_left_s = maxf(_pump_fake_left_s - delta, 0.0)
	if is_winding_up():
		_step_windup(delta)
	_step_snap(delta)
	match state:
		State.HELD:
			_follow_holder()
		State.DEAD:
			_step_dead_tumble(delta)
		State.IN_FLIGHT, State.LATERAL:
			_t = minf(_t + delta, _flight_time)
			global_position = _flight_position_at(_t)
			_orient_along_flight()
			if state == State.IN_FLIGHT and _bank_active and not _bank_bounced and _t >= _bounce_time:
				_bank_bounced = true
				bank_bounced.emit(_bounce_point)
			if state == State.IN_FLIGHT and _t < _flight_time and _try_wall_catch():
				return
			if state == State.IN_FLIGHT and _t < _flight_time and not _tipped and _try_swat_on_path():
				return
			if state == State.IN_FLIGHT and _t < _flight_time and _try_hands_catch():
				return
			if state == State.IN_FLIGHT and _t < _flight_time and _tipped and _try_tip_touch():
				return
			if state == State.LATERAL and _t < _flight_time and _try_tip_lateral():
				return
			if state == State.LATERAL and _t < _flight_time and _try_pitch_hands():
				return
			_apply_spin(delta)
			if _t >= _flight_time:
				if state == State.LATERAL:
					_arrive_lateral()
				else:
					_arrive()
		State.LOOSE:
			if _loose_body != null:
				_settle_loose_body(delta)
				global_transform = _loose_body.global_transform
			if _live and _is_out_of_arena(global_position):
				# NFL fumble-out-of-bounds rule (#690): forward fumble OOB returns to
				# the fumble origin; backward fumble OOB is spotted where it went out.
				var exit_pos := _clamp_inside_arena(global_position, 0.0)
				var spot := exit_pos
				if _has_loose_origin:
					var origin_pos := _clamp_inside_arena(_loose_origin, 0.0)
					var fumbler_dir := float(attack_dir if holding_team() == team else -attack_dir)
					if (exit_pos.z - origin_pos.z) * fumbler_dir > 0.0:
						spot = origin_pos
				global_position = spot
				_has_loose_origin = false
				_set_loose(false)
				state = State.DEAD
				fumbled_out_of_bounds.emit(spot, holding_team())
				_bus().match_play_ended.emit()
				return
			_record_los_crossing(global_position)
			_try_recover()
			if state == State.LOOSE:
				_nudge_from_runners()


func _physics_process(delta: float) -> void:
	advance(delta)


func _process(_delta: float) -> void:
	# The hand's pose changes every rendered frame, not every physics tick: draw the
	# held ball on it here too, or at a run it trails the hand (#704).
	if state == State.HELD and _mesh != null and (is_instance_valid(_carry_skeleton) or _snap != Snap.NONE) \
			and _mesh.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF:
		_update_held_mesh(true)
	if _press_slot < 0:
		return
	if not accepts_pass_input():
		_press_slot = -1
		return
	# A held button throws a bullet as soon as it counts as a hold.
	if _held_seconds() >= tuning.hold_threshold_s:
		var slot := _press_slot
		_press_slot = -1
		throw_to_slot(slot, false, true, human_lead_dir(), _style_held())


## True while the local human can throw with the pass buttons.
func accepts_pass_input() -> bool:
	return human_team >= 0 and team == human_team and can_throw()


## True while the local human's team holds the ball in a live play, so the
## lateral button can pitch it.
func accepts_lateral_input() -> bool:
	return human_team >= 0 and _live and state == State.HELD and holding_team() == human_team


func _unhandled_input(event: InputEvent) -> void:
	# The pump fake modifier (#113). On a pad it is LB, which is also the lateral:
	# a QB's lateral press waits for the release, so LB + a receiver button fakes.
	var player_slot := maxi(input_player_slot, 0)
	var pump := InputService.action_name(player_slot, &"pump_fake")
	var lateral_action := InputService.action_name(player_slot, &"lateral")
	if InputMap.has_action(pump) and (input_player_slot < 0 or InputService.is_event_for_slot(event, input_player_slot)):
		if event.is_action_pressed(pump, false) and accepts_pass_input():
			_pump_held = true
			if InputMap.has_action(lateral_action) and event.is_action_pressed(lateral_action, false):
				_lateral_pending = true
				return
		elif event.is_action_released(pump):
			_pump_held = false
			if _lateral_pending:
				_lateral_pending = false
				if accepts_lateral_input() and lateral():
					get_viewport().set_input_as_handled()
				return
	# LB / Tab also does other things, so only mark it handled when a pitch goes.
	if InputMap.has_action(lateral_action) and event.is_action_pressed(lateral_action, false) \
			and accepts_lateral_input() \
			and (input_player_slot < 0 or InputService.is_event_for_slot(event, input_player_slot)):
		if lateral():
			get_viewport().set_input_as_handled()
			return
	# The throw-away shares its button with nothing, but follows the same slot rule.
	var away := InputService.action_name(player_slot, &"throw_away")
	if InputMap.has_action(away) and event.is_action_pressed(away, false) \
			and accepts_throw_away_input() \
			and (input_player_slot < 0 or InputService.is_event_for_slot(event, input_player_slot)):
		if throw_away():
			get_viewport().set_input_as_handled()
			return
	if not accepts_pass_input():
		_press_slot = -1
		return
	if input_player_slot >= 0 and not InputService.is_event_for_slot(event, input_player_slot):
		return
	# Slots map to pass_1, pass_2, ..; an 11v11 layout only needs more actions in data.
	for slot in receivers_by_slot.size():
		var action := InputService.action_name(player_slot, StringName("pass_%d" % (slot + 1)))
		if not InputMap.has_action(action):
			continue
		if event.is_action_pressed(action, false):
			var receiver := receivers_by_slot[slot]
			if receiver == null or not is_instance_valid(receiver) or not receiver.is_inside_tree() \
					or receiver.team != team:
				continue
			if _pump_held:
				# LB + receiver button: fake, don't throw, and the modifier no longer pitches.
				_lateral_pending = false
				if pump_fake(slot):
					get_viewport().set_input_as_handled()
				return
			# Hanging from a wall jump (#172): the press is the throw, no tap or hold.
			if holder_wall_airborne() and throw_wall_to_slot(slot):
				get_viewport().set_input_as_handled()
				return
			_press_slot = slot
			_press_held_s = 0.0
			get_viewport().set_input_as_handled()
			return
		if event.is_action_released(action) and _press_slot == slot:
			_press_slot = -1
			if throw_to_slot(slot, is_lob_press(_held_seconds(), tuning), true, human_lead_dir(), _style_held()):
				get_viewport().set_input_as_handled()
			return


func _arrive() -> void:
	if _throwing_away:
		_settle_thrown_away(global_position)
		return
	if _tipped:
		# A ball knocked up live came down untouched: it hit the ground.
		_end_incomplete()
		return
	var catchers := get_tree().get_nodes_in_group(BallCatcher.GROUP) if is_inside_tree() else []
	_contest_here(catchers)


## The receiver's catch-chance scale for this arrival: weather, arcade catch-up,
## and a tipped ball is harder to haul in (#476, #480).
func _arrival_catch_scale() -> float:
	var scale := _effective_catch_scale()
	if _tipped and pass_tuning != null:
		scale *= pass_tuning.tip_catch_scale
	return scale


## True while a tipped pass (#476) is on its deflected arc.
func is_tipped() -> bool:
	return _tipped and state == State.IN_FLIGHT


## A pass someone got a hand on but didn't hold can pop up live (#476, #866):
## off a defender (a swat when he is leaping) or off the receiver who bobbled
## it. It flies a short new arc and stays live until someone plays it or it
## comes down. Up to pass_tuning.tip_max times a pass, each less likely.
func _try_tip() -> bool:
	if _throwing_away or pass_tuning == null or not pass_tuning.tip_enabled or not is_inside_tree() \
			or _tips >= pass_tuning.tip_max:
		return false
	var catchers := _catchers()
	var toucher := CatchResolver.nearest_eligible(global_position, catchers, tuning, team, false)
	var chance := 0.0
	if toucher != null:
		chance = pass_tuning.swat_tip_chance if toucher.is_leaping() else pass_tuning.tip_chance
	else:
		toucher = CatchResolver.nearest_eligible(global_position, catchers, tuning, team, true)
		if toucher == null:
			return false
		chance = pass_tuning.bobble_chance
	if rng.randf() >= chance * pow(pass_tuning.tip_decay, _tips):
		return false
	_pop(toucher)
	return true


## Plays the ball where it is now: a contested ball may pop up live first (the
## toss-up), else the usual catch, pick or incomplete.
func _contest_here(catchers: Array) -> void:
	if _try_contest_pop(catchers):
		return
	_settle(CatchResolver.resolve(global_position, team, catchers, tuning, rng, _arrival_catch_scale()))


## The toss-up (#866): when a receiver and a defender can both reach the ball,
## it may bounce off their hands live before either rolls to catch it.
func _try_contest_pop(catchers: Array) -> bool:
	if _throwing_away or pass_tuning == null or not pass_tuning.tip_enabled \
			or pass_tuning.contest_pop_chance <= 0.0 or _tips >= pass_tuning.tip_max:
		return false
	var receiver := CatchResolver.nearest_eligible(global_position, catchers, tuning, team, true)
	var defender := CatchResolver.nearest_eligible(global_position, catchers, tuning, team, false)
	if receiver == null or defender == null:
		return false
	if rng.randf() >= pass_tuning.contest_pop_chance * pow(pass_tuning.tip_decay, _tips):
		return false
	_pop(defender)
	return true


## Knocks the ball up live off toucher on a short new arc down to the ground.
func _pop(toucher: BallCatcher) -> void:
	var v := arrival_velocity()
	var along := Vector3(v.x, 0.0, v.z)
	if along.length_squared() < 0.0001:
		along = Vector3(global_position.x - toucher.global_position.x, 0.0,
				global_position.z - toucher.global_position.z)
	if along.length_squared() < 0.0001:
		along = Vector3.FORWARD
	var swing := deg_to_rad(pass_tuning.tip_deflect_deg)
	along = along.normalized().rotated(Vector3.UP, rng.randf_range(-swing, swing))
	var up := pass_tuning.tip_pop_speed_mps * pass_tuning.tip_up_share
	var out := pass_tuning.tip_pop_speed_mps * sqrt(maxf(1.0 - pass_tuning.tip_up_share * pass_tuning.tip_up_share, 0.0))
	var from := global_position
	var gravity := _gravity if _gravity > 0.0 else pass_tuning.ball_gravity()
	var fall := maxf(from.y - pass_tuning.tip_ground_y_m, 0.0)
	var flight := (up + sqrt(up * up + 2.0 * gravity * fall)) / maxf(gravity, 0.001)
	_start_flight(from, along * out + Vector3.UP * up, gravity, maxf(flight, 0.1))
	flight_kind = &"tip"
	_tipped = true
	_tips += 1
	_touched[toucher.get_instance_id()] = 0.0
	tipped.emit(toucher)


## A ball knocked up live (#866): the first player whose hands reach it, of
## either team, plays it. The contest is a normal one (catch, pick, or nobody
## holds it, when it may pop up again or falls on), with tip_catch_scale.
func _try_tip_touch() -> bool:
	if pass_tuning == null or tuning == null:
		return false
	var reach := minf(pass_tuning.tip_hands_reach_m, tuning.catch_radius_m)
	var catchers := _catchers()
	var reached := false
	for node: Variant in catchers:
		var c := node as BallCatcher
		if c == null or not is_instance_valid(c) or not c.is_inside_tree() or _touched_recently(c):
			continue
		if _hands_reach(c, reach):
			reached = true
			break
	if not reached:
		return false
	for node: Variant in catchers:
		var c := node as BallCatcher
		if c != null and is_instance_valid(c) and c.is_inside_tree() and _hands_reach(c, reach):
			_touched[c.get_instance_id()] = _t
	_contest_here(catchers)
	return true


## Swats (#866): a leaping defender whose hands meet a pass on its way plays it
## there (pick, or a swat that knocks it up live), not only at the landing spot.
func _try_swat_on_path() -> bool:
	if _throwing_away or pass_tuning == null or tuning == null or not pass_tuning.tip_enabled \
			or _t < _flight_time * tuning.hands_check_after * 0.5 or (_bank_active and not _bank_bounced):
		return false
	var reach := minf(pass_tuning.tip_hands_reach_m, tuning.catch_radius_m)
	for node: Variant in _catchers():
		var c := node as BallCatcher
		if c == null or not is_instance_valid(c) or not c.is_inside_tree() or c.team == team or not c.is_leaping():
			continue
		if _hands_reach(c, reach):
			_contest_here(_catchers())
			return true
	return false


## A player who just had a go at the ball can't play it again for a moment, so
## one touch is one roll (he can still go up again for his own bobble).
const RETOUCH_S := 0.3


func _touched_recently(c: BallCatcher) -> bool:
	var id := c.get_instance_id()
	return _touched.has(id) and _t - float(_touched[id]) < RETOUCH_S


## True when the ball is within reach_m (flat) of c and between his knees and
## the top of his reach.
func _hands_reach(c: BallCatcher, reach_m: float) -> bool:
	var feet := c.global_position
	if Vector2(global_position.x - feet.x, global_position.z - feet.z).length() > reach_m:
		return false
	return global_position.y <= c.hands_top_y() and global_position.y >= feet.y + tuning.catch_height_m * 0.25


## A leaping receiver or defender can play the pass over their head (#32, #260).
## Resolve the contest here as if the ball had arrived.
func _try_wall_catch() -> bool:
	if _throwing_away:
		return false
	var catchers := _catchers()
	if CatchResolver.wall_catcher(global_position, team, catchers, tuning) == null:
		var wall_defenders := catchers.filter(func(c: BallCatcher) -> bool:
			if c.team == team or not c.is_leaping():
				return false
			var player := c.get_parent() as PlayerController
			return player != null and player.is_wall_catching())
		if CatchResolver.nearest_eligible(global_position, wall_defenders, tuning, team, false, true) == null:
			return false
	_contest_here(catchers)
	return true


## Hands on the path: a pass that flies within tuning.hands_reach_m (flat) of
## its receiver's hands, late in its flight and at a height he can reach, is
## played there and then, like an arrival. A receiver who slows, stops or cuts
## under a bullet still meets it, instead of the ball flying on to where he was
## going to be. Defenders near that spot contest it as usual.
func _try_hands_catch() -> bool:
	if _throwing_away or tuning == null or tuning.hands_reach_m <= 0.0 \
			or _t < _flight_time * tuning.hands_check_after or (_bank_active and not _bank_bounced):
		return false
	var target := flight_target()
	if target == null or not target.is_inside_tree():
		return false
	var feet := target.global_position
	var flat := Vector2(global_position.x - feet.x, global_position.z - feet.z).length()
	if flat > minf(tuning.hands_reach_m, tuning.catch_radius_m) or global_position.y > target.hands_top_y() \
			or global_position.y < feet.y + tuning.catch_height_m * 0.4:
		return false
	_contest_here(_catchers())
	return true


## A thrown ball points its nose along its path (the spiral turns the model
## about that axis), so a pass to the side or a lob coming down reads right.
func _orient_along_flight() -> void:
	var v := arrival_velocity() if is_in_flight() else _velocity
	if v.length_squared() < 0.0001:
		return
	var dir := v.normalized()
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.FORWARD
	global_basis = Basis.looking_at(dir, up)


## An incomplete pass is dead at once (the whistle goes), but the ball keeps
## falling: the Loose body bounces and tumbles it to rest, cosmetic only.
func _start_dead_tumble(velocity: Vector3) -> void:
	if _loose_body == null or lateral_tuning == null or tuning == null or tuning.dead_ball_speed_keep <= 0.0:
		return
	_set_loose(true, velocity * tuning.dead_ball_speed_keep)
	_dead_tumble = true


func _step_dead_tumble(delta: float) -> void:
	if not _dead_tumble or _loose_body == null:
		return
	_settle_loose_body(delta)
	global_transform = _loose_body.global_transform
	if global_position.y < LOOSE_VOID_Y_M or _loose_body.sleeping:
		_set_loose(false)


func _effective_catch_scale() -> float:
	if team >= 0 and team < catch_up_catch_scales.size():
		return catch_chance_scale * catch_up_catch_scales[team]
	return catch_chance_scale


## Whether the ball is following a solved pass or pitch trajectory.
func is_in_flight() -> bool:
	return state == State.IN_FLIGHT or state == State.LATERAL


## Intended receiver of the current pass or pitch, when it has one.
func flight_target() -> BallCatcher:
	return _flight_target if is_in_flight() and is_instance_valid(_flight_target) else null


## Position seconds from now on the arc, clamped to the landing.
func position_in(seconds: float) -> Vector3:
	if not is_in_flight():
		return global_position
	return _flight_position_at(clampf(_t + seconds, 0.0, _flight_time))


func _flight_position_at(t: float) -> Vector3:
	if _bank_active and t > _bounce_time:
		return PassSolver.position_at(_bounce_point, _post_bounce_velocity, _gravity, t - _bounce_time, _flight_air_drag)
	return PassSolver.position_at(_from, _velocity, _gravity, t, _flight_air_drag)


## The ball's velocity as it comes down, valid from the catch on (the catch
## handlers read it for the in-stride check, #232).
func arrival_velocity() -> Vector3:
	if _has_settled_arrival_velocity:
		return _settled_arrival_velocity
	if _bank_active and _t >= _bounce_time:
		return PassSolver.velocity_at(_post_bounce_velocity, _gravity, _t - _bounce_time, _flight_air_drag)
	return PassSolver.velocity_at(_velocity, _gravity, _t, _flight_air_drag)


## Seconds until the pass or pitch lands; 0 when neither is in flight.
func flight_time_left() -> float:
	return _flight_time - _t if is_in_flight() else 0.0


func _settle(outcome: Dictionary) -> void:
	var was_bank := _bank_active
	var settled_velocity := arrival_velocity()
	_bank_active = false
	_bank_bounced = false
	var catcher: BallCatcher = outcome["catcher"]
	match outcome["result"]:
		CatchResolver.Result.CATCH:
			var overhead := catcher.is_leaping() and global_position.y > catcher.standing_top_y()
			var was_style := _style_flight
			give_to(catcher)
			_settled_arrival_velocity = settled_velocity
			_has_settled_arrival_velocity = true
			if overhead:
				wall_caught.emit(catcher)
			if was_bank:
				bank_passed.emit(catcher, pass_tuning.bank_pass_style_bonus)
			caught.emit(catcher)
			if was_style and not was_bank and catcher.team == team:
				style_passed.emit(catcher, pass_tuning.wall_throw_style_bonus)
		CatchResolver.Result.INTERCEPTION:
			give_to(catcher)
			_settled_arrival_velocity = settled_velocity
			_has_settled_arrival_velocity = true
			intercepted.emit(catcher)
		_:
			if _try_tip():
				return
			if _tipped and _t < _flight_time:
				# Hands on it but nobody held it or knocked it up: it falls on, live.
				_has_settled_arrival_velocity = false
				return
			_settled_arrival_velocity = settled_velocity
			_has_settled_arrival_velocity = true
			_end_incomplete()


## The pass is dead: it falls and tumbles, the man it was for reacts, whistle.
func _end_incomplete() -> void:
	var fall_velocity := arrival_velocity()
	state = State.DEAD
	_reset_visual_spin()
	# The man it was for reacts if it came down at his hands (#755).
	var target_visual := _visual_of(_flight_target)
	if target_visual != null and target_visual.has_method(&"play_drop_react"):
		target_visual.play_drop_react(global_position, tuning.catch_radius_m)
	_start_dead_tumble(fall_velocity)
	incomplete.emit()
	_bus().match_play_ended.emit()


func _arrive_lateral() -> void:
	var target := flight_target()
	_flight_target = null
	var toss_chance := _designed_toss_catch_chance
	_designed_toss_catch_chance = -1.0
	if target != null and is_instance_valid(target) and target.is_inside_tree():
		var flat := Vector2(global_position.x - target.global_position.x,
			global_position.z - target.global_position.z)
		var base_reach := lateral_tuning.pitch_arrival_reach_m if lateral_tuning.pitch_arrival_reach_m > 0.0 \
				else tuning.catch_radius_m
		var reach := base_reach * (lateral_tuning.toss_reach_multiplier if toss_chance >= 0.0 else 1.0)
		var in_reach := flat.length() <= reach \
			and global_position.y <= target.hands_top_y()
		var chance := toss_chance if toss_chance >= 0.0 else Lateral.catch_chance(target, lateral_tuning)
		if in_reach and rng.randf() < chance:
			give_to(target)
			lateral_caught.emit(target)
			return
	_drop_lateral()


## A pitch meets its teammate's hands on the way (#867): played there, like an
## arrival, so a runner who outran or overran the aim point still takes it.
func _try_pitch_hands() -> bool:
	if lateral_tuning == null or lateral_tuning.pitch_hands_reach_m <= 0.0 or _t < _flight_time * 0.4:
		return false
	var target := flight_target()
	if target == null or not target.is_inside_tree() or not _hands_reach(target, lateral_tuning.pitch_hands_reach_m):
		return false
	_arrive_lateral()
	return true


## A leaping opponent can tip an overhead pitch into a live loose ball.
func _try_tip_lateral() -> bool:
	if CatchResolver.nearest_eligible(global_position, _catchers(), tuning, holding_team(), false, true) == null:
		return false
	_drop_lateral()
	return true


func _drop_lateral() -> void:
	var current_velocity := _velocity + Vector3.DOWN * _gravity * _t
	fumble(current_velocity * lateral_tuning.drop_speed_keep)


## Runners that were inside the nudge radius last frame, so a brush nudges once (#556).
var _nudge_touching: Dictionary = {}


## A fast runner passing close to the loose ball adds some of their velocity to it,
## once per touch. Does nothing while runner_nudge_factor is 0.
func _nudge_from_runners() -> void:
	if lateral_tuning == null or lateral_tuning.runner_nudge_factor <= 0.0 or _loose_body == null:
		return
	var touching: Dictionary = {}
	for node: Variant in _catchers():
		if not is_instance_valid(node) or not (node is BallCatcher):
			continue
		var c := node as BallCatcher
		var d := Vector2(global_position.x - c.global_position.x,
			global_position.z - c.global_position.z).length()
		if d > lateral_tuning.runner_nudge_radius_m:
			continue
		var id := c.get_instance_id()
		touching[id] = true
		if _nudge_touching.has(id):
			continue
		var push := LooseNudge.nudge(c.get_velocity(), c.global_position, global_position, lateral_tuning)
		if push != Vector3.ZERO:
			_loose_body.linear_velocity += push
	_nudge_touching = touching


func _try_recover() -> void:
	if not _live or global_position.y > lateral_tuning.recover_height_m:
		return
	var best: BallCatcher = null
	var best_d := INF
	for node: Variant in _catchers():
		if not is_instance_valid(node) or not (node is BallCatcher):
			continue
		var c := node as BallCatcher
		var d := Vector2(global_position.x - c.global_position.x,
			global_position.z - c.global_position.z).length()
		if d <= lateral_tuning.recover_radius_m and d < best_d:
			best = c
			best_d = d
	if best != null:
		var spot := _mesh.global_transform if _mesh != null and _mesh.is_inside_tree() else Transform3D.IDENTITY
		give_to(best)
		# The recovery clip (#755): the ball waits on the turf for his hand.
		if _mesh != null and is_instance_valid(_carry_visual) and _carry_visual.has_method(&"play_recovery") \
				and _carry_visual.play_recovery():
			_turf_spot = spot
			_on_turf = true
			_update_held_mesh()
		recovered.emit(best, best.team != team)


func _on_phase_changed(phase: int, previous: int, _is_try: bool) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE
	if _live and _snap == Snap.SET:
		_snap_arrival_s = snap_arrival_s()
		_snap = Snap.FLY
		_snap_age_s = 0.0
	elif not _live and phase != MatchStateMachine.Phase.PRE_SNAP:
		_end_snap()
	if previous == MatchStateMachine.Phase.LIVE:
		preferred_lateral_target = null  # an option run's pitch back is for that play only (#477)
	if not _live:
		# A throw-away still in the air when the play ends must not carry over.
		_throwing_away = false
	if not _live or phase == MatchStateMachine.Phase.PRE_SNAP:
		cancel_windup()
	if not _live:
		_press_slot = -1
		_pump_held = false
		_lateral_pending = false
		_pump_fake_left_s = 0.0
		_has_loose_origin = false
	if phase == MatchStateMachine.Phase.PRE_SNAP:
		ended_live_state = State.DEAD
		_forward_pass_thrown = false
		_ball_crossed_los = false
		_press_slot = -1
		_last_holding_team = -1
		_reset_spike_draw()
	elif phase == MatchStateMachine.Phase.LIVE:
		ended_live_state = State.DEAD
	if not _live and state in [State.IN_FLIGHT, State.LATERAL, State.LOOSE]:
		# The play ended some other way while the ball was in the air or loose.
		ended_live_state = state
		_flight_target = null
		_bank_active = false
		_bank_bounced = false
		_settled_arrival_velocity = Vector3.ZERO
		_has_settled_arrival_velocity = false
		_set_loose(false)
		_reset_visual_spin()
		state = State.DEAD


func _follow_holder() -> void:
	if holder != null and is_instance_valid(holder) and holder.is_inside_tree() and is_inside_tree():
		global_position = holder.global_position + Vector3.UP * tuning.catch_height_m
		_record_los_crossing(global_position)
		_update_held_mesh()


## Find the animated hand once when possession changes. The capsule and the
## catcher remain the gameplay anchors for release, fumble and collision.
func _find_carry_hand() -> void:
	_carry_skeleton = null
	_grip = -1
	_grip_blend_left_s = 0.0
	_carry_bone = -1
	_carry_forearm = -1
	_carry_chest = -1
	_carry_upper_arm = -1
	_carry_body_segments = []
	if is_instance_valid(_carry_visual) and _carry_visual.has_method(&"set_held_ball"):
		_carry_visual.set_held_ball(null)
	_carry_visual = null
	_carry_left = false
	_carry_body = holder
	if not is_instance_valid(holder):
		return
	var player := holder.get_parent() as PlayerController if holder is BallCatcher else holder as PlayerController
	if player == null:
		return
	_carry_body = player
	_carry_left = player.player_data != null and player.player_data.dominant_hand == PlayerData.Hand.LEFT
	var visual := player.get_node_or_null(^"Visual")
	if visual == null:
		return
	var hand := "LeftHand" if _carry_left else "RightHand"
	for skeleton: Skeleton3D in visual.find_children("*", "Skeleton3D", true, false):
		var bone := skeleton.find_bone(hand)
		if bone >= 0:
			_carry_skeleton = skeleton
			_carry_bone = bone
			_carry_forearm = skeleton.find_bone("LeftLowerArm" if _carry_left else "RightLowerArm")
			_carry_chest = skeleton.find_bone("Chest")
			_carry_upper_arm = skeleton.find_bone("LeftUpperArm" if _carry_left else "RightUpperArm")
			_carry_body_segments = _body_segments(skeleton)
			_carry_visual = visual
			# Every holder's visual hears it holds the ball, CPU or human (#734).
			if visual.has_method(&"set_held_ball"):
				visual.set_held_ball(self)
			if _mesh != null:
				_mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			return


## `smooth` (the per-frame redraw) reads the bodies where they are drawn between
## physics ticks, so the ball stays on the hand at any speed.
func _update_held_mesh(smooth := false) -> void:
	if _mesh == null or not is_instance_valid(_carry_body):
		return
	smooth = smooth and _carry_body.is_inside_tree()
	if _snap != Snap.NONE and is_instance_valid(snapper):
		_draw_snap(smooth)
		return
	# The drawn spike bounce (#738) takes over from the hand entirely once it has
	# started, and holds at its rest point until give_to() or the next play resets it.
	_spike_draw_step(smooth)
	if _spike_draw_age_s >= 0.0:
		_place_held_mesh(_spike_draw_transform(_spike_draw_age_s), smooth)
		return
	var facing := (_carry_body.get_global_transform_interpolated().basis if smooth \
			else _carry_body.global_basis).orthonormalized()
	var offset := tuning.carry_offset_m
	if not _carry_left:
		offset.x = -offset.x
	var ready := _ready_basis(smooth)
	if not is_instance_valid(_carry_skeleton):
		_place_held_mesh(Transform3D(ready, global_position + facing * offset), smooth)
		return
	var root := _carry_skeleton.get_global_transform_interpolated() if smooth \
			else _carry_skeleton.global_transform
	var hand := (root * _carry_skeleton.get_bone_global_pose(_carry_bone)).orthonormalized()
	if _away_draw(hand, smooth):
		return
	var held := _held_in_hand(root, hand, ready)
	var grip: int = held[0]
	var world: Transform3D = held[1]
	# A change of grip eases over carry_grip_blend_s, measured against the hand, so
	# the ball does not jump between the hand, the palm and the tuck.
	if grip != _grip:
		if _grip >= 0 and tuning.carry_grip_blend_s > 0.0:
			_grip_from = _grip_last
			_grip_blend_left_s = tuning.carry_grip_blend_s
		_grip = grip
	var local := hand.affine_inverse() * world
	if _grip_blend_left_s > 0.0:
		if not smooth:
			_grip_blend_left_s = maxf(_grip_blend_left_s - get_physics_process_delta_time(), 0.0)
		local = _grip_from.interpolate_with(local, smoothstep(0.0, 1.0,
				1.0 - _grip_blend_left_s / tuning.carry_grip_blend_s))
	_grip_last = local
	_place_held_mesh(hand * local, smooth)


## Starts or advances the drawn spike bounce (#738). The clock runs on physics
## ticks; a rendered-frame redraw only draws where the clock is. The trigger is
## the holder's visual saying a spike celebration has passed its release time; a
## visual without the hooks (or no celebration) never starts it.
func _spike_draw_step(smooth: bool) -> void:
	if _spike_draw_age_s >= 0.0:
		if not smooth:
			_spike_draw_age_s += get_physics_process_delta_time()
		return
	if _carry_visual == null or not is_instance_valid(_carry_visual) \
			or not _carry_visual.has_method(&"spike_celebration_age_s") \
			or not _carry_visual.has_method(&"spike_release_s"):
		return
	var age_s := float(_carry_visual.spike_celebration_age_s())
	if age_s < 0.0 or age_s < float(_carry_visual.spike_release_s()):
		return
	# Start from where the ball is drawn now: the carry hand's last placement, or
	# the plain held-ball spot without a skeleton. It rolls toward where the hand
	# sits from the body — the slam puts it out front.
	_spike_draw_from = _mesh.global_transform.origin
	_spike_draw_basis = _mesh.global_transform.basis
	var flat := _spike_draw_from - _carry_body.global_position
	flat.y = 0.0
	_spike_draw_roll_dir = flat.normalized() if flat.length() > 0.01 else Vector3.ZERO
	_spike_draw_age_s = 0.0


## Where the drawn spike ball is `age_s` after leaving the hand (#738): a drop to
## the turf, one parabolic bounce to spike_bounce_height_m, then an ease-out roll
## to rest, rolling as it goes. Everything here is the drawn mesh; possession and
## the ball node never move.
func _spike_draw_transform(age_s: float) -> Transform3D:
	var g := maxf(tuning.spike_gravity_mps2, 0.01)
	var rest_y := maxf(tuning.ball_radius_m, 0.01)
	var drop_m := maxf(_spike_draw_from.y - rest_y, 0.0)
	var fall_s := sqrt(2.0 * drop_m / g)
	var bounce_s := 2.0 * sqrt(2.0 * maxf(tuning.spike_bounce_height_m, 0.0) / g)
	var roll_s := maxf(tuning.spike_roll_s, 0.001)
	var pos := _spike_draw_from
	var rolled := 0.0
	if age_s < fall_s:
		pos.y = _spike_draw_from.y - drop_m * pow(age_s / maxf(fall_s, 0.001), 2.0)
	elif age_s < fall_s + bounce_s:
		var u := (age_s - fall_s) / maxf(bounce_s, 0.001)
		pos.y = rest_y + 4.0 * tuning.spike_bounce_height_m * u * (1.0 - u)
	else:
		var u := clampf((age_s - fall_s - bounce_s) / roll_s, 0.0, 1.0)
		rolled = tuning.spike_roll_m * (1.0 - (1.0 - u) * (1.0 - u))
		pos += _spike_draw_roll_dir * rolled
		pos.y = rest_y
	var basis := _spike_draw_basis
	if rolled > 0.0 and _spike_draw_roll_dir.length_squared() > 0.5:
		var axis := Vector3.UP.cross(_spike_draw_roll_dir)
		if axis.length_squared() > 0.5:
			basis = Basis(axis.normalized(), rolled / rest_y) * basis
	return Transform3D(basis.orthonormalized(), pos)


## Puts the drawn spike ball back in the hand: give_to() or the next play (#738).
func _reset_spike_draw() -> void:
	_spike_draw_age_s = -1.0
	_spike_draw_from = Vector3.ZERO
	_spike_draw_basis = Basis.IDENTITY
	_spike_draw_roll_dir = Vector3.ZERO


## The carrier's facing, tipped carry_ready_angle_deg nose-up while he may still pass.
func _ready_basis(smooth: bool) -> Basis:
	var facing := (_carry_body.get_global_transform_interpolated().basis if smooth \
			else _carry_body.global_basis).orthonormalized()
	var can_pass := _live and not _forward_pass_thrown and not forward_passes_disabled \
			and not _ball_crossed_los and _last_holding_team == team
	return facing.rotated(facing.x, -deg_to_rad(tuning.carry_ready_angle_deg)) if can_pass else facing


## Which grip the hand holds the ball in, and the ball's world transform in it:
## [grip, Transform3D]. `hand` is the carry hand bone in world space.
func _held_in_hand(root: Transform3D, hand: Transform3D, ready: Basis) -> Array:
	var grip := GRIP_HAND
	var world := _seated_in_hand(hand, ready)
	var visual_ok := is_instance_valid(_carry_visual)
	if _carry_forearm >= 0 and _carry_chest >= 0 and visual_ok \
			and _carry_visual.has_method(&"is_ball_tucked") and _carry_visual.is_ball_tucked():
		# Tucked (#704, #740): the ball lies along the forearm, between it and the
		# ribs, its nose in the palm (the clip's hand caps it palm back) for the
		# fingers to curl over and its tail back against the ribs.
		var elbow := root * _carry_skeleton.get_bone_global_pose(_carry_forearm).origin
		var along := (hand.origin - elbow).normalized()
		var chest := root * _carry_skeleton.get_bone_global_pose(_carry_chest).origin
		var inward := chest - hand.origin
		inward = (inward - along * inward.dot(along)).normalized()
		if along.is_normalized() and inward.is_normalized():
			grip = GRIP_TUCK
			# The nose is the palm's middle, taken off the palm's face, then pushed
			# carry_tuck_nose_in_m further in; across the arm the ball keeps to the ribs.
			var palm := hand.basis.x if _carry_left else -hand.basis.x
			var at_palm := hand.basis.y * tuning.grip_palm_centre_m + palm * tuning.carry_palm_skin_m
			var across := at_palm - along * at_palm.dot(along) - inward * at_palm.dot(inward)
			world = Transform3D(Basis(inward.cross(along), inward, along).orthonormalized(),
					hand.origin + across + inward * tuning.carry_tuck_in_m
					+ along * (at_palm.dot(along) - tuning.ball_half_length_m + tuning.carry_tuck_nose_in_m))
	elif visual_ok and _carry_visual.has_method(&"is_ball_in_palms") and _carry_visual.is_ball_in_palms():
		# In his palms (#704): a QB's hold and throw clips are posed with the ball
		# against the palm, so it is drawn there and not through the hand. The palm
		# faces the hand bone's -X on a right hand and +X on a left.
		grip = GRIP_PALM
		var palm := hand.basis.x if _carry_left else -hand.basis.x
		# Held and wound up alike (#734), the ball turns with the hand, its nose along
		# the fingers turned carry_hold_twist_deg across the palm, laces under the
		# finger pads. Locked to the hand, the fingers wrap the ball where it is drawn.
		var twist := deg_to_rad(tuning.carry_hold_twist_deg) * (-1.0 if _carry_left else 1.0)
		var nose := hand.basis.y.rotated(palm, twist)
		var basis := _laces_to_fingers(Basis(nose.cross(palm), -palm, nose).orthonormalized(), hand, palm,
				tuning.grip_lace_roll_deg)
		world = Transform3D(basis, hand.origin + hand.basis.y * tuning.carry_palm_along_m
				+ palm * tuning.carry_palm_out_m)
		# The ball-spin taunt (#738, Decision 3): the ball turns about the palm
		# normal while the clip plays — the ball spins, never the body. Visual only.
		if _carry_visual.has_method(&"ball_spin_progress") and _carry_visual.has_method(&"ball_spin_turns"):
			var spin_progress := float(_carry_visual.ball_spin_progress())
			if spin_progress >= 0.0:
				var turns := float(_carry_visual.ball_spin_turns())
				if turns > 0.0:
					var spin_angle := TAU * turns * smoothstep(0.0, 1.0, spin_progress)
					world = Transform3D(Basis(palm, spin_angle) * world.basis.orthonormalized(),
							world.origin)
	return [grip, world]


## The holder's torso and thigh as [from bone, to bone, thigh] segments.
static func _body_segments(skeleton: Skeleton3D) -> Array:
	var out := []
	for pair: Array in [["Hips", "Spine", false], ["Spine", "Chest", false], ["Chest", "UpperChest", false],
			["LeftUpperLeg", "LeftLowerLeg", true], ["RightUpperLeg", "RightLowerLeg", true]]:
		var a := skeleton.find_bone(pair[0])
		var b := skeleton.find_bone(pair[1])
		if a >= 0 and b >= 0:
			out.append([a, b, pair[2]])
	return out


## How far the ball at `ball` is into the holder's torso or thighs, as the push
## that takes it out along the way from the nearest bone line (zero when clear).
## `root` takes the skeleton to the space `ball` is in. Each capsule is judged by
## the ball's own extent along that way.
func _body_push(root: Transform3D, ball: Transform3D) -> Vector3:
	var worst := Vector3.ZERO
	var to_ball := ball.basis.inverse()
	for seg: Array in _carry_body_segments:
		var a := root * _carry_skeleton.get_bone_global_pose(seg[0]).origin
		var b := root * _carry_skeleton.get_bone_global_pose(seg[1]).origin
		var ab := b - a
		var t := clampf((ball.origin - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		var away := ball.origin - (a + ab * t)
		var dist := away.length()
		if dist < 0.000001:
			continue
		var dir := away / dist
		var n := to_ball * dir
		var reach := Vector3(n.x * tuning.ball_radius_m, n.y * tuning.ball_radius_m,
				n.z * tuning.ball_half_length_m).length()
		var radius := tuning.carry_thigh_radius_m if seg[2] else tuning.carry_torso_radius_m
		var depth := radius + reach - dist
		if depth > worst.length():
			worst = dir * depth
	return worst


## Swings the arms clear (#741), on the posed skeleton before the fingers wrap, so
## the ball is then drawn from the arms as they stand. Where a pose has the carry
## palm against the belly or thigh, the ball seated on it would be in the body: the
## arm turns about the shoulder just far enough to carry hand and ball out
## together. The other hand, when a finger of the clip is in the ball (the QB's off
## hand at the snap, a two-hand hold), is turned off it the same way.
func clear_arm_of_body(skeleton: Skeleton3D) -> void:
	# While the snap is drawn the ball is not in his hand, so his arms stay as posed (#739).
	if state != State.HELD or is_snap_drawn() or skeleton != _carry_skeleton or _carry_upper_arm < 0 \
			or _carry_body_segments.is_empty() or not is_instance_valid(_carry_body):
		return
	for _i in 4:
		var hand := skeleton.get_bone_global_pose(_carry_bone).orthonormalized()
		var held := _held_in_hand(Transform3D.IDENTITY, hand, Basis())
		if held[0] != GRIP_HAND:
			break
		var push := _body_push(Transform3D.IDENTITY, held[1])
		# Ease in with the grip change, so the arm does not swing out in one frame
		# when the ball comes out of the tuck or the palms.
		if _grip_blend_left_s > 0.0 and tuning.carry_grip_blend_s > 0.0:
			push *= smoothstep(0.0, 1.0, 1.0 - _grip_blend_left_s / tuning.carry_grip_blend_s)
		if push.length() < 0.002:
			break
		_swing_arm(skeleton, _carry_upper_arm, _carry_bone, push)
	var hand := skeleton.get_bone_global_pose(_carry_bone).orthonormalized()
	var ball: Transform3D = (_held_in_hand(Transform3D.IDENTITY, hand, Basis()) as Array)[1]
	var side := "Right" if _carry_left else "Left"
	var off_hand := skeleton.find_bone(side + "Hand")
	var off_upper := skeleton.find_bone(side + "UpperArm")
	if off_hand < 0 or off_upper < 0:
		return
	for _i in 3:
		var push := _finger_push(skeleton, side, ball)
		if push.length() < 0.002:
			return
		_swing_arm(skeleton, off_upper, off_hand, push)


## Turns an arm about its shoulder so its hand moves by about `push` (skeleton space).
func _swing_arm(skeleton: Skeleton3D, upper_bone: int, hand_bone: int, push: Vector3) -> void:
	var parent := skeleton.get_bone_parent(upper_bone)
	var upper := skeleton.get_bone_global_pose(upper_bone)
	var reach := skeleton.get_bone_global_pose(hand_bone).origin - upper.origin
	if reach.length_squared() < 0.000001:
		return
	var turned := Basis(Quaternion(reach.normalized(), (reach + push).normalized())) * upper.basis.orthonormalized()
	var parent_basis := skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis()
	skeleton.set_bone_pose_rotation(upper_bone, (parent_basis.inverse() * turned).get_rotation_quaternion())


## How far, and which way, a hand's fingers (as the clip poses them) must move to
## be out of the ball at `ball` (skeleton space): the deepest joint's way out.
func _finger_push(skeleton: Skeleton3D, side: String, ball: Transform3D) -> Vector3:
	var to_ball := ball.affine_inverse()
	var r := tuning.ball_radius_m
	var h := tuning.ball_half_length_m
	var skin := tuning.grip_finger_radius_m
	var worst := Vector3.ZERO
	for finger: String in ["Index", "Middle", "Ring", "Little", "Thumb"]:
		var joints := ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" else ["Proximal", "Intermediate", "Distal"]
		var prev := Vector3.INF
		for joint: String in joints:
			var bone := skeleton.find_bone(side + finger + joint)
			if bone < 0:
				continue
			var at := skeleton.get_bone_global_pose(bone).origin
			for point: Vector3 in ([at] if prev == Vector3.INF else [at, (at + prev) * 0.5]):
				var local := to_ball * point
				# Against the ball grown by the finger's radius, so the push goes to
				# zero at the surface rather than stepping in.
				var depth := BallGrip.depth_at(local, r, h, skin)
				if depth >= 1.0 or depth < 0.0001:
					continue
				# Out along the surface's normal there, by how far in it is (about).
				var normal := ball.basis * Vector3(local.x / (r * r), local.y / (r * r), local.z / (h * h))
				var out := (1.0 - depth) * (r + skin)
				if out > worst.length():
					worst = normal.normalized() * out
			prev = at
	return worst


## The ball seated in an open carry hand (#734): its surface on the palm, not the
## hand through it, rolled about its nose so the laces sit under the fingers.
## Worked out from the hand alone, so it keeps no state and turns with the hand.
func _seated_in_hand(hand: Transform3D, _facing: Basis) -> Transform3D:
	var palm := hand.basis.x if _carry_left else -hand.basis.x
	# Locked to the hand, so it never turns or flips in the hand: the nose along
	# carry_seat_nose, which is where a runner's facing sits in his carry hand on
	# average, so the ball still points upfield; laces under the finger pads.
	var local := tuning.carry_seat_nose.normalized()
	if _carry_left:
		local.x = -local.x
	var nose := (hand.basis * local).normalized()
	var side := nose.cross(palm)
	if side.length_squared() < 0.0001:
		side = nose.cross(hand.basis.y)
	var basis := _laces_to_fingers(Basis(side.normalized(), nose.cross(side).normalized(), nose), hand, palm,
			tuning.carry_seat_lace_roll_deg)
	var n := basis.inverse() * palm
	var r := tuning.ball_radius_m
	var h := tuning.ball_half_length_m
	var support := Vector3(n.x * r, n.y * r, n.z * h).length()
	return Transform3D(basis, hand.origin + hand.basis.y * tuning.carry_grip_m
			+ palm * (support + tuning.carry_palm_skin_m))


## Rolls a ball basis (laces on +Y) about its nose so the laces face a direction
## fixed in the hand: roll_deg round from the palm toward the fingers,
## where the finger pads wrap. Built from the hand alone, so it turns with the hand
## and never flips side.
func _laces_to_fingers(basis: Basis, hand: Transform3D, palm: Vector3, roll_deg: float) -> Basis:
	var nose := basis.z.normalized()
	var r := deg_to_rad(roll_deg)
	var want := -palm * cos(r) + hand.basis.y.normalized() * sin(r)
	var laces := want - nose * want.dot(nose)
	# Where that direction runs along the nose it no longer says which way the
	# laces face, so they ease back to the basis's own roll instead of spinning.
	var own := basis.y - nose * basis.y.dot(nose)
	var s := smoothstep(0.25, 0.6, laces.length())
	laces = laces.normalized() * s + own.normalized() * (1.0 - s) if laces.length_squared() > 0.000001 else own
	if laces.length_squared() < 0.0001:
		return basis
	laces = laces.normalized()
	return Basis(laces.cross(nose), laces, nose).orthonormalized()


## The held ball in `skeleton`'s own space, worked out from the hand as it is posed
## now, or null when this skeleton does not hold it. PlayerVisual wraps the fingers
## round it, before this frame's _process draws the ball in the same place.
func grip_transform(skeleton: Skeleton3D) -> Variant:
	if state != State.HELD or skeleton == null or skeleton != _carry_skeleton or _grip < 0 or is_snap_drawn() \
			or not is_instance_valid(_carry_body):
		return null
	var root := skeleton.get_global_transform_interpolated()
	var hand := (root * skeleton.get_bone_global_pose(_carry_bone)).orthonormalized()
	var held := _held_in_hand(root, hand, _ready_basis(true))
	var local: Transform3D = hand.affine_inverse() * (held[1] as Transform3D)
	if held[0] != _grip:
		local = _grip_last
	elif _grip_blend_left_s > 0.0 and tuning.carry_grip_blend_s > 0.0:
		local = _grip_from.interpolate_with(local, smoothstep(0.0, 1.0,
				1.0 - _grip_blend_left_s / tuning.carry_grip_blend_s))
	return root.affine_inverse() * (hand * local)


## Puts the held ball's model at a world transform. On the per-frame redraw the
## model is placed against this node as it is drawn between physics ticks: the
## renderer draws a child from its parent's interpolated transform, so placing it
## against the tick's own transform would leave the ball a tick behind the hand.
func _place_held_mesh(world: Transform3D, smooth: bool) -> void:
	if smooth and is_inside_tree():
		_mesh.transform = get_global_transform_interpolated().affine_inverse() * world
	else:
		_mesh.global_transform = world


func _start_flight(from: Vector3, velocity: Vector3, gravity: float, flight_time: float,
		target: BallCatcher = null, air_drag: float = 0.0) -> void:
	_reset_visual_spin()
	_from = from
	_velocity = velocity
	_gravity = gravity
	_flight_time = flight_time
	_flight_air_drag = air_drag
	_flight_target = target
	_style_flight = false
	_bank_active = false
	_bank_bounced = false
	_settled_arrival_velocity = Vector3.ZERO
	_has_settled_arrival_velocity = false
	_tipped = false
	_touched.clear()
	_t = 0.0
	holder = null
	global_position = from
	_orient_along_flight()


## Spiral spin (#216): turns the ball model about its long axis while a thrown
## pass is in flight. Cosmetic only: it rotates the Mesh child, never the ball
## node or the Loose body, so the flight path, the landing point and every
## catch roll are the same as with the spin off. Laterals (#31) do not spin.
func _apply_spin(delta: float) -> void:
	if state != State.IN_FLIGHT or tuning == null or _mesh == null:
		return
	var rate := tuning.spiral_spin_rad_per_s
	if rate > 0.0:
		_mesh.rotate_z(rate * delta)


## Clears both the spiral and the cosmetic hand offset before the model is
## placed for its next state.
func _reset_visual_spin() -> void:
	if _mesh != null and is_instance_valid(_mesh):
		_mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		_mesh.transform = Transform3D.IDENTITY
		if _mesh.is_inside_tree():
			_mesh.reset_physics_interpolation()


## Turns the Loose rigid body on (taking over from here with this velocity) or
## off (frozen, out of every collision).
func _set_loose(on: bool, velocity := Vector3.ZERO) -> void:
	_nudge_touching.clear()
	_dead_tumble = false
	flight_kind = &""
	if _loose_body == null:
		return
	if on:
		global_position = _clamp_inside_arena(global_position)
		var mat := PhysicsMaterial.new()
		mat.bounce = lateral_tuning.loose_bounce
		mat.friction = lateral_tuning.loose_friction
		_loose_body.physics_material_override = mat
		_loose_body.mass = lateral_tuning.loose_mass_kg
		_loose_body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		_loose_body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		_loose_body.linear_damp = lateral_tuning.loose_linear_damp
		_loose_body.angular_damp = lateral_tuning.loose_angular_damp
		_loose_body.contact_monitor = true
		_loose_body.max_contacts_reported = 4
		_loose_prev_vy = velocity.y
		_loose_body.global_transform = global_transform
		_loose_body.collision_layer = 1 << (Field.LAYER_BALL - 1)
		_loose_body.freeze = false
		_loose_body.sleeping = false
		_loose_body.linear_velocity = velocity
		_loose_body.angular_velocity = Vector3.ZERO
	else:
		_loose_body.freeze = true
		_loose_body.collision_layer = 0
		_loose_body.linear_velocity = Vector3.ZERO
		_loose_body.angular_velocity = Vector3.ZERO


## After each physics step: a ball that hit the ground slower than the bounce
## gate does not rebound, and a grounded ball slower than the rest cutoff is
## stopped and put to sleep so it stays still (#547). Numbers: LateralTuning.
## Above the gate, an oblong football bounce adds a seeded lateral/upward kick (#494).
func _settle_loose_body(delta: float) -> void:
	var body := _loose_body
	var v := body.linear_velocity
	if _loose_prev_vy < 0.0 and v.y > 0.0:
		var impact_vy := -_loose_prev_vy
		if impact_vy < lateral_tuning.loose_bounce_gate_mps:
			v.y = 0.0
			body.linear_velocity = v
		elif lateral_tuning.oblong_bounce_kick_mps > 0.0:
			var kick := oblong_bounce_kick(impact_vy, lateral_tuning.oblong_bounce_kick_mps, rng)
			v.x += kick.x
			v.z += kick.z
			v.y = minf(v.y + kick.y, impact_vy * minf(lateral_tuning.loose_bounce + 0.04, 0.82))
			body.linear_velocity = v
	_loose_prev_vy = v.y
	if body.get_contact_count() > 0:
		if lateral_tuning.loose_friction > 0.0 and delta > 0.0:
			var roll_damp := exp(-lateral_tuning.loose_friction * 4.0 * delta)
			v.x *= roll_damp
			v.z *= roll_damp
			body.linear_velocity = v
			body.angular_velocity *= roll_damp
		if v.length() < lateral_tuning.loose_rest_speed_mps:
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			_loose_prev_vy = 0.0
			body.sleeping = true


func _clamp_inside_arena(pos: Vector3, inset_m: float = LOOSE_SPAWN_WALL_INSET_M) -> Vector3:
	if arena == null:
		return pos
	var max_x := maxf(arena.total_width_m() * 0.5 - inset_m, 0.0)
	var max_z := maxf(arena.total_length_m() * 0.5 - inset_m, 0.0)
	return Vector3(clampf(pos.x, -max_x, max_x), maxf(pos.y, 0.15), clampf(pos.z, -max_z, max_z))


func _is_out_of_arena(pos: Vector3) -> bool:
	if pos.y < LOOSE_VOID_Y_M:
		return true
	if arena == null:
		return false
	return absf(pos.x) > arena.total_width_m() * 0.5 + LOOSE_OUT_MARGIN_M \
			or absf(pos.z) > arena.total_length_m() * 0.5 + LOOSE_OUT_MARGIN_M


## Seeded oblong-football bounce kick on a turf impact faster than loose_bounce_gate_mps (#494).
static func oblong_bounce_kick(impact_speed_mps: float, max_kick_mps: float,
		random: RandomNumberGenerator) -> Vector3:
	if max_kick_mps <= 0.0 or impact_speed_mps <= 0.0 or random == null:
		return Vector3.ZERO
	var scale := clampf(impact_speed_mps / 6.0, 0.0, 1.0)
	var angle := random.randf_range(0.0, TAU)
	var flat := max_kick_mps * scale * random.randf_range(0.35, 1.0)
	var up := max_kick_mps * scale * random.randf_range(0.15, 0.45)
	return Vector3(cos(angle) * flat, up, sin(angle) * flat)


func _catchers() -> Array:
	return get_tree().get_nodes_in_group(BallCatcher.GROUP) if is_inside_tree() else []


## The BallCatcher for a holder: the holder itself, or its child component.
static func _catcher_of(node: Variant) -> BallCatcher:
	if typeof(node) != TYPE_OBJECT or not is_instance_valid(node) or not (node is Node):
		return null
	if node is BallCatcher:
		return node
	for child in node.get_children():
		if child is BallCatcher:
			return child
	return null


func _held_seconds() -> float:
	return _press_held_s


func _bus() -> EventsBus:
	return events if events != null else Events
