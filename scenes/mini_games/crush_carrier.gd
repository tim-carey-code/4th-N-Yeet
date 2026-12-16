# Crush the Carrier: a street free-for-all. One ball, no teams, no downs. The
# ball drops at midfield; whoever holds it scores every second and everyone
# else hunts him. A tackle pops the ball loose for the next man, and the hitter
# scores for the hit (more for a big hit, a heavy tier or a wall slam). Beating
# a tackle with a move scores for the carrier, double with the Style modifier.
# The round is timed; the best score wins.
#
# It runs in its own scene, not in Match, and reuses the game's real pieces:
# PlayerController bodies, Ball (fumble and recovery), Tackle (odds, hit tiers,
# lunges, moves), HumanTackle (the human's tackle buttons), MatchJuice and
# MatchSfx (hit-stop, shake, hit cam, sounds) and MatchCamera. It changes none
# of them: the Tackle stays "live" by re-arming the phase after every down.
# Numbers live in data/rules/crush_carrier_tuning.tres.
class_name CrushCarrier
extends Node3D

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const CAMERA_SCENE := preload("res://scenes/match/match_camera.tscn")
const PAUSE_SCENE := preload("res://scenes/match/hud/pause_menu.tscn")
const OPTIONS_SCENE := preload("res://scenes/menus/options_menu.tscn")
const MATCH_SETUP := preload("res://data/match/capsule_match.tres")
const DEFAULT_TUNING := preload("res://data/rules/crush_carrier_tuning.tres")
const MATCH_PLAYLIST := preload("res://data/audio/match_playlist.tres")
const EventsBus := preload("res://scripts/autoload/events.gd")
const MAIN_MENU_PATH := "res://scenes/menus/main_menu.tscn"
const SCENE_PATH := "res://scenes/mini_games/crush_carrier.tscn"
const Phase := MatchStateMachine.Phase
## The human is always player 0.
const HUMAN := 0

## Emitted once when the clock runs out, with the final scores.
signal round_finished(scores: Array[int])

@export var tuning: CrushCarrierTuning = DEFAULT_TUNING
@export var seed_value: int = 0
## Off in tests: no HUD, sounds, music, camera juice or pause menu.
@export var with_presentation := true
## Off in tests: the scene does not step itself; call step() by hand.
@export var auto_run := true

## Called instead of switching to the Main Menu (tests).
var main_menu_handler: Callable = Callable()

var events: EventsBus
var field: Field
var ball: Ball
var tackle: Tackle
var camera: MatchCamera
var juice: MatchJuice
var hud: CrushCarrierHud
var score: CrushCarrierScore
var bodies: Array[PlayerController] = []
var names: Array[String] = []
var colors: Array[Color] = []
var human_tackle := HumanTackle.new()

var time_left := 0.0
var finished := false

var _rng := RandomNumberGenerator.new()
var _arena: ArenaData
var _half_size := Vector2.ONE
var _focus: Marker3D
var _carrier_marker: Label3D
var _down_left: Array[float] = []
var _lock_left: Array[float] = []
var _cpu_tackle_left: Array[float] = []
var _cpu_move_left: Array[float] = []
var _respawn_left := -1.0
var _hit_tackler: Node3D = null
var _hit_tier := -1
var _hit_wall := false
var _escape_paid := false
var _rearm_pending := false
var _pause_menu: PauseMenu
var _options_menu: OptionsMenu
var _paused := false


func _ready() -> void:
	if tuning == null:
		tuning = DEFAULT_TUNING
	for e in tuning.validate():
		push_error("CrushCarrier: invalid tuning: %s" % e)
	_rng.seed = seed_value if seed_value != 0 else randi()
	_arena = MATCH_SETUP.arena
	_half_size = Vector2(_arena.total_width_m() / 2.0, _arena.total_length_m() / 2.0)
	events = EventsBus.new()
	events.name = "CrushEvents"
	add_child(events)
	_build()
	if not auto_run:
		# Tests step everything by hand, in one fixed order (see step()).
		ball.set_physics_process(false)
		ball.set_process(false)
		camera.set_physics_process(false)
		for body in bodies:
			body.set_physics_process(false)
	start_round()
	set_physics_process(auto_run)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_set_tree_paused(false)


func _physics_process(delta: float) -> void:
	step(delta)


# --- Building ---

func _build() -> void:
	field = Field.new()
	field.name = "Field"
	field.arena = _arena
	field.dressing_enabled = with_presentation
	field.props_enabled = with_presentation
	add_child(field)

	tackle = Tackle.new()
	tackle.name = "Tackle"
	tackle.events = events
	tackle.arena = _arena
	tackle.rng.seed = _rng.randi()
	tackle.fumble_rng.seed = _rng.randi()
	tackle.fumble_scatter_rng.seed = _rng.randi()
	add_child(tackle)
	tackle.tackle_attempted.connect(_on_tackle_attempted)
	tackle.tackle_resolved.connect(_on_tackle_resolved)
	tackle.hit_landed.connect(_on_hit_landed)
	tackle.wall_slam_tackle.connect(_on_wall_slam)
	tackle.carrier_down.connect(_on_carrier_down)
	tackle.knockout_drop.connect(_on_knockout_drop)
	tackle.forced_fumble.connect(_on_forced_fumble)
	tackle.move_beat_tackle.connect(func(c: Node3D, _t: Node3D, _m: int) -> void: _on_escape(c))
	tackle.tackler_hurdled.connect(func(c: Node3D, _t: Node3D) -> void: _on_escape(c))
	tackle.wall_iframes_beat_tackle.connect(func(c: Node3D, _t: Node3D) -> void: _on_escape(c))
	tackle.broken_tackle_contact.connect(func(c: Node3D, _t: Node3D, _a: bool) -> void: _on_escape(c))

	ball = BALL_SCENE.instantiate() as Ball
	ball.name = "Ball"
	ball.events = events
	ball.arena = _arena
	ball.rng.seed = _rng.randi()
	# Nobody throws in this mode: the ball ignores pass and lateral buttons.
	ball.human_team = -1
	ball.forward_passes_disabled = true
	add_child(ball)

	var teams: Array[TeamUniforms] = MATCH_SETUP.all_teams
	var count := tuning.player_count
	for i in count:
		var body := PLAYER_SCENE.instantiate() as PlayerController
		body.name = "Player%d" % (i + 1)
		body.jersey_slot_number = i + 1
		body.events = events
		body.tackle = tackle
		body.ball = ball
		body.human_controlled = i == HUMAN
		var catcher := BallCatcher.new()
		catcher.team = i
		body.add_child(catcher)
		add_child(body)
		var team: TeamUniforms = teams[i % teams.size()] if not teams.is_empty() else null
		var kit: UniformColors = team.home if team != null else null
		if kit != null:
			Gear.dress(body, kit, body.jersey_number())
		colors.append(kit.secondary if kit != null else Color.WHITE)
		names.append(String(tr(&"HUD_CRUSH_YOU")) if i == HUMAN
				else (team.team_name.to_upper() if team != null else "CPU %d" % i))
		if i == HUMAN:
			ControlRing.attach(body)
		else:
			_add_name_tag(body, names[i], colors[i])
		bodies.append(body)
	_down_left.resize(count)
	_lock_left.resize(count)
	_cpu_tackle_left.resize(count)
	_cpu_move_left.resize(count)

	_carrier_marker = Label3D.new()
	_carrier_marker.name = "CarrierMarker"
	_carrier_marker.text = "▼"
	_carrier_marker.font_size = 180
	_carrier_marker.outline_size = 24
	_carrier_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_carrier_marker.no_depth_test = true
	_carrier_marker.modulate = Color(1.0, 0.55, 0.1)
	_carrier_marker.visible = false
	add_child(_carrier_marker)

	_focus = Marker3D.new()
	_focus.name = "CameraFocus"
	add_child(_focus)
	camera = CAMERA_SCENE.instantiate() as MatchCamera
	camera.name = "Camera"
	add_child(camera)
	camera.setup(null, _arena, 1, _focus)
	camera.current = true
	bodies[HUMAN].input_camera = camera

	if with_presentation:
		_build_presentation()


func _add_name_tag(body: PlayerController, text: String, color: Color) -> void:
	var tag := Label3D.new()
	tag.name = "NameTag"
	tag.text = text
	tag.font_size = 80
	tag.outline_size = 16
	tag.modulate = color
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0.0, 2.45, 0.0)
	body.add_child(tag)


func _build_presentation() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HudLayer"
	add_child(layer)
	var flash := ColorRect.new()
	flash.name = "Flash"
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.visible = false
	layer.add_child(flash)
	var banner := BigPlayBanner.new()
	layer.add_child(banner)
	hud = CrushCarrierHud.new()
	hud.name = "CrushHud"
	layer.add_child(hud)
	hud.play_again_requested.connect(play_again, CONNECT_DEFERRED)
	hud.quit_requested.connect(return_to_main_menu)

	juice = MatchJuice.new()
	juice.name = "MatchJuice"
	juice.events = events
	juice.camera = camera
	juice.banner = banner
	juice.flash = flash
	add_child(juice)
	juice.bind_ball(ball)
	juice.bind_tackle(tackle)

	var sfx := MatchSfx.new()
	sfx.name = "MatchSfx"
	sfx.events = events
	add_child(sfx)
	sfx.bind_ball(ball)
	sfx.bind_tackle(tackle)
	for body in bodies:
		sfx.bind_player(body)
	var crowd := MatchCrowd.new()
	crowd.name = "MatchCrowd"
	crowd.events = events
	add_child(crowd)
	crowd.bind_ball(ball)
	crowd.bind_tackle(tackle)
	var music := PlaylistPlayer.new()
	music.name = "MatchMusic"
	music.playlist = MATCH_PLAYLIST
	add_child(music)

	var popups := WorldPopupFeed.new()
	popups.name = "WorldPopupFeed"
	add_child(popups)
	popups.bind(tackle, ball)

	var pause_layer := CanvasLayer.new()
	pause_layer.name = "PauseLayer"
	pause_layer.layer = 3
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_layer)
	_pause_menu = PAUSE_SCENE.instantiate() as PauseMenu
	pause_layer.add_child(_pause_menu)
	_pause_menu.show_stats(null)
	_pause_menu.toggle_requested.connect(toggle_pause)
	_pause_menu.resume_requested.connect(resume)
	_pause_menu.restart_requested.connect(play_again, CONNECT_DEFERRED)
	_pause_menu.quit_requested.connect(return_to_main_menu)
	_pause_menu.settings_requested.connect(_on_pause_settings)
	# Photo Mode and Instant Replay belong to a full match.
	var photo_btn := _pause_menu.get(&"_photo_btn") as Button
	if photo_btn != null:
		photo_btn.visible = false
	_options_menu = OPTIONS_SCENE.instantiate() as OptionsMenu
	pause_layer.add_child(_options_menu)
	_options_menu.closed.connect(func() -> void: _pause_menu.show_again())


# --- Round flow ---

## Puts everyone on a ring around midfield, clears the board and drops the ball.
func start_round() -> void:
	finished = false
	time_left = tuning.round_sec
	score = CrushCarrierScore.new(tuning, bodies.size())
	score.scored.connect(_on_scored)
	var count := bodies.size()
	for i in count:
		var body := bodies[i]
		var angle := TAU * float(i) / float(count) + PI / 2.0
		var spot := Vector3(cos(angle), 0.0, sin(angle)) * tuning.spawn_radius_m
		body.global_position = Vector3(spot.x, 0.1, spot.z)
		body.velocity = Vector3.ZERO
		body.movement.velocity = Vector3.ZERO
		body.move_command = Vector3.ZERO
		body.look_at(Vector3(0.0, body.global_position.y, 0.0), Vector3.UP, true)
		body.reset_physics_interpolation()
		body.refill_turbo()
		_down_left[i] = 0.0
		_lock_left[i] = 0.0
		_cpu_tackle_left[i] = _rng.randf_range(tuning.cpu_tackle_think_min_sec, tuning.cpu_tackle_think_max_sec)
		_cpu_move_left[i] = 0.0
		_set_pickup(i, true)
		var visual := _visual(body)
		if visual != null:
			visual.reset_tackle_motion()
	if hud != null:
		hud.bind(score, names, colors, HUMAN)
		hud.set_time_left(time_left)
	events.match_phase_changed.emit(Phase.PLAY_CALL, Phase.NONE, false)
	events.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	_drop_ball()
	if camera != null:
		_update_focus()
		camera.snap_to_target()


## One fixed step: CPU brains, the human's tackle buttons, timers, scoring.
func step(delta: float) -> void:
	if finished:
		return
	_rearm_if_needed()
	_tick_timers(delta)
	var carrier := carrier_index()
	score.set_carrier(carrier)
	score.advance_carry(delta)
	for i in bodies.size():
		if bodies[i].movement != null:
			bodies[i].movement.speed_scale = tuning.carrier_speed_scale if i == carrier else 1.0
	for i in bodies.size():
		if i == HUMAN:
			_human_step(delta, carrier)
		else:
			_cpu_step(i, delta, carrier)
		if tuning.turbo_refill_per_sec > 0.0 and i != carrier and bodies[i].movement != null:
			bodies[i].movement.turbo = minf(bodies[i].movement.turbo + tuning.turbo_refill_per_sec * delta, 1.0)
	_step_ball(delta)
	if not auto_run:
		for body in bodies:
			body.physics_step(delta)
		ball.advance(delta)
	_update_marker(carrier)
	if camera != null:
		_update_focus()
		if not auto_run:
			camera.step_camera(delta)
	if hud != null:
		hud.set_carrier(carrier)
		hud.set_time_left(time_left)
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		_finish()


## Index of the player holding the ball, or -1.
func carrier_index() -> int:
	if ball == null or ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		return -1
	return _index_of(ball.holder)


func is_down(i: int) -> bool:
	return i >= 0 and i < _down_left.size() and _down_left[i] > 0.0


func can_pick_up(i: int) -> bool:
	if i < 0 or i >= bodies.size():
		return false
	var catcher := bodies[i].get_catcher()
	return catcher != null and catcher.is_in_group(BallCatcher.GROUP)


func _finish() -> void:
	if finished:
		return
	finished = true
	for body in bodies:
		body.move_command = Vector3.ZERO
		body.turbo_command = false
		body.human_controlled = false
	events.match_phase_changed.emit(Phase.WHISTLE, Phase.LIVE, false)
	events.match_phase_changed.emit(Phase.GAME_END, Phase.WHISTLE, false)
	Engine.time_scale = 1.0
	if hud != null:
		hud.set_time_left(0.0)
		hud.show_summary(tuning.medal_key_for(score.scores[HUMAN]))
	round_finished.emit(score.scores.duplicate())


func play_again() -> void:
	_set_tree_paused(false)
	Engine.time_scale = 1.0
	if juice != null:
		juice.cancel_effects()
	if main_menu_handler.is_valid() or not is_inside_tree():
		start_round()
		return
	get_tree().change_scene_to_file.call_deferred(SCENE_PATH)


func return_to_main_menu() -> void:
	_set_tree_paused(false)
	Engine.time_scale = 1.0
	if juice != null:
		juice.cancel_effects()
	if main_menu_handler.is_valid():
		main_menu_handler.call()
		return
	if is_inside_tree():
		get_tree().change_scene_to_file.call_deferred(MAIN_MENU_PATH)


func toggle_pause() -> void:
	if finished:
		return
	if _paused:
		resume()
	else:
		_paused = true
		_set_tree_paused(true)
		if _pause_menu != null:
			_pause_menu.open(false, false)


func resume() -> void:
	_paused = false
	if _pause_menu != null:
		_pause_menu.close()
	_set_tree_paused(false)


func _on_pause_settings() -> void:
	_pause_menu.close()
	_options_menu.open()


func _set_tree_paused(on: bool) -> void:
	if is_inside_tree():
		get_tree().paused = on


# --- The ball ---

## Drops the ball loose at midfield from drop_height_m.
func _drop_ball() -> void:
	_respawn_left = -1.0
	ball.global_position = Vector3(0.0, tuning.drop_height_m, 0.0)
	ball.fumble(Vector3(_rng.randf_range(-0.5, 0.5), 0.0, _rng.randf_range(-0.5, 0.5)))


func _step_ball(delta: float) -> void:
	if ball.state == Ball.State.DEAD:
		# It left the arena: a fresh drop at midfield.
		if _respawn_left < 0.0:
			_respawn_left = tuning.respawn_delay_sec
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_rearm()
			_drop_ball()


## Pops the ball out of a downed carrier for everyone to chase.
func _pop_ball(carrier: Node3D) -> void:
	_rearm()
	if carrier_index() < 0 or carrier_index() != _index_of(carrier):
		return
	var angle := _rng.randf_range(0.0, TAU)
	var flat := _rng.randf_range(tuning.pop_flat_min_mps, tuning.pop_flat_max_mps)
	ball.fumble(Vector3(cos(angle) * flat, tuning.pop_up_mps, sin(angle) * flat))


## A down ends the Tackle's play; a fresh LIVE lets the next hit count.
func _rearm() -> void:
	_rearm_pending = false
	events.match_phase_changed.emit(Phase.LIVE, Phase.LIVE, false)


func _rearm_if_needed() -> void:
	if _rearm_pending:
		_rearm()


# --- Timers: downs and pickup locks ---

func _tick_timers(delta: float) -> void:
	for i in bodies.size():
		var body := bodies[i]
		if _down_left[i] > 0.0:
			_down_left[i] -= delta
			body.move_command = Vector3.ZERO
			body.turbo_command = false
			body.human_controlled = false
			if _down_left[i] <= 0.0:
				_down_left[i] = 0.0
				_get_up(i)
		if _lock_left[i] > 0.0:
			_lock_left[i] -= delta
			if _lock_left[i] <= 0.0:
				_lock_left[i] = 0.0
				_set_pickup(i, true)


func _knock_down(i: int, sec: float) -> void:
	if i < 0 or sec <= 0.0:
		return
	_down_left[i] = maxf(_down_left[i], sec)
	bodies[i].human_controlled = false


func _lock_pickup(i: int, sec: float) -> void:
	if i < 0 or sec <= 0.0:
		return
	_lock_left[i] = maxf(_lock_left[i], sec)
	_set_pickup(i, false)


func _set_pickup(i: int, on: bool) -> void:
	var catcher := bodies[i].get_catcher()
	if catcher == null:
		return
	if on and not catcher.is_in_group(BallCatcher.GROUP):
		catcher.add_to_group(BallCatcher.GROUP)
	elif not on and catcher.is_in_group(BallCatcher.GROUP):
		catcher.remove_from_group(BallCatcher.GROUP)


func _get_up(i: int) -> void:
	var body := bodies[i]
	var visual := _visual(body)
	if visual != null:
		visual.reset_tackle_motion()
	body.stop_tackle_slide()
	if i == HUMAN and not finished:
		body.human_controlled = true


# --- The human ---

func _human_step(delta: float, carrier: int) -> void:
	human_tackle.advance(delta)
	var me := bodies[HUMAN]
	if is_down(HUMAN) or finished:
		return
	me.human_controlled = true
	if carrier < 0 or carrier == HUMAN or is_down(carrier):
		return
	var action := _pressed_tackle_action()
	if action == &"":
		return
	_human_tackle(me, bodies[carrier], action)


## The tackle button pressed this frame: tackle, dive_tackle or strip, or "".
func _pressed_tackle_action() -> StringName:
	for action: StringName in [&"tackle", &"dive_tackle", &"strip"]:
		var name := InputService.action_name(0, action)
		if InputMap.has_action(name) and Input.is_action_just_pressed(name):
			return action
	return &""


## Same rules as a match: a lunge from range, a wrap in reach, turbo makes a
## big hit, strip swipes at the ball.
func _human_tackle(me: PlayerController, carrier: PlayerController, action: StringName) -> void:
	if me.is_in_tackle_lunge():
		return
	var defense := MATCH_SETUP.defense_ai
	var turbo := me.read_turbo_input()
	if action == &"strip":
		human_tackle.strip(me, carrier, tackle, defense)
		return
	if tackle.tuning != null and tackle.tuning.lunge_active_s > 0.0 and human_tackle.recover_s <= 0.0:
		var dist_yd := _flat_distance(me, carrier) / ArenaData.YARDS_TO_METERS
		if action == &"dive_tackle" or dist_yd > defense.wrap_range_yd:
			var attempt := Tackle.Attempt.DIVE if action == &"dive_tackle" \
					else (Tackle.Attempt.BIG_HIT if turbo else Tackle.Attempt.WRAP)
			if not me.tackle_lunge_missed.is_connected(_on_human_lunge_missed):
				me.tackle_lunge_missed.connect(_on_human_lunge_missed)
			me.start_tackle_lunge(carrier.global_position - me.global_position, carrier, tackle,
					defense, attempt)
			return
	human_tackle.attempt(me, carrier, tackle, defense, action == &"dive_tackle", turbo)


func _on_human_lunge_missed(attempt: int, tackle_node: Tackle, defense_tuning: DefenseAITuning) -> void:
	human_tackle.apply_lunge_miss_cooldown(attempt, tackle_node, defense_tuning)


# --- CPU players ---

func _cpu_step(i: int, delta: float, carrier: int) -> void:
	var body := bodies[i]
	body.juke_command = 0
	body.spin_command = false
	body.stiff_arm_command = false
	body.jump_command = false
	body.style_command = false
	if is_down(i) or finished:
		body.move_command = Vector3.ZERO
		body.turbo_command = false
		return
	if carrier == i:
		_cpu_carry(i, delta)
	elif carrier >= 0:
		_cpu_hunt(i, delta, carrier)
	else:
		# Loose ball: everyone who may pick it up races for it.
		var target := ball.global_position
		body.move_command = CrushCarrierBrain.direction_to(body.global_position, target) \
				if can_pick_up(i) else Vector3.ZERO
		body.turbo_command = can_pick_up(i)


func _cpu_hunt(i: int, delta: float, carrier: int) -> void:
	var body := bodies[i]
	var target := bodies[carrier]
	if is_down(carrier):
		# He is going down anyway: hang close for the loose ball.
		body.move_command = CrushCarrierBrain.direction_to(body.global_position, target.global_position) * 0.5
		body.turbo_command = false
		return
	var lead := CrushCarrierBrain.lead_for(_flat_distance(body, target), tuning.cpu_lead_per_m,
			tuning.cpu_lead_max_sec)
	var aim := CrushCarrierBrain.chase_point(target.global_position, target.velocity, lead)
	aim = CrushCarrierBrain.flank_point(aim, target.velocity, body.global_position, _flank_slot(i, carrier),
			tuning.cpu_flank_width_m, _flat_distance(body, target), tuning.cpu_flank_close_m)
	body.move_command = CrushCarrierBrain.direction_to(body.global_position, aim)
	body.turbo_command = _flat_distance(body, target) <= tuning.cpu_hunter_turbo_range_m
	_cpu_tackle_left[i] -= delta
	if _cpu_tackle_left[i] > 0.0 or body.is_in_tackle_lunge() or score.held_sec < tuning.cpu_pickup_grace_sec:
		return
	_cpu_tackle_left[i] = _rng.randf_range(tuning.cpu_tackle_think_min_sec, tuning.cpu_tackle_think_max_sec)
	var dist := _flat_distance(body, target)
	var reach := tuning.cpu_lunge_range_m
	var t := tackle.tuning
	if t != null:
		reach = minf(reach, CrushCarrierBrain.lunge_reach(body.global_position, target.global_position,
				target.velocity, t.lunge_speed_mps, t.lunge_windup_s + t.lunge_active_s, t.lunge_reach_m))
	if dist > reach:
		return
	var roll := _rng.randf()
	var attempt := Tackle.Attempt.WRAP
	if roll < tuning.cpu_dive_chance:
		attempt = Tackle.Attempt.DIVE
	elif roll < tuning.cpu_dive_chance + tuning.cpu_big_hit_chance and body.get_turbo() > 0.1:
		attempt = Tackle.Attempt.BIG_HIT
	body.start_tackle_lunge(target.global_position - body.global_position, target, tackle,
			MATCH_SETUP.defense_ai, attempt)


## Spreads the hunters across -1..1 (the carrier and the human are skipped).
func _flank_slot(i: int, carrier: int) -> float:
	var order := 0
	var count := 0
	for j in bodies.size():
		if j == carrier or j == HUMAN:
			continue
		if j == i:
			order = count
		count += 1
	if count <= 1:
		return 0.0
	return lerpf(-1.0, 1.0, float(order) / float(count - 1))


func _cpu_carry(i: int, delta: float) -> void:
	var body := bodies[i]
	var hunters: Array[Vector3] = []
	var hunter_bodies: Array[PlayerController] = []
	for j in bodies.size():
		if j != i and not is_down(j):
			hunters.append(bodies[j].global_position)
			hunter_bodies.append(bodies[j])
	body.move_command = CrushCarrierBrain.flee_direction(body.global_position, hunters, _half_size,
			tuning.cpu_wall_margin_m)
	var near := CrushCarrierBrain.nearest(body.global_position, hunters)
	var near_d: float = near["distance"]
	body.turbo_command = near_d <= tuning.cpu_turbo_range_m
	_cpu_move_left[i] -= delta
	if _cpu_move_left[i] > 0.0 or int(near["index"]) < 0 or near_d > tuning.cpu_move_range_m:
		return
	_cpu_move_left[i] = tuning.cpu_move_think_sec
	if _rng.randf() >= tuning.cpu_move_chance:
		return
	var hunter := hunter_bodies[int(near["index"])]
	var diving := hunter.is_lunging() and hunter.lunge_attempt() == Tackle.Attempt.DIVE
	var move := CrushCarrierBrain.pick_move(body.global_position, body.velocity, hunter.global_position,
			diving, _rng.randf())
	body.style_command = _rng.randf() < tuning.cpu_style_chance
	match move:
		CrushCarrierBrain.Move.JUKE_LEFT:
			body.juke_command = -1
		CrushCarrierBrain.Move.JUKE_RIGHT:
			body.juke_command = 1
		CrushCarrierBrain.Move.SPIN:
			body.spin_command = true
		CrushCarrierBrain.Move.STIFF_ARM:
			body.stiff_arm_command = true
		CrushCarrierBrain.Move.HURDLE:
			body.jump_command = true


# --- Hits and scoring ---

func _on_tackle_attempted(_carrier: Node3D, tackler: Node3D, _attempt: int) -> void:
	_hit_tackler = tackler
	_hit_tier = -1
	_hit_wall = false
	_escape_paid = false


func _on_tackle_resolved(_carrier: Node3D, tackler: Node3D, _outcome: int) -> void:
	_hit_tackler = tackler


func _on_hit_landed(_carrier: Node3D, _tackler: Node3D, _outcome: int, tier: int, _closing: float) -> void:
	_hit_tier = tier


func _on_wall_slam(_carrier: Node3D, _tackler: Node3D, _wall: int) -> void:
	_hit_wall = true


func _on_carrier_down(carrier: Node3D, outcome: int) -> void:
	var c := _index_of(carrier)
	var t := _index_of(_hit_tackler)
	score.record_down(t, outcome, _hit_tier, _hit_wall)
	_knock_down(c, tuning.carrier_down_sec)
	_lock_pickup(c, tuning.carrier_pickup_lock_sec)
	if outcome == Tackle.Outcome.WRAP or outcome == Tackle.Outcome.WALL_PIN:
		_knock_down(t, tuning.tackler_down_sec)
	_lock_pickup(t, tuning.tackler_pickup_lock_sec)
	_rearm_pending = true
	_pop_ball.call_deferred(carrier)


## A big hit on a just-caught carrier knocks the ball out without a down.
func _on_knockout_drop(carrier: Node3D, tackler: Node3D) -> void:
	var c := _index_of(carrier)
	var t := _index_of(tackler)
	score.record_down(t, Tackle.Outcome.BIG_HIT, _hit_tier, _hit_wall)
	_knock_down(c, tuning.carrier_down_sec)
	_lock_pickup(c, tuning.carrier_pickup_lock_sec)
	_lock_pickup(t, tuning.tackler_pickup_lock_sec)
	_rearm_pending = true
	_pop_ball.call_deferred(carrier)


func _on_forced_fumble(carrier: Node3D, tackler: Node3D, velocity: Vector3) -> void:
	var c := _index_of(carrier)
	var t := _index_of(tackler)
	score.record_forced_fumble(t)
	_lock_pickup(c, tuning.carrier_pickup_lock_sec)
	_lock_pickup(t, tuning.tackler_pickup_lock_sec)
	if c >= 0 and carrier_index() == c:
		ball.fumble(velocity)


func _on_escape(carrier: Node3D) -> void:
	if _escape_paid:
		return
	var c := _index_of(carrier)
	if c < 0 or c != carrier_index():
		return
	_escape_paid = true
	var body := bodies[c]
	var style := body.carrier_moves != null and body.carrier_moves.is_in_style_move() \
			or body.is_style_running()
	score.record_beat_tackle(c, style)


func _on_scored(player: int, points: int, reason_key: StringName) -> void:
	if hud == null:
		return
	var who := names[player]
	var text := "+%d %s" % [points, String(tr(reason_key))]
	if player != HUMAN:
		text = "%s  %s" % [who, text]
	hud.push_feed(text, colors[player] if player != HUMAN else Color(1.0, 0.85, 0.2))


# --- Camera and markers ---

## The camera follows the human, leaning toward the ball so the action stays in shot.
func _update_focus() -> void:
	var me := bodies[HUMAN].global_position
	var target := ball.global_position
	var carrier := carrier_index()
	if carrier >= 0:
		target = bodies[carrier].global_position
	var lean := (target - me) * 0.35
	lean.y = 0.0
	if lean.length() > 8.0:
		lean = lean.normalized() * 8.0
	_focus.global_position = Vector3(me.x + lean.x, 0.0, me.z + lean.z)


func _update_marker(carrier: int) -> void:
	if _carrier_marker == null:
		return
	_carrier_marker.visible = carrier >= 0 and carrier != HUMAN
	if _carrier_marker.visible:
		_carrier_marker.global_position = bodies[carrier].global_position + Vector3(0.0, 3.0, 0.0)


# --- Helpers ---

func _index_of(node: Variant) -> int:
	if node == null or not is_instance_valid(node):
		return -1
	var n := node as Node
	for i in bodies.size():
		if bodies[i] == n or (n != null and n.get_parent() == bodies[i]):
			return i
	return -1


func _visual(body: PlayerController) -> PlayerVisual:
	return body.get_node_or_null(^"Visual") as PlayerVisual


static func _flat_distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
