# The match scene (issue #96, Piece D of #28): every match system wired into one
# CPU-vs-CPU game that plays from the first drive to GAME_END.
#
# Built in code from a MatchSetup (data/match/capsule_match.tres) so team size,
# rules and playbooks all come from data: the Field, the Ball, the
# MatchStateMachine with its MatchClock, MatchRules, the live Tackle node,
# IncomingPassWiring (#83), one AIOffenseDriver and one AIDefenseDriver per team
# (#72, #91), the HUD (#27), a placeholder camera and players_on_field capsule
# players per team, each with a BallCatcher.
#
# Field frame: team 0 defends the home goal line (field yard 0, world -Z) and
# attacks +Z for the whole game; team 1 the other way. (Guess: the GDD does not
# say whether teams change ends; flagged for the game designer.)
#
# Each play:
# - PLAY_CALL: both Coach AIs call a play (and, after a touchdown, the try type).
#   The bodies line up on their formations at the line of scrimmage MatchRules
#   gives (a try: the GDD's run or pass try spot), the drivers of the team with
#   the ball and the team without are set up, and the play calls are locked.
# - PRE_SNAP: after setup.pre_snap_s, the ball is snapped.
# - LIVE: the drivers play it out. A carrier who crosses the goal line his team
#   attacks is whistled down there (a score); a play longer than
#   setup.max_play_s is whistled where the ball is.
# - WHISTLE: the ball is spotted for MatchRules (Events.match_ball_spotted):
#   where the carrier went down, or the line of scrimmage after an incomplete
#   pass or a throw-away.
# - QUARTER_END / HALF_END: after setup.period_break_s, play goes on.
#
# Tries: the rules own the spot and points (MatchRules, #109). The coach's pick
# goes to rules.choose_try(); a run try turns forward passes off on the Ball and
# a caught pass is reported to the rules for the pass try.
#
# Tests set auto_run = false before adding the scene and call step(delta),
# which advances every system in a fixed order instead of the engine's frames.
class_name Match
extends Node3D

## The game is over (GAME_END). Final points for each team.
signal finished(score_0: int, score_1: int)

const EventsBus := preload("res://scripts/autoload/events.gd")
const DEFAULT_SETUP := preload("res://data/match/capsule_match.tres")
const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const HUD_SCENE := preload("res://scenes/match/hud/hud.tscn")
const TEAM_COUNT := 2
const Phase := MatchStateMachine.Phase

@export var setup: MatchSetup = DEFAULT_SETUP
## Start the game as soon as the scene is ready.
@export var auto_start := true
## False: nothing moves on engine frames; call step(delta) (tests).
@export var auto_run := true
## Set above 0 to use this quarter length (the game length option, and tests).
@export var quarter_length_override_sec := 0.0
## Seed for the Coach AIs, the ball and tackles (repeatable games).
@export var seed_value := 1
## Build the HUD (tests leave it out).
@export var with_hud := true

## The bus to use. Null means the Events autoload; tests pass their own.
var events: EventsBus = null

var field: Field
var ball: Ball
var state_machine: MatchStateMachine
var clock: MatchClock
var rules: MatchRules
var tackle: Tackle
var pass_wiring: IncomingPassWiring
var camera: Camera3D
var hud: Hud
var offense_drivers: Array[AIOffenseDriver] = []
var defense_drivers: Array[AIDefenseDriver] = []
var coaches: Array[CoachAI] = []
## Each team's bodies, in formation slot order.
var rosters: Array = []
## The plays called for the play now running.
var offense_play: Play
var defense_play: Play
## What the offense's coach saw when calling the play now running.
var offense_situation: CoachSituation
## Team with the ball at the snap, and where the line of scrimmage is (field yards).
var offense_team := 0
var los_field_yd := 0.0
## Plays run so far (snaps).
var plays_run := 0

var _rng := RandomNumberGenerator.new()
var _phase: int = Phase.NONE
var _is_try := false
var _phase_time := 0.0
var _calls_pending := false
var _spot_pending := false
var _incomplete := false
## A forward pass was still in the air when the play was whistled.
var _whistled_in_flight := false
var _connected_bus: EventsBus = null


## Quarter length to play: the export if set, else the player's game length
## option (gameplay/quarter_minutes, 2 to 5 minutes; issue #60). A match stepped
## by hand (auto_run off, tests) always uses the rules' length.
func _quarter_length_sec() -> float:
	if quarter_length_override_sec > 0.0 or not auto_run:
		return quarter_length_override_sec
	var settings := get_node_or_null(^"/root/GameSettings")
	if settings == null or not settings.has_setting(&"gameplay", &"quarter_minutes"):
		return 0.0
	return float(settings.get_value(&"gameplay", &"quarter_minutes")) * 60.0


func _ready() -> void:
	for e in setup.validate():
		push_error("Match: invalid match setup: %s" % e)
	_rng.seed = seed_value
	_build()
	if auto_start:
		start.call_deferred()


func _exit_tree() -> void:
	if _connected_bus != null:
		_connected_bus.match_phase_changed.disconnect(_on_phase_changed)
		_connected_bus = null


## Starts the game: the first play call.
func start() -> bool:
	return state_machine.start_match()


func _physics_process(delta: float) -> void:
	if auto_run:
		_tick(delta)


## One fixed step of the whole match, for tests (auto_run = false): AI, bodies,
## ball, clock, then the match flow.
func step(delta: float) -> void:
	for d in offense_drivers:
		d.step(delta)
	for d in defense_drivers:
		d.step(delta)
	for roster: Array in rosters:
		for body: PlayerController in roster:
			body.physics_step(delta)
	ball.advance(delta)
	clock.advance(delta)
	_tick(delta)


func get_phase() -> int:
	return _phase


## A team's attack direction along the field (+1 toward the away goal line).
static func attack_dir_of(team: int) -> int:
	return 1 if team == 0 else -1


## Field yards (from the home goal line) to yards from team's own goal line.
func to_team_yd(field_y: float, team: int) -> float:
	return field_y if attack_dir_of(team) == 1 else setup.arena.field_length_yd - field_y


## Yards from team's own goal line to field yards.
func to_field_yd(team_y: float, team: int) -> float:
	return team_y if attack_dir_of(team) == 1 else setup.arena.field_length_yd - team_y


# --- Building ---

func _build() -> void:
	var bus := _bus()
	field = Field.new()
	field.name = "Field"
	field.arena = setup.arena
	add_child(field)

	ball = BALL_SCENE.instantiate() as Ball
	ball.name = "Ball"
	ball.events = events
	ball.rng.seed = seed_value
	ball.human_team = -1
	add_child(ball)

	clock = MatchClock.new()
	clock.name = "Clock"
	clock.events = events
	clock.rules = setup.rules
	clock.quarter_length_override_sec = _quarter_length_sec()
	clock.auto_advance = auto_run
	add_child(clock)

	state_machine = MatchStateMachine.new()
	state_machine.name = "StateMachine"
	state_machine.events = events
	state_machine.clock = clock
	add_child(state_machine)

	rules = MatchRules.new()
	rules.name = "Rules"
	rules.events = events
	rules.rules = setup.rules
	rules.arena = setup.arena
	add_child(rules)
	# A caught forward pass counts toward a pass try.
	ball.caught.connect(func(_catcher: BallCatcher) -> void: rules.report_forward_pass_completed())

	tackle = Tackle.new()
	tackle.name = "Tackle"
	tackle.events = events
	tackle.rng.seed = seed_value * 31 + 7
	add_child(tackle)

	pass_wiring = IncomingPassWiring.new()
	pass_wiring.name = "IncomingPassWiring"
	pass_wiring.events = events
	pass_wiring.ball = ball
	add_child(pass_wiring)

	rosters.clear()
	for team in TEAM_COUNT:
		var roster: Array[PlayerController] = []
		for i in setup.team_config.players_on_field:
			var body := PLAYER_SCENE.instantiate() as PlayerController
			body.name = "Team%dPlayer%d" % [team, i + 1]
			body.events = events
			body.human_controlled = false
			var catcher := BallCatcher.new()
			catcher.team = team
			body.add_child(catcher)
			add_child(body)
			_paint(body, setup.team_colors[team] if team < setup.team_colors.size() else Color.WHITE)
			roster.append(body)
		rosters.append(roster)

		var od := AIOffenseDriver.new()
		od.name = "Team%dOffenseAI" % team
		od.events = events
		add_child(od)
		offense_drivers.append(od)
		var dd := AIDefenseDriver.new()
		dd.name = "Team%dDefenseAI" % team
		dd.events = events
		add_child(dd)
		defense_drivers.append(dd)
		coaches.append(CoachAI.new(setup.coach_ai))

	camera = Camera3D.new()
	camera.name = "Camera"
	add_child(camera)
	camera.current = true
	_aim_camera(Vector3.ZERO)

	if with_hud:
		hud = HUD_SCENE.instantiate() as Hud
		hud.setup(events, clock, ball, camera, setup.arena)
		add_child(hud)

	if not auto_run:
		for n: Node in [ball, clock] + offense_drivers + defense_drivers:
			n.set_physics_process(false)
			n.set_process(false)
		for roster: Array in rosters:
			for body: PlayerController in roster:
				body.set_physics_process(false)

	_connected_bus = bus
	bus.match_phase_changed.connect(_on_phase_changed)
	ball.incomplete.connect(func() -> void: _incomplete = true)


func _paint(body: PlayerController, color: Color) -> void:
	var mesh := body.get_node_or_null(^"Mesh") as MeshInstance3D
	if mesh == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat


# --- Match flow ---

func _on_phase_changed(phase: int, _previous: int, is_try: bool) -> void:
	_phase = phase
	_is_try = is_try
	_phase_time = 0.0
	match phase:
		Phase.PLAY_CALL:
			_calls_pending = true
		Phase.LIVE:
			plays_run += 1
			_incomplete = false
			_whistled_in_flight = false
		Phase.WHISTLE:
			_spot_pending = true
		Phase.GAME_END:
			for d in offense_drivers:
				d.deactivate()
			for d in defense_drivers:
				d.deactivate()
			finished.emit(rules.get_score(0), rules.get_score(1))


func _tick(delta: float) -> void:
	_phase_time += delta
	match _phase:
		Phase.PLAY_CALL:
			if _calls_pending:
				_calls_pending = false
				_call_plays()
		Phase.PRE_SNAP:
			if _phase_time >= setup.pre_snap_s:
				state_machine.snap_ball()
		Phase.LIVE:
			if _carrier_scored() or _phase_time >= setup.max_play_s:
				# The Ball drops a flying pass as soon as the match leaves LIVE,
				# so note it before the whistle.
				_whistled_in_flight = ball.state == Ball.State.IN_FLIGHT
				_bus().match_play_ended.emit()
		Phase.WHISTLE:
			if _spot_pending:
				_spot_pending = false
				_spot()
		Phase.QUARTER_END, Phase.HALF_END:
			if _phase_time >= setup.period_break_s:
				state_machine.continue_match()
	_follow_camera()


## Both coaches call, the teams line up and the drivers get the play.
func _call_plays() -> void:
	offense_team = rules.get_offense()
	var defense_team := 1 - offense_team
	var off_coach: CoachAI = coaches[offense_team]
	var def_coach: CoachAI = coaches[defense_team]
	if _is_try:
		# The coach picks the try from the run try spot, where the rules put the
		# ball until a try is chosen. Run tries disable the forward pass.
		var choice := off_coach.pick_try_type(_situation(offense_team, rules.get_spot_yd()), _rng)
		rules.choose_try(MatchRules.TryKind.PASS if choice == CoachAI.TryChoice.PASS else MatchRules.TryKind.RUN)
	ball.forward_passes_disabled = _is_try and rules.get_try_kind() == MatchRules.TryKind.RUN
	var los_team_yd := rules.get_spot_yd()
	offense_situation = _situation(offense_team, los_team_yd)
	offense_situation.run_try = ball.forward_passes_disabled
	offense_play = off_coach.pick_play(setup.offense_playbook, offense_situation, _rng)
	defense_play = def_coach.pick_play(setup.defense_playbook, _situation(offense_team, los_team_yd, true), _rng)
	def_coach.record_opponent_call(offense_play)
	off_coach.record_opponent_call(defense_play)
	los_field_yd = to_field_yd(los_team_yd, offense_team)
	var dir := attack_dir_of(offense_team)

	var off_bodies := _line_up(offense_team, offense_play, dir)
	var def_bodies := _line_up(defense_team, defense_play, -dir)
	var od := offense_drivers[offense_team]
	var dd := defense_drivers[defense_team]
	var seed_now := seed_value * 1000 + plays_run
	offense_drivers[defense_team].deactivate(ball, defense_team)
	defense_drivers[offense_team].deactivate()
	od.setup(offense_play, setup.arena, setup.offense_ai, ball, off_bodies, offense_team,
			los_field_yd, dir, 0.0, seed_now)
	dd.setup(defense_play, setup.arena, setup.defense_ai, ball, def_bodies, off_bodies,
			offense_play, defense_team, los_field_yd, dir, tackle, 0.0, seed_now + 1, od)
	_aim_camera(LiveBallPort.yd_to_world(Vector2(0.0, los_field_yd), setup.arena))
	state_machine.lock_play_calls()


## Puts a team's bodies on the play's formation spots and returns them by role.
func _line_up(team: int, play: Play, dir: int) -> Dictionary[StringName, PlayerController]:
	var out: Dictionary[StringName, PlayerController] = {}
	var roster: Array = rosters[team]
	var i := 0
	for slot: FormationSlot in play.formation.slots:
		if i >= roster.size():
			break
		var body: PlayerController = roster[i]
		i += 1
		body.global_position = LiveBallPort.yd_to_world(
				Formation.to_field(slot.offset_yd, los_field_yd, dir, 0.0), setup.arena)
		body.velocity = Vector3.ZERO
		body.movement.velocity = Vector3.ZERO
		body.move_command = Vector3.ZERO
		body.rotation.y = 0.0 if dir == 1 else PI
		out[slot.role] = body
	return out


## What the coach sees, with the ball at los_team_yd (from the offense's own
## goal line). for_defense: from the defending team's side. On a try it is
## 1st and goal from the try spot.
func _situation(team_with_ball: int, los_team_yd: float, for_defense := false) -> CoachSituation:
	var sit := CoachSituation.new()
	var to_goal := setup.arena.field_length_yd - los_team_yd
	sit.down = 1 if _is_try else rules.get_down()
	sit.yards_to_go = to_goal if _is_try else rules.get_yards_to_go()
	sit.yards_from_own_goal = los_team_yd
	sit.yards_to_goal = to_goal
	var us := 1 - team_with_ball if for_defense else team_with_ball
	sit.score_diff = rules.get_score(us) - rules.get_score(1 - us)
	sit.time_remaining_s = clock.get_game_clock_sec()
	sit.quarter = clock.get_quarter()
	sit.is_try = _is_try
	return sit


## True when the ball carrier is in the end zone his team attacks.
func _carrier_scored() -> bool:
	if ball.state != Ball.State.HELD or ball.holder == null:
		return false
	var y := LiveBallPort.world_to_yd(ball.holder.global_position, setup.arena).y
	var team := ball.holding_team()
	return to_team_yd(y, team) >= setup.arena.field_length_yd


## Spots the ball for MatchRules, in yards from the offense's own goal line.
## An incomplete pass, a throw-away, or a pass still in the air at the whistle
## (max_play_s) goes back to the line of scrimmage.
func _spot() -> void:
	var los_team_yd := to_team_yd(los_field_yd, offense_team)
	var spot := los_team_yd
	var defense_has_ball := false
	var oc := offense_drivers[offense_team].coordinator
	var thrown_away := oc != null and oc.status == OffenseCoordinator.PlayStatus.THROW_AWAY
	if not _incomplete and not thrown_away and not _whistled_in_flight:
		var at: Vector3 = ball.holder.global_position if ball.holder != null and is_instance_valid(ball.holder) \
				else ball.global_position
		spot = to_team_yd(LiveBallPort.world_to_yd(at, setup.arena).y, offense_team)
		defense_has_ball = ball.holder != null and ball.holding_team() != offense_team
	_bus().match_ball_spotted.emit(spot, defense_has_ball)


# --- Placeholder camera (MatchCamera, #86, replaces it) ---

func _follow_camera() -> void:
	if camera == null:
		return
	var target := ball.holder.global_position if ball.holder != null and is_instance_valid(ball.holder) \
			else ball.global_position
	_aim_camera(target)


func _aim_camera(target: Vector3) -> void:
	var dir := attack_dir_of(offense_team)
	var flat := Vector3(target.x, 0.0, target.z)
	camera.position = flat + Vector3(0.0, setup.camera_height_m, -setup.camera_back_m * dir)
	camera.look_at(flat, Vector3.UP)


func _bus() -> EventsBus:
	return events if events != null else Events
