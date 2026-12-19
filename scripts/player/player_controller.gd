# A football player's body: a kinematic CharacterBody3D moved by our own code
# (docs/gdd/04: players are kinematic), with speed, acceleration and turbo from
# a MovementTuning resource (issue #17). Scene: scenes/match/player_capsule.tscn.
#
# A human-controlled player reads the gameplay input actions that
# InputService registers (move_left/right/up/down, turbo). action_prefix is
# for local couch co-op: slot 0 uses the plain names; a later player slot can
# use per-slot actions such as "p2_move_left" (InputService.slot_prefix(), decision 0013). An
# AI-controlled player sets move_command and turbo_command instead.
#
# Without input_camera, "up" runs downfield (+Z) and "right" runs toward -X,
# the home team's right sideline (field axes, scenes/match/field.gd). With a
# camera, input is camera-relative.
#
# The turbo bar refills when the match goes back to PLAY_CALL (between plays)
# and slowly while walking. Fatigue is not here yet.
#
# Wall moves (issue #29, docs/gdd/05): sprint at a wall at under 45 degrees and
# press Jump for a short wall run; press Jump again during it to wall jump.
# Turbo + Jump (#259) near a wall (wall_assist_reach_m, any angle) takes a couple
# of quick wall steps and springs off by itself. Jump in the air (a standing
# jump) near a wall kicks off it too. Chain-link fences bounce the player instead. The math is in WallMoves; this
# node finds walls with raycasts on the wall layers and reads the surface with
# Field.surface_of() / Field.allows_wall_moves(). Jump away from a wall does
# nothing yet (no standing jump or hurdle).
#
# Carrier moves (issue #118, docs/gdd/05): while this body holds the ball
# (ball.holder, the Ball set on `ball`), juke_left / juke_right, spin and dive
# act once per press. The math is in CarrierMoves, values in
# data/players/carrier_move_tuning.tres. Tackle reads `carrier_moves` to let a
# juke or spin beat a tackle attempt and to free a pinned carrier. A dive ends
# the play when the carrier lands. Spin and dive share buttons with the pass
# buttons, so they do nothing while the human can still throw. An AI player
# sets juke_command, spin_command, dive_command.
#
# Stiff arm, hurdle, truck and standing jump (issue #119): stiff_arm shoves a
# tackler beside the carrier; with turbo held it is a truck that runs through
# a smaller defender. Jump on the turf, with no wall run or wall catch to
# start, is a standing jump (WallMoves.start_jump); while carrying the ball it
# is a hurdle that leaps a low or diving defender. The stiff arm button is
# pass_4 (Y / 4 and F), so like spin and dive it does nothing while the human
# can still throw; neither does a standing jump. An AI player sets
# stiff_arm_command.
#
# Wall catch (issue #32, docs/gdd/05): with a pass in the air (incoming_ball)
# and a runnable wall within wall_catch_range_m, the player
# plants and leaps, and its BallCatcher child reaches wall_catch_reach_bonus_m
# higher until it lands. A human triggers it with Jump on an own-team pass.
# A CPU receiver or defender auto-plants when a pass comes within reach, or when
# a script sets wall_catch_command. In a live match IncomingPassWiring
# (scripts/ai, #83) sets incoming_ball when a pass is thrown and clears it.
#
# Wall throw (issue #172, docs/gdd/05): this body only reports the state —
# is_wall_jump_airborne() is true from a wall jump until the body lands — and
# the Ball turns a receiver button press while it holds into a wall throw.
class_name PlayerController
extends CharacterBody3D

## The turbo bar changed (fraction 0.0 to 1.0). For the HUD's turbo meter.
signal turbo_changed(fraction: float)
## A wall run started on the wall with this normal (pointing at the player).
## A defender leapt at a pass in the air (swat or pick, issue #120).
signal swatted
signal wall_run_started(wall_normal: Vector3)
## Jump was pressed on the turf but no wall run started; reason is a
## WallMoves.Check (NOT_A_WALL when no wall was in reach). For HUD hints.
signal wall_run_refused(reason: int)
## A wall run ended without a wall jump (time up, or the wall ran out).
signal wall_run_ended
## Kicked off a wall during a wall run.
signal wall_jumped
## Planted against the wall with this normal and leapt for a wall catch.
signal wall_catch_started(wall_normal: Vector3)
## Landed after a wall catch leap (caught or not).
signal wall_catch_landed
## This body's wall run or wall jump touched a wall hotspot (issue #516): the
## contact point landed inside a hotspot span on a wall that allows wall moves.
## Fires when the contact enters a span, not every frame spent inside one; the
## match pays the award once per play.
signal hotspot_hit(body: Node3D)
## A juke started to this side (-1 left, +1 right).
signal juked(side: int)
## A spin started.
signal spun
## A juke or spin beat a tackler: the burst and turbo refund started (#460).
signal ankle_broken
## A dive started.
signal dove
## The carrier landed from a dive; the play is over.
signal dive_landed
## A stiff arm started.
signal stiff_armed
## A truck started (stiff arm with turbo held).
signal trucked
## Jumped off the turf (no wall move).
signal jumped
## A jump while carrying the ball started a hurdle.
signal hurdled
## An open-field taunt started (#270).
signal taunted
## An open-field taunt finished its full duration without being cancelled (#270).
signal taunt_completed
## A carrier move resolved (#636): the (kind, variant, result) record the match's
## style scorer reads, relayed from CarrierMoves so match nodes bind to the body.
signal move_recorded(record: CarrierMoveRecord)
## A style move beat a tackler (decision 0022): the bigger burst started.
signal style_beat(kind: int)
## A touchdown celebration starts on this body (issue #394). kind is the match's
## pick (FlairPose.Celebration) or -1 to let the visual choose.
signal celebrated(kind: int)
## A carrier move button was pressed but the move did not start; reason is a
## CarrierMoves.Check, or NOT_CARRYING (-1).
signal carrier_move_refused(reason: int)
## Bounced off a chain-link fence, hitting it at this speed in m/s (for the
## rattle sound and camera shake later).
signal fence_bounced(impact_mps: float)
## Hit a wall or fence at this speed in m/s into it (#551, for the reaction pose).
## wall_normal points away from the wall; is_fence is true for a chain-link bounce.
## Fires once per contact, not every frame spent pressed against the wall.
signal wall_impact(impact_mps: float, wall_normal: Vector3, is_fence: bool)
## Active tackle lunge ended without a down or fumble (whiff timeout or
## non-down/non-fumble contact).
signal tackle_lunge_missed(attempt: int, tackle_node: Tackle, defense_tuning: DefenseAITuning)

const EventsBus := preload("res://scripts/autoload/events.gd")
## A QB whose run is less upfield than this (dot with upfield, a little under 0 so a
## pure sideways run is not read as backwards) is dropping back. Geometry tolerance,
## not tuning.
const POCKET_BACKWARD_DOT := -0.01
## Degrees a QB facing his run must come inside the pocket back window's edge
## before he squares up again (#704), so the edge does not flicker.
const POCKET_WINDOW_SLACK_DEG := 5.0
const DEFAULT_TUNING := preload("res://data/players/movement_tuning.tres")
const DEFAULT_RATING_MAPPING := preload("res://data/players/rating_mapping.tres")
const DEFAULT_WALL_TUNING := preload("res://data/players/wall_move_tuning.tres")
const DEFAULT_DEFENSE_TUNING := preload("res://data/players/defense_move_tuning.tres")
const DEFAULT_CARRIER_TUNING := preload("res://data/players/carrier_move_tuning.tres")
const DEFAULT_CATCH_STRIDE_TUNING := preload("res://data/players/catch_stride_tuning.tres")
const DEFAULT_MODE_TUNING := preload("res://data/players/movement_mode_tuning.tres")
const DEFAULT_CUT_TABLE := preload("res://data/players/cut_table_tuning.tres")
const DEFAULT_MOMENTUM_TUNING := preload("res://data/players/momentum_carry_tuning.tres")
## carrier_move_refused reason: this body does not hold the ball.
const NOT_CARRYING := -1
## A wall seen during a wall run counts as the same wall when its normal is at
## least this close (dot product) to the one the run started on. Geometry
## tolerance, not tuning.
const SAME_WALL_DOT := 0.95
## Extra ray length while wall running, so rounding never drops a wall the
## player is still beside. Geometry tolerance, not tuning.
const WALL_RAY_MARGIN_M := 0.1
## A human in a block who runs further than this from his partner (dot of run and
## partner directions) faces his run again.
const LOCK_PULL_AWAY_DOT := -0.3
## Below this speed in m/s the player keeps its facing instead of turning.
const FACING_MIN_MPS := 0.5

@export var tuning: MovementTuning = DEFAULT_TUNING
## Who this body is (issue #168). Null keeps the default tuning and catching.
@export var player_data: PlayerData = null
@export var rating_mapping: RatingMapping = DEFAULT_RATING_MAPPING
@export var wall_tuning: WallMoveTuning = DEFAULT_WALL_TUNING
@export var carrier_tuning: CarrierMoveTuning = DEFAULT_CARRIER_TUNING
@export var catch_stride_tuning: CatchStrideTuning = DEFAULT_CATCH_STRIDE_TUNING
@export var defense_tuning: DefenseMoveTuning = DEFAULT_DEFENSE_TUNING
## Role speed caps, direction cones and the capped turn rate (#607). Null turns it off.
@export var mode_tuning: MovementModeTuning = DEFAULT_MODE_TUNING
## Angle-banded cuts (#608). Null keeps the single Plant/Cut.
@export var cut_table: CutTableTuning = DEFAULT_CUT_TABLE
## Momentum that carries through a cut and fades out (#608). Null turns it off.
@export var momentum_tuning: MomentumCarryTuning = DEFAULT_MOMENTUM_TUNING
## True: read the input actions. False: follow move_command/turbo_command (AI).
@export var human_controlled := true
## Put in front of every action name (couch co-op, see the header).
@export var action_prefix := ""
## When set, input directions turn with this camera's view.
@export var input_camera: Camera3D

## AI or script steering: wanted run direction on the field plane, length 0 to 1.
var move_command := Vector3.ZERO
var _carry_dir := Vector3.ZERO
var _carry_share := 0.0
var _carry_left_s := 0.0
var _carry_total_s := 1.0
var _recover_left_s := 0.0
var _yac_boost_left_s := 0.0
## This frame's YAC burst on top of the stepped speed, kept out of movement's own state.
var _yac_extra := Vector3.ZERO
var _knockout_window_left_s := 0.0
## AI or script turbo button.
var turbo_command := false
## AI or script Jump button (held). Like the real button, a press acts once.
var jump_command := false
## AI or script: plant and leap for a wall catch now (held; a press acts once).
## AI players also leap by themselves, see the header.
var wall_catch_command := false
## Optional override for drills/tests: marks this body as pursuing a carrier.
var is_pursuing := false
## The ball, while a pass may be coming: wall catches only happen while it is
## in flight for this player's team. Set by the match; null means none.
var incoming_ball: Ball = null
## AI or script juke: -1 left, +1 right, 0 none (held; a press acts once).
var juke_command := 0
## AI or script spin button (held; a press acts once).
var spin_command := false
## AI or script dive button (held; a press acts once).
var dive_command := false
## AI or script swat button (held; a press acts once). See try_swat().
var swat_command := false
## The swat leap is on: the hands reach higher until the body lands.
var _swatting := false
var _swat_was_held := false
## AI or script stiff arm button (held; a press acts once). With turbo_command
## it is a truck.
var stiff_arm_command := false
## AI or script style modifier (held, LT / Ctrl): upgrades carrier moves to
## style moves (#270).
var style_command := false
## AI or script taunt button (held; a press acts once, #270).
var taunt_command := false
## The ball, so the body knows when it is the carrier. Set by the match (the
## human body is set by HumanControl.apply()). Null: no carrier moves.
var ball: Ball = null
## True when this player is the play's QB (set by AIOffenseDriver.prepare()).
var is_qb := false
## The QB's dropback (issue #439), set each tick by AIOffenseDriver: its step count
## (0 when he has none), how far along it is (0 to 1) and whether he is set in the
## pocket. PlayerVisual poses the footwork and stance from these.
var drop_steps := 0
var drop_progress := 1.0
var pocket_set := false
## The pocket QB has turned to face his scramble (#654); kept until his run points
## clearly back again, he slows to a stop or leaves the pocket.
var _pocket_scrambling := false
## Seconds a pocket QB who just threw keeps his pocket pace (#704).
var _pocket_pace_left_s := 0.0
## Seconds of the throw plant's pace left after the release (#704).
var _throw_plant_left_s := 0.0
## Seconds a scrambling pocket QB has been standing still (#704).
var _pocket_still_s := 0.0
## While true a human body follows move_command (the QB's auto drop) until the stick
## is pushed past AUTO_MOVE_STICK_DEADZONE, which latches auto_move_cancelled.
var auto_move := false
var auto_move_cancelled := false
const AUTO_MOVE_STICK_DEADZONE := 0.3
## True while this player's team has Yeet Mode active (set by MatchYeetMeter, #450).
var yeet_active := false
## The body this one is locked up with (set by Blocking while a block runs). He
## turns to face that body instead of his run. Null: not in a block.
var lock_partner: Node3D = null
## Set by PressJam while this body is in a press jam at the line: &"defender" or
## &"receiver". PlayerVisual plays the press clips off it. &"": not in a jam.
var press_jam_role: StringName = &""
## The match's Tackle node, so PlayerVisual can animate tackles, strips and hit
## reactions (#288). Null outside a match.
var tackle: Tackle = null
## Shared by the human roster in a match. Standalone bodies and AI use their
## usual immediate inputs.
var gameplay_input: GameplayInputBuffer = null
## False lets the moves work without a ball (demos, tests).
var carrier_moves_need_ball := true
## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null

var movement: PlayerMovement
## Display number for bodies that have no roster data (Exhibition and drills).
var jersey_slot_number := -1
## Index of the player currently represented by this body in a match roster.
var roster_index := -1
## The tuning before this body's ratings were applied (set_player_data()).
var _base_tuning: MovementTuning = null
var _base_catching: int
var wall_moves: WallMoves
var carrier_moves: CarrierMoves
## What the last Jump press near a wall found (WallMoves.Check), for debugging
## and tests. NOT_A_WALL when no wall was in reach.
var last_wall_check := WallMoves.Check.NOT_A_WALL
var _warned_missing_actions := false
var _jump_was_held := false
var _base_facing_yaw := 0.0
## Issue #438: Jump shares Space / A with switch_defender, so the press that hands
## this body the stick must not also jump it. Set when the body becomes human
## controlled with Jump already down; cleared once Jump is let go.
var _was_human_controlled := true
var _jump_locked := false
var _wall_catch_was_held := false
## Touching a wall after the last move (#551), so wall_impact fires once per contact.
var _in_wall_contact := false
## True while the current wall contact is inside a hotspot span (issue #516):
## hotspot_hit fires on the transition in, so a run along the span signals once.
var _hotspot_inside := false
var _juke_was_held := 0
var _spin_was_held := false
var _dive_was_held := false
var _stiff_arm_was_held := false
var _taunt_was_held := false
var _style_hold_s := 0.0
## Turbo + Style held on the run: a signature style run (issue #394).
var _style_run := false
## Seconds the style flare (afterimages) keeps going after a style move (decision 0022).
var _style_flare_left_s := 0.0
var _taunt_fired_this_hold := false
var _live := false
## True from a wall jump until landing (#172): the Ball asks for this so a
## receiver button press while the QB hangs in the air is a wall throw. A wall
## run that lost its wall and a standing jump do not count.
var _wall_jump_airborne := false
## Turbo + Jump started the wall run (#259): it springs off after
## wall_assist_steps_s without a second press.
var _assisted_wall_run := false
## A wall run that springs off toward an incoming pass (wall catch on the run).
var _wall_catch_run := false
## Seconds left to the point of the pass the leap is steering for; 0 when not steering.
var _wall_catch_steer_s := 0.0
## Height of the turf the wall catch run started from: where the reach is measured.
var _wall_catch_plant_y := 0.0
## Speed toward the wall that closes the gap during an assisted wall run's steps.
var _wall_pull_mps := 0.0
## Seconds since the last wall jump (issue #277's i-frames); INF before the first.
var _since_wall_jump_s := INF
## The delta of the physics_step() now running, for _slide().
var _step_delta := 0.0
var _body_radius := 0.0
var _catcher: BallCatcher = null
var _lunge_tuning: TackleTuning = null
## 3-phase active tackle lunge (issue #571): wind-up, locked lunge, whiff recovery.
enum LungePhase { NONE, WINDUP, ACTIVE, RECOVER }
var lunge_phase := LungePhase.NONE
var _lunge_time_left_s := 0.0
var _lunge_dir := Vector3.ZERO
var _lunge_carrier: Node3D = null
var _lunge_tackle: Tackle = null
var _lunge_defense_tuning: DefenseAITuning = null
var _lunge_attempt := 0
var _lunge_nearby_defenders := 0
var _lunge_resolved := false
var _lunge_connected_down := false
var _lunge_miss_notified := false
var _chest_height := 0.0
var _tackle_sliding := false
var _tackle_slide_decel_mps2 := 0.0
var _tackle_anchor_carrier: Node3D = null
var _tackle_anchor_offset := Vector3.ZERO
var _tackle_anchor_lerp_s := 0.0
var _tackle_anchor_elapsed_s := 0.0


## Swaps who this body is mid-match (difficulty rating bonus and comeback
## assist, issue #179): ratings feed speed, acceleration and catching again,
## starting from the movement tuning the body was built with.
## Stands the body wider or slimmer by the player's weight (#793), sizes it by his height and
## tints his hair (#888) and skin (#889), and gives him his head, hair style and headwear (#891).
func _apply_build() -> void:
	var visual := get_node_or_null("Visual")  # untyped: PlayerVisual and this class name each other
	if visual != null and visual.has_method("set_build"):
		visual.call("set_build", rating_mapping.build_width_for(player_data) if rating_mapping != null else 1.0,
				PlayerLook.scale_for(player_data) if player_data != null else 1.0)
	if visual != null and player_data != null:
		PlayerLook.apply_body_shape(visual, player_data)
		PlayerLook.apply_hair(visual, player_data)
		PlayerLook.apply_face(visual, player_data)
		PlayerLook.apply_head(visual, player_data)


func set_player_data(data: PlayerData) -> void:
	player_data = data
	Gear.set_jersey_number(self, jersey_number())
	if not is_node_ready():
		return
	_apply_build()
	var base := _base_tuning if _base_tuning != null else tuning
	tuning = rating_mapping.movement_tuning_for(base, data) if data != null and rating_mapping != null else base
	if movement != null:
		movement.tuning = tuning
	var catcher := get_catcher()
	if catcher != null and rating_mapping != null:
		if data == null:
			catcher.catching = _base_catching
		else:
			rating_mapping.apply_to_catcher(catcher, data)


func jersey_number() -> int:
	return player_data.jersey if player_data != null else jersey_slot_number


func _ready() -> void:
	_base_tuning = tuning
	var catcher := get_catcher()
	if catcher != null:
		_base_catching = catcher.catching
	if player_data != null and rating_mapping != null:
		tuning = rating_mapping.movement_tuning_for(tuning, player_data)
		rating_mapping.apply_to_catcher(get_catcher(), player_data)
	_apply_build()
	var errors := tuning.validate() if tuning != null else PackedStringArray(["no tuning"])
	for e in errors:
		push_error("PlayerController: invalid movement tuning: %s" % e)
	movement = PlayerMovement.new(tuning)
	_wire_movement_modes()
	if wall_tuning == null:
		push_error("PlayerController: no wall move tuning")
	else:
		for e in wall_tuning.validate():
			push_error("PlayerController: invalid wall move tuning: %s" % e)
	wall_moves = WallMoves.new(wall_tuning, tuning.gravity_mps2 if tuning != null else 0.0)
	if carrier_tuning == null:
		push_error("PlayerController: no carrier move tuning")
	else:
		for e in carrier_tuning.validate():
			push_error("PlayerController: invalid carrier move tuning: %s" % e)
	carrier_moves = CarrierMoves.new(carrier_tuning)
	carrier_moves.move_resolved.connect(_on_carrier_move_resolved)
	_read_body_size()
	_base_facing_yaw = rotation.y
	_bus().match_phase_changed.connect(_on_match_phase_changed)


## Hands the opt-in movement tunings (#607, #608) to PlayerMovement, after
## checking them like the other tunings. A null tuning leaves that part off.
func _wire_movement_modes() -> void:
	if mode_tuning != null:
		for e in mode_tuning.validate():
			push_error("PlayerController: invalid movement mode tuning: %s" % e)
		movement.mode_tuning = mode_tuning
		movement.mode = MovementModeTuning.Mode.LIMITED_TURN
	if cut_table != null:
		for e in cut_table.validate():
			push_error("PlayerController: invalid cut table: %s" % e)
		movement.cut_table = cut_table
	if momentum_tuning != null:
		for e in momentum_tuning.validate():
			push_error("PlayerController: invalid momentum carry tuning: %s" % e)
		movement.momentum_carry = MomentumCarry.new(momentum_tuning)


## Each step, tells PlayerMovement which way the body faces (the model looks
## along +Z), whether he carries the ball and how agile he is.
func _update_movement_modes() -> void:
	if movement == null or mode_tuning == null:
		return
	var face := Vector3(global_basis.z.x, 0.0, global_basis.z.z)
	movement.facing_dir = face.normalized() if face.length_squared() > 0.0001 else Vector3.ZERO
	movement.role_speed_cap = mode_tuning.speed_cap_for_role(is_carrier(), is_defending_carrier())
	movement.agility_share = RatingMapping.rating_share(player_data.agility) if player_data != null else 0.5


## True while this body is chasing a live ball carrier in the open (or marked pursuing):
## the ball is held by the other team and no forward pass can still be thrown.
func is_defending_carrier() -> bool:
	if is_pursuing:
		return true
	if ball == null or not is_instance_valid(ball) or ball.state != Ball.State.HELD:
		return false
	var holding := ball.holding_team()
	if holding < 0:
		return false
	# While the passer can still throw (or is winding up) the defense is rushing
	# and covering, not chasing a runner: coverage keeps the normal role cap.
	if ball.can_throw() or ball.is_winding_up():
		return false
	var catcher := get_catcher()
	return catcher != null and catcher.team != holding


func _exit_tree() -> void:
	if _bus().match_phase_changed.is_connected(_on_match_phase_changed):
		_bus().match_phase_changed.disconnect(_on_match_phase_changed)


func _physics_process(delta: float) -> void:
	physics_step(delta)


## One movement step, in a fixed order (#621). Public so tests and the manual
## match step can call it; the engine callback is just this call.
##   1. plan: read input or the AI command, buffered presses, wall moves, the
##      tackle lunge (its contact resolves here, before the body moves)
##   2. move: exactly one move_and_slide(), then the fence bounce
##   3. land: wall landings, swat end, velocity sync, dive and taunt events
##   4. face: facing and spin, then the turbo signal
## A tackle slide skips 1, 3 and 4 and does its own single move.
func physics_step(delta: float) -> void:
	_step_delta = delta
	_since_wall_jump_s += delta
	_update_movement_modes()
	_yac_boost_left_s = maxf(_yac_boost_left_s - delta, 0.0)
	_yac_extra = Vector3.ZERO
	_knockout_window_left_s = maxf(_knockout_window_left_s - delta, 0.0)
	_style_flare_left_s = maxf(_style_flare_left_s - delta, 0.0)
	if _tackle_sliding:
		_step_tackle_slide(delta)
		return
	var before := movement.turbo
	var held := _phase_plan(delta)
	_phase_move()
	_phase_land()
	_phase_face(delta, held)
	if movement.turbo != before:
		turbo_changed.emit(movement.turbo)


## Phase 1 of physics_step: decides this tick's velocity (and any action started
## this tick) without moving the body. Returns whether turbo was held.
func _phase_plan(delta: float) -> bool:
	var stick := read_move_input() if human_controlled else move_command
	if human_controlled and auto_move:
		# A human QB's auto drop (#439): any real stick push takes over for the play.
		if stick.length() > AUTO_MOVE_STICK_DEADZONE:
			auto_move = false
			auto_move_cancelled = true
		else:
			stick = move_command
	var dir := _with_catch_momentum(stick, delta)
	var held := read_turbo_input() if human_controlled else turbo_command
	var buffered := human_controlled and _live and gameplay_input != null
	var jump_held := read_jump_input() if human_controlled else jump_command
	var jump_pressed := gameplay_input.pressed(&"jump") if buffered else jump_held and not _jump_was_held
	_jump_was_held = jump_held
	if human_controlled and not _was_human_controlled and jump_held:
		_jump_locked = true
	elif not jump_held:
		_jump_locked = false
	_was_human_controlled = human_controlled
	# A live play's buffered press is dropped by Match when the switch happens, so
	# the lock covers the pre-snap defender cycle, which reads the raw button.
	if _jump_locked and not buffered:
		jump_pressed = false
	var swat_held := read_swat_input() if human_controlled else swat_command
	var swat_pressed := gameplay_input.action == &"swat" if buffered else swat_held and not _swat_was_held
	_swat_was_held = swat_held
	var catch_pressed := wall_catch_command and not _wall_catch_was_held
	_wall_catch_was_held = wall_catch_command
	match wall_moves.state:
		WallMoves.State.WALL_RUN:
			_wall_run_step(jump_pressed, delta)
			if buffered and jump_pressed and gameplay_input.action == &"jump":
				gameplay_input.clear()
			_tick_carrier_moves(delta)
		WallMoves.State.AIRBORNE, WallMoves.State.WALL_CATCH:
			var kicked := jump_pressed and wall_moves.state == WallMoves.State.AIRBORNE \
					and _try_air_wall_jump(held)
			if kicked:
				if buffered and gameplay_input.action == &"jump":
					gameplay_input.clear()
			else:
				velocity = wall_moves.air_step(velocity, delta)
				_steer_wall_catch(delta)
			_tick_carrier_moves(delta)
		_:
			var style_held := read_style_input() if human_controlled else style_command
			if lunge_phase != LungePhase.NONE:
				velocity = _step_tackle_lunge(dir, held, delta)
			else:
				_pocket_pace_left_s = maxf(_pocket_pace_left_s - delta, 0.0)
				dir = _throw_plant_dir(_pocket_shuffle_dir(dir, held), delta)
				var stepped := movement.step(dir, held, delta)
				# The YAC burst rides on top: movement keeps its unboosted speed, so the
				# 1.15x does not compound frame after frame.
				_yac_extra = stepped * (yac_speed_scale() - 1.0)
				var flat := _carrier_step(stepped + _yac_extra, delta, held, style_held)
				var fall := velocity.y
				if is_on_floor():
					fall = 0.0
				else:
					fall -= tuning.gravity_mps2 * delta
				velocity = Vector3(flat.x, fall, flat.z)
				var leapt := false
				if catch_pressed or (jump_pressed and pass_incoming()) \
						or (not human_controlled and ai_wants_wall_catch()):
					leapt = try_wall_catch()
				if swat_pressed and not leapt:
					if try_swat() and buffered:
						gameplay_input.clear()
				elif leapt or (jump_pressed and _try_wall_run(delta, held)):
					if buffered and jump_pressed and gameplay_input.action == &"jump":
						gameplay_input.clear()
				elif buffered:
					if gameplay_input.action == &"jump" and carrier_moves.check_hurdle() == CarrierMoves.Check.OK \
							and _try_standing_jump(gameplay_input.style):
						gameplay_input.clear()
				elif jump_pressed:
					_try_standing_jump(style_held)
	return held


## Phase 2 of physics_step: the one body move of the tick.
func _phase_move() -> void:
	var pushed := velocity
	_slide()
	_bounce_off_fences(pushed)


## move_and_slide() for a step of _step_delta seconds. Inside a physics frame
## that is the engine's own step. Outside one (tests and the manual match or
## tutorial step call physics_step() by hand), Godot moves the body by the last
## idle frame's delta instead, which follows the wall clock, so the same test
## moved a different distance on every run. There the velocity is scaled to
## the step we were asked for and scaled back after the slide.
func _slide() -> void:
	if Engine.is_in_physics_frame():
		move_and_slide()
		return
	var engine_delta := get_process_delta_time()
	if engine_delta <= 0.0 or _step_delta <= 0.0:
		move_and_slide()
		return
	var scale := _step_delta / engine_delta
	velocity *= scale
	move_and_slide()
	velocity /= scale


## Phase 3 of physics_step: reads the body's result of the move (landing) and
## syncs the speed model to it.
func _phase_land() -> void:
	if wall_moves.state in [WallMoves.State.AIRBORNE, WallMoves.State.WALL_CATCH] \
			and is_on_floor() and velocity.y <= 0.0:
		if wall_moves.state == WallMoves.State.WALL_CATCH:
			_land_wall_catch()
		else:
			wall_moves.land()
	if wall_moves.state != WallMoves.State.AIRBORNE:
		_wall_jump_airborne = false
	if _swatting and wall_moves.state == WallMoves.State.NONE:
		_swatting = false
		var leaper := get_catcher()
		if leaper != null:
			leaper.end_leap()
	if wall_moves.state == WallMoves.State.NONE and lunge_phase != LungePhase.ACTIVE:
		movement.sync_velocity(velocity - carrier_moves.last_extra - _yac_extra)
	if carrier_moves.consume_dive_landing():
		dive_landed.emit()
		if _live and is_carrier():
			_bus().match_play_ended.emit()
	if carrier_moves.consume_taunt_completed():
		taunt_completed.emit()


## Phase 4 of physics_step: turns the body toward its motion or the pocket.
func _phase_face(delta: float, held: bool) -> void:
	var flat_now := Vector3(velocity.x, 0.0, velocity.z)
	if lunge_phase == LungePhase.WINDUP or lunge_phase == LungePhase.ACTIVE:
		flat_now = _lunge_dir * (_lunge_tuning.lunge_speed_mps if _lunge_tuning != null else 1.0)
	elif wall_moves.state == WallMoves.State.NONE:
		# A juke slides sideways: keep facing the run instead of turning (#391).
		flat_now -= carrier_moves.last_extra
	var pocket_locked := is_pocket_locked()
	var spin_angle := carrier_moves.spin_angle()
	_base_facing_yaw = rotation.y - spin_angle
	var has_target_yaw := false
	var target_yaw := _base_facing_yaw
	if not pocket_locked:
		_pocket_scrambling = false
		_pocket_still_s = 0.0
	if pocket_locked:
		var upfield := LiveBallPort.yd_dir_to_world(Vector2(0.0, float(ball.attack_dir)))
		var moving := flat_now.length() >= FACING_MIN_MPS
		var flat_dir := flat_now.normalized() if moving else Vector3.ZERO
		var upfield_dot := flat_dir.dot(upfield)
		if not moving:
			# A scramble survives a brief slow-down (a cut, a stutter, a stick wiggle
			# through the middle) so the facing does not snap upfield and back (#704);
			# only standing still for pocket_scramble_hold_s ends it.
			_pocket_still_s += delta
			if _pocket_still_s >= tuning.pocket_scramble_hold_s:
				_pocket_scrambling = false
		elif tuning.pocket_back_window_deg > 0.0:
			# #704: in the pocket he faces where he moves, left, right or up, with
			# or without turbo, ball still up by his ear. Only a pull back inside
			# the back window keeps him square to the line for the skip drop. The
			# window leans toward his throwing hand; once he faces his run he must
			# come a little further inside it to square up again, so its edge
			# does not flicker.
			var edge := tuning.pocket_back_window_deg - (POCKET_WINDOW_SLACK_DEG if _pocket_scrambling else 0.0)
			# Turbo turns him to his run any way, back included.
			_pocket_scrambling = held or not _in_pocket_back_window(flat_dir, upfield, edge)
		elif _pocket_scrambling:
			_pocket_still_s = 0.0
			# Once turned to his run he keeps facing it through a slight drift behind
			# square, so the facing does not flip at the edge (#654); a clear pull back
			# turns him upfield again.
			_pocket_scrambling = upfield_dot >= tuning.pocket_relock_dot
		else:
			# Running backwards (the dropback) never releases the lock, turbo or not;
			# only a run sideways or forward past the tuned angles does. A CPU rollout
			# faces his run instead of crab-walking (#654). A human QB sliding sideways
			# without turbo stays square and shuffles in the pocket, ball ready (#704);
			# turbo turns him to run.
			var sideways := absf(flat_dir.cross(upfield).y) > tuning.pocket_scramble_side_sin \
					and not (human_controlled and tuning.pocket_shuffle_without_turbo and not held)
			_pocket_scrambling = upfield_dot > POCKET_BACKWARD_DOT \
					and (sideways or (held and upfield_dot < tuning.pocket_scramble_turbo_cos))
		if moving:
			_pocket_still_s = 0.0
		if _pocket_scrambling:
			target_yaw = atan2(flat_now.x, flat_now.z) if moving else _base_facing_yaw
		else:
			# Keep the QB facing upfield while in the pocket / dropping back (#418).
			target_yaw = atan2(upfield.x, upfield.z)
		has_target_yaw = true
	elif flat_now.length() >= FACING_MIN_MPS:
		target_yaw = atan2(flat_now.x, flat_now.z)
		has_target_yaw = true
	var lock_yaw := _lock_facing_yaw(flat_now)
	if not pocket_locked and not is_nan(lock_yaw):
		target_yaw = lock_yaw
		has_target_yaw = true
	if has_target_yaw:
		var turn_rate := tuning.facing_turn_rate_rad_per_s if tuning != null else 0.0
		if turn_rate > 0.0:
			_base_facing_yaw = lerp_angle(_base_facing_yaw, target_yaw, minf(1.0, turn_rate * delta))
		else:
			_base_facing_yaw = target_yaw
	rotation.y = _base_facing_yaw + spin_angle


## The yaw toward the body he is locked up with, or NAN when it does not apply:
## no block, a wall move or a lunge, or a human pulling away from the block.
func _lock_facing_yaw(flat_velocity: Vector3) -> float:
	if lock_partner == null or not is_instance_valid(lock_partner) \
			or wall_moves.state != WallMoves.State.NONE \
			or lunge_phase == LungePhase.WINDUP or lunge_phase == LungePhase.ACTIVE:
		return NAN
	var to := lock_partner.global_position - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return NAN
	if human_controlled and flat_velocity.length() >= FACING_MIN_MPS \
			and flat_velocity.normalized().dot(to.normalized()) < LOCK_PULL_AWAY_DOT:
		return NAN
	return atan2(to.x, to.z)


## True when a run direction lies within edge_deg of straight back, leaned
## pocket_back_window_lean_deg toward the QB's throwing hand (#704).
func _in_pocket_back_window(flat_dir: Vector3, upfield: Vector3, edge_deg: float) -> bool:
	var throwing_side := upfield.cross(Vector3.UP)
	if player_data != null and player_data.dominant_hand == PlayerData.Hand.LEFT:
		throwing_side = -throwing_side
	var lean := deg_to_rad(tuning.pocket_back_window_lean_deg)
	var centre := (-upfield * cos(lean) + throwing_side * sin(lean)).normalized()
	return flat_dir.dot(centre) >= cos(deg_to_rad(edge_deg))


## True while this body winds up a throw that plants him (#704).
func is_throw_planting() -> bool:
	if tuning == null or tuning.throw_plant_speed_share >= 1.0 or ball == null \
			or not is_instance_valid(ball) or not ball.is_winding_up() \
			or ball.holder == null or not is_instance_valid(ball.holder):
		return false
	return ball.holder == self or ball.holder.get_parent() == self


## A thrower plants for his throw (#704): through the windup, and for
## throw_plant_after_s after the release, his stick is scaled by
## throw_plant_speed_share, so a throw on the run costs him his speed for a beat.
func _throw_plant_dir(dir: Vector3, delta: float) -> Vector3:
	if is_throw_planting():
		_throw_plant_left_s = tuning.throw_plant_after_s
	elif _throw_plant_left_s > 0.0:
		_throw_plant_left_s = maxf(_throw_plant_left_s - delta, 0.0)
	else:
		return dir
	return dir * tuning.throw_plant_speed_share


## A human QB sliding sideways in the pocket without turbo shuffles (#704): his
## stick is scaled by pocket_shuffle_speed_share so the slide stays a quick chop
## at shuffle pace, not a sprint sideways. Turbo, a scramble or any other run
## keeps the stick as it is.
func _pocket_shuffle_dir(dir: Vector3, held: bool) -> Vector3:
	if not human_controlled or held or tuning == null or dir.length_squared() < 0.0001:
		return dir
	if not is_pocket_locked():
		# Just after a pass he keeps his pocket pace through the follow-through (#704).
		if _pocket_pace_left_s > 0.0 and ball != null and is_instance_valid(ball) \
				and ball.state == Ball.State.IN_FLIGHT:
			return dir * tuning.pocket_move_speed_share
		_pocket_pace_left_s = 0.0
		return dir
	if _pocket_scrambling or not tuning.pocket_shuffle_without_turbo:
		# The drop itself keeps its own pace; after it he works the pocket.
		if drop_progress < 1.0:
			return dir
		_pocket_pace_left_s = tuning.pocket_move_after_throw_s
		return dir * tuning.pocket_move_speed_share
	var upfield := LiveBallPort.yd_dir_to_world(Vector2(0.0, float(ball.attack_dir)))
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if absf(flat.cross(upfield).y) <= tuning.pocket_scramble_side_sin:
		return dir
	return dir * tuning.pocket_shuffle_speed_share


## True while he is the QB holding the ball behind the line with a forward pass
## still open, on his feet: he faces upfield unless he scrambles (#418, #654).
func is_pocket_locked() -> bool:
	return wall_moves.state == WallMoves.State.NONE and is_qb \
			and ball != null and is_instance_valid(ball) \
			and ball.state == Ball.State.HELD and is_instance_valid(ball.holder) \
			and (ball.holder == self or ball.holder.get_parent() == self) \
			and not ball.forward_passes_disabled and _is_behind_los_for_pocket()


## True while a pocket QB has turned to face his scramble instead of upfield (#654).
func is_pocket_scrambling() -> bool:
	return _pocket_scrambling


func _is_behind_los_for_pocket() -> bool:
	return (global_position.z - ball.line_of_scrimmage_z) * float(ball.attack_dir) <= 0.0 \
			and not ball.has_crossed_los()


## Just caught the ball (#232). In stride, the run carries on: with the stick
## near neutral he keeps running the way he was for carry_time_s, fading out,
## and a push on the stick takes over smoothly. A hard catch cuts his speed and
## holds him to hard_catch_speed_share of top speed for hard_catch_recover_s.
func on_catch(in_stride: bool, is_forward_pass: bool = false) -> void:
	var t := catch_stride_tuning
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if is_forward_pass and t != null and t.knockout_drop_window_s > 0.0:
		_knockout_window_left_s = t.knockout_drop_window_s
	if in_stride:
		_carry_dir = flat.normalized()
		_carry_share = t.in_stride_carry_share * clampf(flat.length() / tuning.top_speed_mps, 0.0, 1.0)
		_carry_left_s = t.carry_time_s
		_carry_total_s = t.carry_time_s
		_recover_left_s = 0.0
		if t != null and t.in_stride_yac_boost_s > 0.0 and t.in_stride_yac_boost_scale > 1.0:
			_yac_boost_left_s = t.in_stride_yac_boost_s
		return
	_yac_boost_left_s = 0.0
	_carry_left_s = 0.0
	_recover_left_s = t.hard_catch_recover_s
	if wall_moves.state == WallMoves.State.NONE:
		movement.sync_velocity(flat * t.hard_catch_speed_share)
		velocity = Vector3(movement.velocity.x, velocity.y, movement.velocity.z)


## True while the post-catch YAC speed burst is active (#462).
func is_in_yac_burst() -> bool:
	return _yac_boost_left_s > 0.0 and catch_stride_tuning != null \
			and catch_stride_tuning.in_stride_yac_boost_scale > 1.0


## Active speed multiplier from the post-catch YAC burst (1.0 when inactive).
func yac_speed_scale() -> float:
	return catch_stride_tuning.in_stride_yac_boost_scale if is_in_yac_burst() else 1.0


## True while an immediate BIG_HIT can jar a just-caught forward pass loose (#462).
func is_in_knockout_window() -> bool:
	return _knockout_window_left_s > 0.0


## Clears the post-catch knockout window once resolved or expired (#462).
func clear_knockout_window() -> void:
	_knockout_window_left_s = 0.0


## True while the catch carry or the hard-catch recovery still shapes his run.
func has_catch_momentum() -> bool:
	return _carry_left_s > 0.0 or _recover_left_s > 0.0


func _with_catch_momentum(dir: Vector3, delta: float) -> Vector3:
	if _carry_left_s > 0.0:
		_carry_left_s = maxf(_carry_left_s - delta, 0.0)
		var fade := _carry_left_s / _carry_total_s
		var hold := _carry_dir * _carry_share * fade * (1.0 - minf(dir.length(), 1.0))
		dir = (dir + hold).limit_length(1.0)
	if _recover_left_s > 0.0:
		_recover_left_s = maxf(_recover_left_s - delta, 0.0)
		dir = dir.limit_length(catch_stride_tuning.hard_catch_speed_share)
	return dir


## The wanted run direction from the move actions, on the field plane.
func read_move_input() -> Vector3:
	var names := _actions()
	for n in names:
		if not InputMap.has_action(n):
			if not _warned_missing_actions:
				_warned_missing_actions = true
				push_warning("PlayerController: input action %s is missing" % n)
			return Vector3.ZERO
	var stick := Input.get_vector(names[0], names[1], names[2], names[3])
	return stick_to_world(stick)


func read_turbo_input() -> bool:
	var action := StringName(action_prefix + "turbo")
	return InputMap.has_action(action) and Input.is_action_pressed(action)


func read_swat_input() -> bool:
	var action := StringName(action_prefix + "swat")
	return InputMap.has_action(action) and Input.is_action_pressed(action)


## Starts a 3-phase active tackle lunge (wind-up, locked lunge, whiff recovery).
func start_tackle_lunge(target_dir: Vector3, carrier: Node3D, tackle_node: Tackle,
		p_defense_tuning: DefenseAITuning = null, attempt: int = Tackle.Attempt.DIVE,
		nearby_defenders: int = 0) -> bool:
	if _tackle_sliding or lunge_phase != LungePhase.NONE or wall_moves.state != WallMoves.State.NONE:
		return false
	var l_tuning: TackleTuning = tackle_node.tuning if tackle_node != null and tackle_node.tuning != null \
			else (tackle.tuning if tackle != null else null)
	if l_tuning == null or l_tuning.lunge_active_s <= 0.0 or l_tuning.lunge_speed_mps <= 0.0:
		return false
	var flat_dir := Vector3(target_dir.x, 0.0, target_dir.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3(sin(_base_facing_yaw), 0.0, cos(_base_facing_yaw))
	else:
		flat_dir = flat_dir.normalized()
	_lunge_dir = flat_dir
	_lunge_carrier = carrier
	_lunge_tackle = tackle_node
	_lunge_defense_tuning = p_defense_tuning
	_lunge_tuning = l_tuning
	_lunge_attempt = attempt
	_lunge_nearby_defenders = nearby_defenders
	_lunge_resolved = false
	_lunge_connected_down = false
	_lunge_miss_notified = false
	if l_tuning.lunge_windup_s > 0.0:
		lunge_phase = LungePhase.WINDUP
		_lunge_time_left_s = l_tuning.lunge_windup_s
	else:
		lunge_phase = LungePhase.ACTIVE
		_lunge_time_left_s = l_tuning.lunge_active_s
	return true


func is_lunging() -> bool:
	return lunge_phase == LungePhase.WINDUP or lunge_phase == LungePhase.ACTIVE


func is_lunge_recovering() -> bool:
	return lunge_phase == LungePhase.RECOVER


## The Tackle.Attempt of the lunge in progress (-1 when none).
func lunge_attempt() -> int:
	return _lunge_attempt if lunge_phase != LungePhase.NONE else -1


func is_in_tackle_lunge() -> bool:
	return lunge_phase != LungePhase.NONE


func _reset_tackle_lunge() -> void:
	lunge_phase = LungePhase.NONE
	_lunge_time_left_s = 0.0
	_lunge_dir = Vector3.ZERO
	_lunge_carrier = null
	_lunge_tackle = null
	_lunge_defense_tuning = null
	_lunge_tuning = null
	_lunge_attempt = 0
	_lunge_nearby_defenders = 0
	_lunge_resolved = false
	_lunge_connected_down = false
	_lunge_miss_notified = false


func _lunge_knockback_or_flat_velocity() -> Vector3:
	if wall_moves.state == WallMoves.State.AIRBORNE:
		return velocity
	return Vector3(velocity.x, 0.0, velocity.z)


func _step_tackle_lunge(dir: Vector3, held: bool, delta: float) -> Vector3:
	var fall := 0.0 if is_on_floor() else velocity.y - tuning.gravity_mps2 * delta
	if _lunge_tuning == null:
		_reset_tackle_lunge()
		return Vector3(0.0, fall, 0.0)
	var flat := Vector3.ZERO
	if lunge_phase == LungePhase.WINDUP or lunge_phase == LungePhase.ACTIVE:
		_home_lunge(delta)
	match lunge_phase:
		LungePhase.WINDUP:
			_lunge_time_left_s -= delta
			if _lunge_time_left_s <= 0.0001:
				lunge_phase = LungePhase.ACTIVE
				_lunge_time_left_s = _lunge_tuning.lunge_active_s
				flat = _lunge_dir * _lunge_tuning.lunge_speed_mps
				if _check_lunge_contact(flat.length()):
					return _lunge_knockback_or_flat_velocity()
			else:
				var run := movement.step(dir, false, delta)
				var cap := tuning.top_speed_mps * _lunge_tuning.lunge_whiff_speed_scale
				flat = run.limit_length(cap)
		LungePhase.ACTIVE:
			flat = _lunge_dir * _lunge_tuning.lunge_speed_mps
			if _check_lunge_contact(flat.length()):
				return _lunge_knockback_or_flat_velocity()
			_lunge_time_left_s -= delta
			if _lunge_time_left_s <= 0.0001:
				if not _lunge_connected_down:
					if not _lunge_miss_notified:
						_lunge_miss_notified = true
						tackle_lunge_missed.emit(_lunge_attempt, _lunge_tackle, _lunge_defense_tuning)
					if _lunge_tuning.lunge_whiff_recover_s > 0.0:
						lunge_phase = LungePhase.RECOVER
						_lunge_time_left_s = _lunge_tuning.lunge_whiff_recover_s
						movement.sync_velocity(flat * _lunge_tuning.lunge_whiff_speed_scale)
					else:
						_reset_tackle_lunge()
				else:
					_reset_tackle_lunge()
		LungePhase.RECOVER:
			var run := movement.step(dir, held, delta)
			var cap := tuning.top_speed_mps * _lunge_tuning.lunge_whiff_speed_scale \
					* recover_taper(_lunge_time_left_s, _lunge_tuning)
			flat = run.limit_length(cap)
			_lunge_time_left_s -= delta
			if _lunge_time_left_s <= 0.0001:
				_reset_tackle_lunge()
	return Vector3(flat.x, fall, flat.z)


## Share of the whiff speed cap left with `time_left_s` of the recovery to go: 1 at its
## start, tapering to lunge_whiff_end_speed_scale at its end, so the stumble clip's
## planted feet are not dragged along. Pure.
static func recover_taper(time_left_s: float, t: TackleTuning) -> float:
	if t == null or t.lunge_whiff_recover_s <= 0.0:
		return 1.0
	var left := clampf(time_left_s / t.lunge_whiff_recover_s, 0.0, 1.0)
	return lerpf(t.lunge_whiff_end_speed_scale, 1.0, left)


## Human aim assist: turns the lunge toward where the carrier will be when the
## lunge reaches him, at most human_lunge_homing_deg_s a second. CPU lunges and a
## lunge with no live carrier keep their direction.
func _home_lunge(delta: float) -> void:
	if not human_controlled or _lunge_tuning == null or _lunge_tuning.human_lunge_homing_deg_s <= 0.0 \
			or _lunge_carrier == null or not is_instance_valid(_lunge_carrier):
		return
	var want := lunge_aim_dir(global_position, _lunge_carrier.global_position,
			(_lunge_carrier as CharacterBody3D).velocity if _lunge_carrier is CharacterBody3D else Vector3.ZERO,
			_lunge_tuning.lunge_speed_mps, _lunge_tuning.human_lunge_lead_max_s)
	if want == Vector3.ZERO:
		return
	var angle := _lunge_dir.signed_angle_to(want, Vector3.UP)
	var step := deg_to_rad(_lunge_tuning.human_lunge_homing_deg_s) * delta
	_lunge_dir = _lunge_dir.rotated(Vector3.UP, clampf(angle, -step, step)).normalized()


## The flat direction a lunge from `from` should take to meet a carrier at `at`
## running at `carrier_velocity`: aimed at his position lead_s ahead, where lead_s
## is the lunge's travel time, capped at max_lead_s. ZERO when on top of him. Pure.
static func lunge_aim_dir(from: Vector3, at: Vector3, carrier_velocity: Vector3,
		lunge_speed_mps: float, max_lead_s: float) -> Vector3:
	var to := Vector3(at.x - from.x, 0.0, at.z - from.z)
	if to.length_squared() < 0.0001:
		return Vector3.ZERO
	var lead_s := 0.0
	if lunge_speed_mps > 0.0 and max_lead_s > 0.0:
		lead_s = minf(to.length() / lunge_speed_mps, max_lead_s)
	var aim := to + Vector3(carrier_velocity.x, 0.0, carrier_velocity.z) * lead_s
	return aim.normalized() if aim.length_squared() > 0.0001 else to.normalized()


## Checks the lunge's reach and resolves the tackle on contact. Returns true
## when contact ended the lunge step, so the caller keeps the current velocity
## (a knockback) instead of the lunge's own.
func _check_lunge_contact(speed_mps: float) -> bool:
	if _lunge_resolved or _lunge_tackle == null or not is_instance_valid(_lunge_tackle) \
			or _lunge_carrier == null or not is_instance_valid(_lunge_carrier):
		return false
	if _lunge_carrier is PlayerController:
		var target_ctrl := _lunge_carrier as PlayerController
		if target_ctrl.ball != null and is_instance_valid(target_ctrl.ball) and not target_ctrl.is_carrier():
			_lunge_resolved = true
			return false
	var to_carrier := Vector3(_lunge_carrier.global_position.x - global_position.x, 0.0,
			_lunge_carrier.global_position.z - global_position.z)
	var dist := to_carrier.length()
	if dist > _lunge_tuning.lunge_reach_m:
		return false
	if dist > 0.4 and to_carrier.dot(_lunge_dir) < 0.0:
		return false
	_lunge_resolved = true
	var c := TackleParticipant.new()
	var t := TackleParticipant.new()
	if _lunge_defense_tuning != null:
		c.mass_kg = _lunge_defense_tuning.carrier_mass_kg
		c.break_tackle = _lunge_defense_tuning.carrier_break_tackle
		c.strength = _lunge_defense_tuning.carrier_strength
		t.mass_kg = _lunge_defense_tuning.default_mass_kg
	else:
		c.mass_kg = 95.0
		t.mass_kg = 95.0
	if _lunge_carrier is CharacterBody3D:
		c.speed_mps = (_lunge_carrier as CharacterBody3D).velocity.length()
	t.speed_mps = speed_mps
	var attempt := _lunge_attempt
	var t_node := _lunge_tackle
	var d_tuning := _lunge_defense_tuning
	var lunge_tuning := _lunge_tuning
	var notified_before := _lunge_miss_notified
	var outcome := _lunge_tackle.attempt_tackle(_lunge_carrier, c, self, t,
			attempt, _lunge_nearby_defenders)
	if Tackle.is_down_outcome(outcome) or outcome == Tackle.Outcome.FUMBLE:
		_lunge_connected_down = true
		_reset_tackle_lunge()
		return true
	# A grab holds the carrier: the lunge's burst ends at contact, so the grab-hold clip is
	# not skated across the turf for the rest of the lunge.
	if lunge_phase == LungePhase.ACTIVE and lunge_tuning != null \
			and lunge_tuning.lunge_whiff_recover_s > 0.0 and is_instance_valid(t_node) \
			and t_node.is_grabbing(self):
		lunge_phase = LungePhase.RECOVER
		_lunge_time_left_s = lunge_tuning.lunge_whiff_recover_s
		_lunge_miss_notified = true
		movement.sync_velocity(Vector3(_lunge_dir.x, 0.0, _lunge_dir.z) * lunge_tuning.lunge_speed_mps \
				* lunge_tuning.lunge_whiff_speed_scale)
	# A broken tackle knocks this defender back (#575), and apply_knockback()
	# cancels the lunge. A lunge that failed to bring the carrier down must
	# still end in RECOVER (#574), so put it back, keep the knockback velocity.
	var knocked_back := lunge_phase == LungePhase.NONE
	if knocked_back and lunge_tuning != null and lunge_tuning.lunge_whiff_recover_s > 0.0:
		_lunge_tuning = lunge_tuning
		_lunge_resolved = true
		_lunge_miss_notified = true
		lunge_phase = LungePhase.RECOVER
		_lunge_time_left_s = lunge_tuning.lunge_whiff_recover_s
		movement.sync_velocity(Vector3(velocity.x, 0.0, velocity.z))
	if not notified_before:
		_lunge_miss_notified = true
		tackle_lunge_missed.emit(attempt, t_node, d_tuning)
	return knocked_back


## Swat or pick: a defender leaps toward where an opponent's pass or pitch comes
## down. Needs `ball` in the air, thrown by the other team, to land within
## swat_range_m. The hands reach swat_reach_bonus_m higher while airborne; the
## catch resolver then decides tip, interception or nothing. Returns true if
## the leap started.
func try_swat() -> bool:
	var c := get_catcher()
	if c == null or defense_tuning == null or ball == null or not is_instance_valid(ball) \
			or not is_on_floor() or wall_moves.state != WallMoves.State.NONE \
			or not ball.is_in_flight() or ball.holding_team() == c.team:
		return false
	var at := ball.position_in(ball.flight_time_left())
	var to_ball := Vector3(at.x - global_position.x, 0.0, at.z - global_position.z)
	if to_ball.length() > defense_tuning.swat_range_m:
		return false
	velocity = wall_moves.start_jump(velocity)
	if to_ball.length_squared() > 0.0001:
		velocity += to_ball.normalized() * defense_tuning.swat_lunge_mps
	c.begin_leap(defense_tuning.swat_reach_bonus_m)
	_swatting = true
	swatted.emit()
	return true


func read_jump_input() -> bool:
	var action := StringName(action_prefix + "jump")
	return InputMap.has_action(action) and Input.is_action_pressed(action)


## Turns a stick vector (x right, y down, as Input.get_vector returns) into a
## direction on the field plane.
func stick_to_world(stick: Vector2) -> Vector3:
	if input_camera == null:
		return Vector3(-stick.x, 0.0, -stick.y)
	var forward := -input_camera.global_basis.z
	var right := input_camera.global_basis.x
	forward.y = 0.0
	right.y = 0.0
	if forward.length_squared() < 0.0001 or right.length_squared() < 0.0001:
		return Vector3(-stick.x, 0.0, -stick.y)
	return right.normalized() * stick.x + forward.normalized() * -stick.y


func get_speed() -> float:
	# The YAC burst is kept out of movement's own state, so add it back here.
	return movement.get_speed() + _yac_extra.length()


func is_wall_running() -> bool:
	return wall_moves.state == WallMoves.State.WALL_RUN


## True while in the air after a wall jump or a wall run that lost its wall.
func is_airborne() -> bool:
	return wall_moves.state == WallMoves.State.AIRBORNE


## True while in the air straight after a wall jump (#172): a wall run ended by
## a wall jump, until the body lands. The Ball reads this to make a receiver
## button press a wall throw.
func is_wall_jump_airborne() -> bool:
	return _wall_jump_airborne and wall_moves.state == WallMoves.State.AIRBORNE


## True while planted and leaping for a wall catch.
func is_wall_catching() -> bool:
	return wall_moves.state == WallMoves.State.WALL_CATCH


## This player's catch component (a BallCatcher child), or null.
func get_catcher() -> BallCatcher:
	if _catcher == null or not is_instance_valid(_catcher):
		_catcher = null
		for child in get_children():
			if child is BallCatcher:
				_catcher = child
				break
	return _catcher


## True while a pass for this player's team is in the air.
func pass_incoming() -> bool:
	var c := get_catcher()
	return c != null and incoming_ball != null and is_instance_valid(incoming_ball) \
			and incoming_ball.state == Ball.State.IN_FLIGHT and incoming_ball.team == c.team


## True while any pass, from either team, is in the air.
func _pass_in_flight() -> bool:
	return incoming_ball != null and is_instance_valid(incoming_ball) \
			and incoming_ball.state == Ball.State.IN_FLIGHT and incoming_ball.tuning != null


## Can this CPU receiver or defender reach the pass with a wall catch run?
## try_wall_catch() checks whether the player has a runnable wall nearby.
func ai_wants_wall_catch() -> bool:
	if wall_moves.state != WallMoves.State.NONE or not is_on_floor() \
			or not is_instance_valid(incoming_ball) or incoming_ball.state != Ball.State.IN_FLIGHT \
			or incoming_ball.tuning == null:
		return false
	var c := get_catcher()
	return c != null and _ai_wants_wall_catch_run(c)


## A CPU player at a wall starts the climb early enough to finish it: when the
## pass will arrive, within the time the climb and the spring take, over his head
## or out of his standing reach, and the spring can reach it from where he will
## be. Receivers and defenders both (a defender can pick it off).
func _ai_wants_wall_catch_run(c: BallCatcher) -> bool:
	if wall_tuning == null:
		return false
	var left := incoming_ball.flight_time_left()
	var airtime := wall_moves.wall_catch_airtime()
	if left < wall_tuning.wall_catch_min_lead_s or left > wall_tuning.wall_catch_cpu_start_s:
		return false
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var target := incoming_ball.position_in(left)
	var standing_top := c.global_position.y + c.reach_m
	if target.y > standing_top + wall_tuning.wall_catch_reach_bonus_m:
		return false
	var spring_in := wall_moves.wall_catch_run_duration(left)
	var predicted := c.global_position + flat * spring_in
	var gap := Vector2(target.x - predicted.x, target.z - predicted.z).length()
	var radius := incoming_ball.tuning.catch_radius_m
	# Only when the wall catch is needed: over his head, or out of his standing
	# reach once the climb is done. A pass he can take where he stands is not.
	if target.y <= standing_top and gap <= radius:
		return false
	var snap_s := clampf(left - spring_in, 0.2, airtime)
	return gap <= wall_tuning.wall_catch_snap_speed_mps * snap_s + radius


## Starts a wall catch run if a wall-move wall is within wall_catch_range_m and a
## pass is on the way. Returns true if it started. last_wall_check says why not
## when the wall is the problem.
func try_wall_catch() -> bool:
	if wall_tuning == null:
		return false
	var hit := _find_wall_near(velocity, _body_radius + wall_tuning.wall_catch_range_m)
	if hit.is_empty():
		last_wall_check = WallMoves.Check.NOT_A_WALL
		return false
	var normal := _flat_normal(hit["normal"])
	var collider: Object = hit["collider"]
	last_wall_check = wall_moves.check_wall_catch(velocity, normal, Field.surface_of(collider),
			Field.allows_wall_moves(collider), is_on_floor())
	if last_wall_check != WallMoves.Check.OK:
		return false
	return _start_wall_catch_run(hit, normal, collider)


## A player at the wall with time before the pass arrives climbs it (the same
## wall run as any, from any speed: a receiver who stops to climb is fine) and
## springs off slightly toward the pass in _wall_run_step: that is the only wall
## catch. Returns false when there is no pass, no time or too much time (the
## climb would end before the pass is near); nothing happens then.
func _start_wall_catch_run(hit: Dictionary, normal: Vector3, collider: Object) -> bool:
	if not _pass_in_flight():
		return false
	var left := incoming_ball.flight_time_left()
	if left < wall_tuning.wall_catch_min_lead_s or left > wall_moves.wall_catch_max_lead():
		return false
	_assisted_wall_run = false
	_wall_pull_mps = 0.0
	_wall_catch_run = true
	_wall_catch_plant_y = global_position.y
	wall_moves.start_wall_run(velocity, normal, wall_moves.wall_catch_run_duration(left))
	velocity = _wall_run_velocity(get_physics_process_delta_time())
	wall_run_started.emit(normal)
	_check_hotspot_contact(hit)
	return true


## While leaping for a pass, keeps steering toward the point of its flight the
## leap is meeting, so a small miss at the spring is made up in the air. Flat
## speed only, never faster than the spring's cap and never into the wall.
func _steer_wall_catch(delta: float) -> void:
	if _wall_catch_steer_s <= 0.0 or wall_moves.state != WallMoves.State.WALL_CATCH:
		return
	if not _pass_in_flight():
		_wall_catch_steer_s = 0.0
		return
	_wall_catch_steer_s = maxf(_wall_catch_steer_s - delta, 0.0)
	if _wall_catch_steer_s < 0.05:
		return
	var to_ball := incoming_ball.position_in(_wall_catch_steer_s) - global_position
	var wanted := wall_moves.wall_catch_spring(to_ball, _wall_catch_steer_s)
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(wanted.x, wanted.z),
			wall_tuning.wall_catch_steer_accel_mps2 * delta)
	velocity = Vector3(flat.x, velocity.y, flat.y)


## Springs off the wall run for a wall catch: snaps toward where the pass will
## be, leaping with the wall catch reach.
func _spring_for_wall_catch() -> void:
	var left := incoming_ball.flight_time_left()
	var c := get_catcher()
	# Meet the pass where the leap can reach it, nearest the top of the leap; when
	# no point can be met yet, head for where it ends.
	var meet_s := -1.0
	if c != null:
		# The catch reach is measured from the turf the climb began on, not from
		# his height up the wall.
		var feet := Vector3(c.global_position.x, _wall_catch_plant_y, c.global_position.z)
		meet_s = wall_moves.wall_catch_intercept_time(feet, c.reach_m,
				incoming_ball.tuning.catch_radius_m, incoming_ball.position_in, left)
	if meet_s < 0.0:
		meet_s = clampf(left, 0.2, wall_moves.wall_catch_airtime())
	var to_ball := incoming_ball.position_in(meet_s) - global_position
	var normal := wall_moves.wall_normal
	_wall_catch_run = false
	_wall_catch_steer_s = meet_s
	_hotspot_inside = false
	velocity = wall_moves.wall_catch_spring(to_ball, meet_s)
	if c != null:
		c.begin_leap(wall_tuning.wall_catch_reach_bonus_m, _wall_catch_plant_y)
	wall_jumped.emit()
	wall_catch_started.emit(normal)


## Turbo bar, 0.0 to 1.0.
func get_turbo() -> float:
	return movement.turbo


## Seconds since this body last wall jumped; INF if it has not (issue #277).
func seconds_since_wall_jump() -> float:
	return _since_wall_jump_s


## A big hit throws the body (issue #277). It goes airborne on the wall-move
## gravity arc, so the movement step does not overwrite the launch, and lands
## through the usual landing check. Never counts as a wall jump.
func apply_knockback(launch: Vector3) -> void:
	_reset_tackle_lunge()
	_end_wall_catch()
	velocity = launch
	wall_moves.state = WallMoves.State.AIRBORNE
	_wall_jump_airborne = false


## True while locked in a paired takedown slide (steering disabled, #572).
func is_tackle_sliding() -> bool:
	return _tackle_sliding


## Enters a paired takedown slide (#572): disables steering and decelerates along
## slide_velocity. Tacklers also pass anchor_carrier, anchor_offset, and
## anchor_lerp_s to smoothly close to the carrier's front anchor point.
func start_tackle_slide(slide_velocity: Vector3, decel_mps2: float,
		anchor_carrier: Node3D = null, anchor_offset: Vector3 = Vector3.ZERO,
		anchor_lerp_s: float = 0.0) -> void:
	_reset_tackle_lunge()
	_end_wall_catch()
	_tackle_sliding = true
	_tackle_slide_decel_mps2 = maxf(decel_mps2, 0.0)
	_tackle_anchor_carrier = anchor_carrier
	_tackle_anchor_offset = anchor_offset
	_tackle_anchor_lerp_s = maxf(anchor_lerp_s, 0.0)
	_tackle_anchor_elapsed_s = 0.0
	if wall_moves != null and wall_moves.state != WallMoves.State.NONE:
		wall_moves.land()
	velocity = Vector3(slide_velocity.x, velocity.y, slide_velocity.z)
	if movement != null:
		movement.sync_velocity(velocity)


## Ends the paired takedown slide (on next PRE_SNAP or reset).
func stop_tackle_slide() -> void:
	_tackle_sliding = false
	_tackle_slide_decel_mps2 = 0.0
	_tackle_anchor_carrier = null
	_tackle_anchor_offset = Vector3.ZERO
	_tackle_anchor_lerp_s = 0.0
	_tackle_anchor_elapsed_s = 0.0


func _step_tackle_slide(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	flat = flat.move_toward(Vector3.ZERO, _tackle_slide_decel_mps2 * delta)
	var fall := velocity.y
	if is_on_floor():
		fall = 0.0
	elif tuning != null:
		fall -= tuning.gravity_mps2 * delta
	velocity = Vector3(flat.x, fall, flat.z)
	_slide()
	if movement != null:
		movement.sync_velocity(velocity)
	if _tackle_anchor_carrier != null and is_instance_valid(_tackle_anchor_carrier):
		var target_pos := _tackle_anchor_carrier.global_position + _tackle_anchor_offset
		target_pos.y = global_position.y
		if _tackle_anchor_lerp_s > 0.0 and _tackle_anchor_elapsed_s < _tackle_anchor_lerp_s:
			_tackle_anchor_elapsed_s = minf(_tackle_anchor_elapsed_s + delta, _tackle_anchor_lerp_s)
			var share := clampf(_tackle_anchor_elapsed_s / _tackle_anchor_lerp_s, 0.0, 1.0)
			global_position = global_position.lerp(target_pos, share)
		else:
			global_position = target_pos


func is_turbo_active() -> bool:
	return movement.is_turbo_active()


## A juke or spin beat a tackler (#460): a short speed burst and a turbo refund.
## A bigger style burst already running (decision 0022) is kept.
func reward_ankle_breaker() -> void:
	if movement.burst_scale() <= carrier_tuning.ankle_breaker_speed_scale \
			or movement.burst_time_left() < carrier_tuning.ankle_breaker_duration_s:
		movement.start_burst(carrier_tuning.ankle_breaker_speed_scale, carrier_tuning.ankle_breaker_duration_s)
	if movement.add_turbo(carrier_tuning.ankle_breaker_turbo_refund) > 0.0:
		turbo_changed.emit(movement.turbo)
	ankle_broken.emit()


func refill_turbo() -> void:
	if movement.turbo != 1.0:
		movement.refill_turbo()
		turbo_changed.emit(movement.turbo)


func _actions() -> Array[StringName]:
	var out: Array[StringName] = []
	for n in ["move_left", "move_right", "move_up", "move_down"]:
		out.append(StringName(action_prefix + n))
	return out


func _bus() -> EventsBus:
	return events if events != null else Events


func _on_match_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE
	if not _live:
		_style_run = false
		_reset_tackle_lunge()
		_end_wall_catch()
		carrier_moves.reset()
		_carry_left_s = 0.0
		_recover_left_s = 0.0
		_yac_boost_left_s = 0.0
		_yac_extra = Vector3.ZERO
		_knockout_window_left_s = 0.0
		_pocket_scrambling = false
		_style_flare_left_s = 0.0
		movement.reset_burst()
	if phase == MatchStateMachine.Phase.PLAY_CALL:
		refill_turbo()
	if phase == MatchStateMachine.Phase.PRE_SNAP:
		_base_facing_yaw = rotation.y
	if phase != MatchStateMachine.Phase.LIVE and phase != MatchStateMachine.Phase.WHISTLE:
		stop_tackle_slide()


## True while he runs with Turbo and Style held: a signature style run (issue #394).
## It carries the style-move fumble risk and no taunt.
func is_style_running() -> bool:
	return _style_run


## Starts a touchdown celebration on this body (issue #394). The visual plays it.
func celebrate(kind := -1) -> void:
	celebrated.emit(kind)


## True while this body holds the ball (or moves work without one).
func is_carrier() -> bool:
	if not carrier_moves_need_ball:
		return true
	if ball == null or not is_instance_valid(ball) or ball.state != Ball.State.HELD \
			or ball.holder == null or not is_instance_valid(ball.holder):
		return false
	return ball.holder == self or ball.holder.get_parent() == self


## Presses for this step (human buttons or AI commands), then starts a move.
## Takes the plain run velocity and returns the velocity to move at.
func _carrier_step(run: Vector3, delta: float, turbo_held: bool = false, style_held: bool = false) -> Vector3:
	if human_controlled and _live and gameplay_input != null:
		var out := _buffered_carrier_step(run, delta)
		_step_bare_style_taunt(run.length(), delta, style_held, turbo_held)
		return out
	var juke := read_juke_input() if human_controlled else juke_command
	var spin := read_action_held(&"spin") if human_controlled else spin_command
	var dive := read_action_held(&"dive") if human_controlled else dive_command
	var arm := read_action_held(&"stiff_arm") if human_controlled else stiff_arm_command
	var taunt := false if human_controlled else taunt_command
	var arm_pressed := arm and not _stiff_arm_was_held
	_stiff_arm_was_held = arm
	var juke_pressed := juke != 0 and juke != _juke_was_held
	var spin_pressed := spin and not _spin_was_held
	var dive_pressed := dive and not _dive_was_held
	var taunt_pressed := _live and taunt and not _taunt_was_held
	_juke_was_held = juke
	_spin_was_held = spin
	_dive_was_held = dive
	_taunt_was_held = taunt
	if human_controlled and ball != null and is_instance_valid(ball) and ball.accepts_pass_input():
		# The pass buttons share spin and dive: only the juke stick is free.
		spin_pressed = false
		dive_pressed = false
		arm_pressed = false
	var action: StringName = &""
	if dive_pressed:
		action = &"dive"
	elif arm_pressed:
		action = &"stiff_arm"
	elif spin_pressed:
		action = &"spin"
	elif juke_pressed:
		action = &"juke_left" if juke < 0 else &"juke_right"
	elif taunt_pressed:
		action = &"style"
	if action != &"":
		if not is_carrier():
			carrier_move_refused.emit(NOT_CARRYING)
		else:
			var check := _check_carrier_move(action, run.length())
			if check == CarrierMoves.Check.OK:
				run = _start_carrier_move(action, run, turbo_held, style_held)
			else:
				carrier_move_refused.emit(check)
	elif human_controlled or style_held or _style_run:
		# An AI carrier holds style only to style-run on turbo (CarrierMoveAI).
		_step_bare_style_taunt(run.length(), delta, style_held, turbo_held)
	return carrier_moves.step(run, delta)


## Holding bare LT/Ctrl past taunt_hold_delay_s without pressing another move
## starts an open-field taunt (#270), so LT + move never burns taunt cooldown.
func _step_bare_style_taunt(speed_mps: float, delta: float, style_held: bool,
		turbo_held := false) -> void:
	_style_run = false
	if not style_held or not _live or not is_carrier() \
			or (ball != null and is_instance_valid(ball) and ball.accepts_pass_input()):
		_style_hold_s = 0.0
		_taunt_fired_this_hold = false
		return
	# Turbo + Style on the run is a signature style run, not a taunt (issue #394).
	if turbo_held and is_turbo_active() and carrier_moves.state == CarrierMoves.State.NONE:
		_style_run = true
		_style_hold_s = 0.0
		_taunt_fired_this_hold = true
		return
	if _taunt_fired_this_hold or carrier_moves.state != CarrierMoves.State.NONE:
		return
	_style_hold_s += delta
	if _style_hold_s >= carrier_tuning.taunt_hold_delay_s:
		_taunt_fired_this_hold = true
		if carrier_moves.check_taunt(speed_mps) == CarrierMoves.Check.OK:
			carrier_moves.start_taunt()
			taunted.emit()


func _buffered_carrier_step(run: Vector3, delta: float) -> Vector3:
	var action := gameplay_input.action
	if action not in [&"dive", &"stiff_arm", &"spin", &"juke_left", &"juke_right"] or not is_carrier():
		return carrier_moves.step(run, delta)
	if action not in [&"juke_left", &"juke_right"] and is_instance_valid(ball) and ball.accepts_pass_input():
		return carrier_moves.step(run, delta)
	var check := _check_carrier_move(action, run.length())
	if check == CarrierMoves.Check.OK:
		return carrier_moves.step(_consume_carrier_input(action, run), delta)
	var diving := carrier_moves.state == CarrierMoves.State.DIVE
	var next_velocity := carrier_moves.step(run, delta)
	# A dive ends the play when it lands. Otherwise start on the very step
	# the open move window arrives, without advancing the timers a second time.
	if not diving and _check_carrier_move(action, run.length()) == CarrierMoves.Check.OK:
		return carrier_moves.step(_consume_carrier_input(action, run), 0.0)
	if gameplay_input.pressed(action):
		carrier_move_refused.emit(check)
	return next_velocity


func _consume_carrier_input(action: StringName, run: Vector3) -> Vector3:
	var turbo := gameplay_input.turbo
	var style := gameplay_input.style
	gameplay_input.clear()
	return _start_carrier_move(action, run, turbo, style)


func _check_carrier_move(action: StringName, speed: float) -> CarrierMoves.Check:
	match action:
		&"dive": return carrier_moves.check_dive(speed)
		&"stiff_arm": return carrier_moves.check_stiff_arm(speed)
		&"spin": return carrier_moves.check_spin(speed)
		&"style": return carrier_moves.check_taunt(speed)
	return carrier_moves.check_juke(speed)


func _start_carrier_move(action: StringName, run: Vector3, turbo_held: bool, style_held: bool = false) -> Vector3:
	_style_hold_s = 0.0
	_taunt_fired_this_hold = true
	match action:
		&"dive":
			carrier_moves.start_dive(run, style_held)
			dove.emit()
			return run
		&"stiff_arm":
			if turbo_held and movement.turbo > 0.0:
				carrier_moves.start_truck(style_held)
				trucked.emit()
				return run
			run = carrier_moves.start_stiff_arm(run, style_held)
			movement.velocity = run
			stiff_armed.emit()
		&"spin":
			run = carrier_moves.start_spin(run, style_held)
			movement.velocity = run
			spun.emit()
		&"style":
			carrier_moves.start_taunt()
			taunted.emit()
			return run
		_:
			var side := -1 if action == &"juke_left" else 1
			run = carrier_moves.start_juke(side, run, style_held)
			movement.velocity = run
			juked.emit(side)
	return run


## Relays a resolved carrier move to the match's style scorer (#636). A style
## move leaves a flare behind it, and one that beat a tackler pays the style
## burst (decision 0022).
func _on_carrier_move_resolved(record: CarrierMoveRecord) -> void:
	if record != null and record.style and carrier_tuning != null:
		var flare := carrier_tuning.style_flare_tail_s
		if record.result == CarrierMoveRecord.Result.BEAT_TACKLE:
			flare += carrier_tuning.style_flare_beat_s
			reward_style_beat(record.kind)
		_style_flare_left_s = maxf(_style_flare_left_s, flare)
	move_recorded.emit(record)


## A style move beat a tackler (decision 0022): a bigger burst than the ankle
## breaker and a bigger turbo refund.
func reward_style_beat(kind: int) -> void:
	movement.start_burst(carrier_tuning.style_beat_speed_scale, carrier_tuning.style_beat_burst_s)
	if carrier_tuning.style_beat_turbo_refund > 0.0 \
			and movement.add_turbo(carrier_tuning.style_beat_turbo_refund) > 0.0:
		turbo_changed.emit(movement.turbo)
	style_beat.emit(kind)


## True while a style move runs or its flare lingers: YeetTrail draws
## afterimages behind the carrier (decision 0022).
func is_style_flaring() -> bool:
	return _style_flare_left_s > 0.0 or carrier_moves.is_in_style_move()


func read_style_input() -> bool:
	return read_action_held(&"style")


func read_juke_input() -> int:
	var left := read_action_held(&"juke_left")
	var right := read_action_held(&"juke_right")
	if left == right:
		return 0
	return -1 if left else 1


func read_action_held(action_name: StringName) -> bool:
	var action := StringName(action_prefix + action_name)
	return InputMap.has_action(action) and Input.is_action_pressed(action)


func _land_wall_catch() -> void:
	_wall_catch_steer_s = 0.0
	wall_moves.land()
	var c := get_catcher()
	if c != null:
		c.end_leap()
	wall_catch_landed.emit()


## Keeps carrier move timers (a hurdle in the air, cooldowns) running while a
## wall move or a jump has the body.
func _tick_carrier_moves(delta: float) -> void:
	carrier_moves.step(Vector3(velocity.x, 0.0, velocity.z), delta)


## Jump on the turf with no wall move to start: a standing jump, which is a
## hurdle for the carrier. The human's pass buttons share Jump (A / 1), so a
## human who can still throw does not jump, and a human who is not the carrier
## does not jump either (Jump is switch_defender on defense).
func _try_standing_jump(style_held: bool = false) -> bool:
	if not is_on_floor() or wall_moves.state != WallMoves.State.NONE:
		return false
	if human_controlled and ball != null and is_instance_valid(ball) and ball.accepts_pass_input():
		return false
	# A human only jumps as the carrier: on defense Jump (Space / A) is also
	# switch_defender, and that must not leap.
	if human_controlled and not is_carrier():
		return false
	var hurdling := is_carrier() and carrier_moves.check_hurdle() == CarrierMoves.Check.OK
	velocity = wall_moves.start_jump(velocity, hurdling)
	jumped.emit()
	if hurdling:
		carrier_moves.start_hurdle(style_held)
		hurdled.emit()
	return true


## Starts a wall run if Jump found a wall it works on. Returns true if it did.
func _try_wall_run(delta: float, turbo_held: bool = false) -> bool:
	var reach := wall_tuning.wall_assist_reach_m if turbo_held else wall_tuning.wall_reach_m
	var hit := _find_wall_near(velocity, _body_radius + reach)
	if hit.is_empty():
		last_wall_check = WallMoves.Check.NOT_A_WALL
		wall_run_refused.emit(last_wall_check)
		return false
	var normal := _flat_normal(hit["normal"])
	var collider: Object = hit["collider"]
	last_wall_check = wall_moves.check_wall_run(velocity, normal, Field.surface_of(collider),
			Field.allows_wall_moves(collider), is_on_floor(), tuning.top_speed_mps, turbo_held)
	if last_wall_check != WallMoves.Check.OK:
		wall_run_refused.emit(last_wall_check)
		return false
	_wall_catch_run = false  # an ordinary wall run is never a catch climb
	_assisted_wall_run = turbo_held
	var gap := maxf((hit["position"] as Vector3 - global_position).dot(-normal) - _body_radius, 0.0)
	_wall_pull_mps = gap / wall_tuning.wall_assist_steps_s if turbo_held else 0.0
	wall_moves.start_wall_run(velocity, normal)
	velocity = _wall_run_velocity(delta)
	wall_run_started.emit(normal)
	_check_hotspot_contact(hit)
	return true


## Jump in the air near a wall (#259): kicks off it like a wall jump. A human
## who can still throw keeps Jump for the pass buttons, and one wall jump per
## flight: a kick-off cannot be chained into another.
func _try_air_wall_jump(turbo_held: bool) -> bool:
	if _wall_jump_airborne:
		return false
	if human_controlled and ball != null and is_instance_valid(ball) and ball.accepts_pass_input():
		return false
	var reach := wall_tuning.wall_assist_reach_m if turbo_held else wall_tuning.wall_reach_m
	var hit := _find_wall_near(velocity, _body_radius + reach)
	if hit.is_empty():
		last_wall_check = WallMoves.Check.NOT_A_WALL
		return false
	var normal := _flat_normal(hit["normal"])
	var collider: Object = hit["collider"]
	last_wall_check = wall_moves.check_air_wall_jump(Field.surface_of(collider),
			Field.allows_wall_moves(collider))
	if last_wall_check != WallMoves.Check.OK:
		return false
	velocity = wall_moves.air_wall_jump(velocity, normal)
	_start_wall_jump_flight()
	_check_hotspot_contact(hit)
	return true


## Drops a wall catch in progress (a hit, a takedown slide, the play ending): no
## catch climb to finish and no steering toward the pass.
func _end_wall_catch() -> void:
	_wall_catch_run = false
	_wall_catch_steer_s = 0.0


func _start_wall_jump_flight() -> void:
	_wall_catch_run = false  # a second Jump press ends a catch climb as a plain kick-off
	_wall_jump_airborne = true
	_assisted_wall_run = false
	_since_wall_jump_s = 0.0
	_hotspot_inside = false
	if movement.add_turbo(wall_tuning.wall_jump_turbo_refund) > 0.0:
		turbo_changed.emit(movement.turbo)
	wall_jumped.emit()


func _wall_run_step(jump_pressed: bool, delta: float) -> void:
	if _wall_catch_run:
		if not _pass_in_flight():
			_wall_catch_run = false
		elif wall_moves.should_spring_for_catch(incoming_ball.flight_time_left()):
			_spring_for_wall_catch()
			return
	var sprung := _assisted_wall_run and wall_moves.wall_run_time() >= wall_tuning.wall_assist_steps_s
	if jump_pressed or sprung:
		velocity = wall_moves.wall_jump()
		_start_wall_jump_flight()
		return
	var reach := wall_tuning.wall_assist_reach_m if _assisted_wall_run else wall_tuning.wall_reach_m
	if _wall_catch_run:
		# A catch climb may start as far from the wall as the catch range allows.
		reach = maxf(reach, wall_tuning.wall_catch_range_m)
	var hit := _cast_wall(-wall_moves.wall_normal, _body_radius + reach + WALL_RAY_MARGIN_M)
	var same_wall := not hit.is_empty() \
			and _flat_normal(hit["normal"]).dot(wall_moves.wall_normal) >= SAME_WALL_DOT \
			and Field.allows_wall_moves(hit["collider"])
	if not same_wall:
		_wall_catch_run = false
		velocity = wall_moves.lose_wall(velocity)
		velocity = wall_moves.air_step(velocity, delta)
		wall_run_ended.emit()
		_hotspot_inside = false
		return
	velocity = _wall_run_velocity(delta)
	_check_hotspot_contact(hit)
	if wall_moves.state == WallMoves.State.NONE:
		_wall_catch_run = false
		wall_run_ended.emit()


## Fires hotspot_hit when a wall contact point enters a hotspot span (issue
## #516). Only the transition in fires, so a run along the span signals once;
## the span is stamped on the wall segment, so no Field lookup is needed.
func _check_hotspot_contact(hit: Dictionary) -> void:
	if hit.is_empty():
		return
	var collider: Variant = hit.get("collider")
	var point := hit.get("position") as Vector3
	var touching := Field.allows_wall_moves(collider) and WallHotspot.contact_at(collider, point)
	if touching and not _hotspot_inside:
		hotspot_hit.emit(self)
	_hotspot_inside = touching


## The wall run's step, plus the pull onto the wall while an assisted run is
## still taking its quick steps.
func _wall_run_velocity(delta: float) -> Vector3:
	var pulling := _assisted_wall_run and wall_moves.wall_run_time() < wall_tuning.wall_assist_steps_s
	var v := wall_moves.wall_run_step(delta)
	return v - wall_moves.wall_normal * _wall_pull_mps if pulling else v


## The nearest wall within length of the chest: ahead along the run and to
## either side.
func _find_wall_near(run_velocity: Vector3, length: float) -> Dictionary:
	var flat := Vector3(run_velocity.x, 0.0, run_velocity.z)
	var forward := flat.normalized() if flat.length_squared() > 0.000001 else global_basis.z
	var side := forward.cross(Vector3.UP)
	var best := {}
	var best_d := INF
	for d: Vector3 in [forward, side, -side]:
		var hit := _cast_wall(d, length)
		if hit.is_empty():
			continue
		var dist := ((hit["position"] as Vector3) - _chest()).length()
		if dist < best_d:
			best_d = dist
			best = hit
	return best


## Ray from the chest along direction on the wall layers only.
func _cast_wall(direction: Vector3, length: float) -> Dictionary:
	if not is_inside_tree():
		return {}
	var from := _chest()
	var query := PhysicsRayQueryParameters3D.create(from, from + direction.normalized() * length,
			Field.WALL_COLLISION_MASK, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)


func _chest() -> Vector3:
	return global_position + Vector3.UP * _chest_height


func _bounce_off_fences(pushed: Vector3) -> void:
	var touching := false
	var hard_normal := Vector3.ZERO
	var hard_impact := 0.0
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var surface := Field.surface_of(hit.get_collider())
		if surface == Field.NOT_A_WALL:
			continue
		touching = true
		if surface != ArenaData.WallSurface.CHAINLINK:
			var wall_normal := _flat_normal(hit.get_normal())
			if -pushed.dot(wall_normal) > hard_impact:
				hard_impact = -pushed.dot(wall_normal)
				hard_normal = wall_normal
			continue
		var normal := _flat_normal(hit.get_normal())
		if not wall_moves.bounces_off_fence(pushed, normal):
			continue
		var bounced := wall_moves.fence_bounce(pushed, normal)
		velocity = Vector3(bounced.x, velocity.y, bounced.z)
		fence_bounced.emit(-pushed.dot(normal))
		if not _in_wall_contact:
			wall_impact.emit(-pushed.dot(normal), normal, true)
		_in_wall_contact = true
		return
	if touching and not _in_wall_contact and hard_impact > 0.0:
		wall_impact.emit(hard_impact, hard_normal, false)
	_in_wall_contact = touching


static func _flat_normal(n: Vector3) -> Vector3:
	var flat := Vector3(n.x, 0.0, n.z)
	return flat.normalized() if flat.length_squared() > 0.000001 else Vector3.ZERO


## Body radius and chest height from the capsule collision shape, so wall rays
## match whatever body the scene uses.
func _read_body_size() -> void:
	for child in get_children():
		var shape_node := child as CollisionShape3D
		if shape_node == null or not (shape_node.shape is CapsuleShape3D):
			continue
		var capsule := shape_node.shape as CapsuleShape3D
		_body_radius = capsule.radius
		_chest_height = shape_node.position.y
		return
