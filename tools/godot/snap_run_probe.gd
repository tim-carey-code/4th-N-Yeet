# Snap-and-run probe: how often can a human QB take the snap and score by
# running alone against the CPU defense? A scripted "cheesy human" plays the QB
# through the real match scene (Practice mode, fixed spot, real walls, real
# tackles, real input actions) while the CPU defense plays as it would against
# Tim. Each trial is one snap; the defense's play is the Coach AI's pick.
#
# Strategies (the bot's style; all hold Turbo the whole way):
# - straight: run at the goal line, bend away from the nearest defender ahead.
# - moves:    straight, plus a spin or juke when a defender is about to hit.
# - wall:     moves, plus run to a sideline wall, wall run and wall jump off it
#             when a defender closes.
#
# Run (Godot on PATH, project imported):
#   godot --headless --fixed-fps 60 --path . res://tools/godot/snap_run_probe.tscn \
#       -- --trials 40 --difficulty pro --strategies straight,moves,wall --out /tmp/probe.json
# Prints one line per strategy: TD rate, average yards, how plays ended.
# A bot, not a person: treat the numbers as a before/after gauge, not a promise.
extends Node

const MATCH_SCENE := "res://scenes/match/match.tscn"
const PRACTICE := "res://data/rules/mode_practice.tres"
## Offense plays the bot calls (pass plays: the QB keeps the ball at the snap).
const PLAYS := ["res://data/plays/offense/four_verts.tres", "res://data/plays/offense/slant_flat.tres"]
const HUMAN_TEAM := 0


class Bot:
	extends Node

	var m: Match
	var strategy := "straight"
	var plays: Array[Play] = []
	var trials_left := 0
	var results: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	var verbose := false

	var _trial := 0
	var _phase_was := -1
	var _live_frames := 0
	var _reset_next := false
	var _press: Dictionary = {}
	var _move_cool := 0.0
	var _wall_s := 0.0
	var _max_y := -INF
	var _moves := 0
	var _wall_jumps := 0
	var _wall_side := 0.0
	var _ended := false
	var _contests := 0
	var _broken := 0
	var _lunge_misses := 0
	var _hooked := false

	func _ready() -> void:
		process_physics_priority = -100

	func _physics_process(delta: float) -> void:
		if _ended:
			return
		if not _hooked and m.tackle != null:
			_hooked = true
			m.tackle.tackle_resolved.connect(func(_c: Node3D, _t: Node3D, o: int) -> void:
				if m.get_phase() == MatchStateMachine.Phase.LIVE:
					_contests += 1
					if o == Tackle.Outcome.BROKEN_TACKLE or o == Tackle.Outcome.STUMBLE:
						_broken += 1)
			for body: PlayerController in m.rosters[1 - HUMAN_TEAM]:
				body.tackle_lunge_missed.connect(func(_a: int, _n: Tackle, _d: DefenseAITuning) -> void:
					_lunge_misses += 1)
		_release_pulses()
		var phase := m.get_phase()
		if verbose and phase != _phase_was:
			print("probe frame %d phase %d -> %d" % [Engine.get_physics_frames(), _phase_was, phase])
		if _reset_next:
			_reset_next = false
			_release_all()
			if trials_left <= 0:
				_ended = true
				return
			m.practice_reset_play(false)
			return
		if phase == MatchStateMachine.Phase.PLAY_CALL and m._human_calling:
			m._on_play_selected(plays[_trial % plays.size()], false, -1)
		elif phase == MatchStateMachine.Phase.PRE_SNAP:
			_start_trial_state()
			if Engine.get_physics_frames() % 4 == 0:
				_pulse(&"snap")
		elif phase == MatchStateMachine.Phase.LIVE:
			_live_frames += 1
			_drive(delta)
		if _phase_was == MatchStateMachine.Phase.LIVE and phase != MatchStateMachine.Phase.LIVE:
			_finish_trial()
		_phase_was = phase

	func _start_trial_state() -> void:
		_live_frames = 0
		_max_y = -INF
		_moves = 0
		_wall_jumps = 0
		_wall_s = 0.0
		_move_cool = 0.0
		_wall_side = signf(rng.randf() - 0.5)
		_contests = 0
		_broken = 0
		_lunge_misses = 0

	func _finish_trial() -> void:
		var arena := m.setup.arena
		var los := m.los_field_yd
		var td := _max_y >= arena.field_length_yd
		results.append({"td": td, "yards": maxf(_max_y, los) - los, "moves": _moves,
				"wall_jumps": _wall_jumps, "contests": _contests, "broken": _broken,
				"lunge_misses": _lunge_misses, "live_s": _live_frames / 60.0,
				"defense": m.defense_play.resource_path.get_file().get_basename() if m.defense_play else ""})
		trials_left -= 1
		_trial += 1
		_reset_next = true

	## One frame of the cheesy human.
	func _drive(delta: float) -> void:
		var ball := m.ball
		var me := m.human_control.current if m.human_control != null else null
		if me == null or ball.holder == null or ball.holding_team() != HUMAN_TEAM:
			_set_stick(Vector3.ZERO, null)
			return
		var arena := m.setup.arena
		var pos := me.global_position
		var at_yd := LiveBallPort.world_to_yd(pos, arena)
		_max_y = maxf(_max_y, at_yd.y)
		var fwd := Vector3(0, 0, 1)  # team 0 attacks +Z
		# The nearest defender ahead and how fast he closes.
		var threat: PlayerController = null
		var threat_d := INF
		for body: PlayerController in m.rosters[1 - HUMAN_TEAM]:
			var to := body.global_position - pos
			to.y = 0.0
			if to.dot(fwd) < -1.0:
				continue
			if to.length() < threat_d:
				threat_d = to.length()
				threat = body
		var dir := fwd
		if threat != null and threat_d < 9.0:
			var to_t := threat.global_position - pos
			to_t.y = 0.0
			var side := signf(-to_t.x) if absf(to_t.x) > 0.2 else (1.0 if rng.randf() < 0.5 else -1.0)
			var bend := clampf(1.0 - threat_d / 9.0, 0.0, 1.0) * 1.4
			dir = (fwd + Vector3(side * bend, 0, 0)).normalized()
		var half_w := arena.field_width_yd * 0.5 * ArenaData.YARDS_TO_METERS
		if strategy == "wall":
			# Head for one sideline, then ride it.
			var wall_x := _wall_side * half_w
			var gap := absf(wall_x - pos.x)
			if gap > 2.0:
				dir = (fwd + Vector3(signf(wall_x - pos.x) * 0.8, 0, 0)).normalized()
		# Keep off the walls unless riding them.
		if strategy != "wall" and absf(pos.x) > half_w - 1.5:
			dir = (dir + Vector3(-signf(pos.x) * 0.8, 0, 0)).normalized()
		_set_stick(dir, me)
		if verbose and _live_frames % 10 == 0:
			_dump(me)
		Input.action_press(&"turbo")
		_move_cool = maxf(_move_cool - delta, 0.0)
		if strategy == "straight" or threat == null:
			return
		if strategy == "wall":
			if me.is_wall_running():
				_wall_s += delta
				if threat_d < 4.0 or _wall_s > 0.6:
					_pulse(&"jump")
					_wall_jumps += 1
					_wall_s = 0.0
				return
			var half_w_gap := half_w - absf(pos.x)
			if half_w_gap < 2.5 and threat_d < 6.0 and _move_cool <= 0.0 and me.is_on_floor():
				_pulse(&"jump")
				_move_cool = 0.5
				return
		if threat_d < 3.0 and _move_cool <= 0.0:
			var roll := rng.randf()
			if roll < 0.5:
				_pulse(&"spin")
			else:
				var to_t := threat.global_position - pos
				_pulse(&"juke_left" if to_t.x < 0.0 else &"juke_right")
			_moves += 1
			_move_cool = 0.7

	func _dump(me: PlayerController) -> void:
		var drv: AIDefenseDriver = m.defense_drivers[1 - HUMAN_TEAM]
		var line := "t=%.2f carrier (%.1f,%.1f) v(%.1f,%.1f) |" % [_live_frames / 60.0, me.global_position.x,
				me.global_position.z, me.velocity.x, me.velocity.z]
		if drv.coordinator != null:
			for b in drv.coordinator.brains:
				var body: PlayerController = drv.players[b.role]
				var d := Vector2(body.global_position.x - me.global_position.x, body.global_position.z - me.global_position.z)
				line += " %s:%s d%.1f sp%.1f L%d r%.1f;" % [b.role, PlayerBrain.State.keys()[b.state], d.length(),
						Vector2(body.velocity.x, body.velocity.z).length(), body.lunge_phase, b.recover_s]
		print(line)

	## Holds the stick so the body runs toward world_dir, through the same camera
	## mapping PlayerController.stick_to_world uses.
	func _set_stick(world_dir: Vector3, me: PlayerController) -> void:
		var stick := Vector2.ZERO
		if world_dir != Vector3.ZERO:
			var cam: Node3D = me.input_camera if me != null else null
			if cam == null:
				stick = Vector2(-world_dir.x, -world_dir.z)
			else:
				var f := -cam.global_basis.z
				var r := cam.global_basis.x
				f.y = 0.0
				r.y = 0.0
				stick = Vector2(world_dir.dot(r.normalized()), -world_dir.dot(f.normalized()))
		_axis(&"move_left", &"move_right", stick.x)
		_axis(&"move_up", &"move_down", stick.y)

	func _axis(neg: StringName, pos: StringName, v: float) -> void:
		Input.action_release(neg)
		Input.action_release(pos)
		if v < -0.01:
			Input.action_press(neg, minf(-v, 1.0))
		elif v > 0.01:
			Input.action_press(pos, minf(v, 1.0))

	func _pulse(action: StringName) -> void:
		Input.action_press(action)
		_press[action] = 2

	func _release_pulses() -> void:
		for a: StringName in _press.keys():
			_press[a] -= 1
			if _press[a] <= 0:
				Input.action_release(a)
				_press.erase(a)

	func _release_all() -> void:
		for a in [&"move_left", &"move_right", &"move_up", &"move_down", &"turbo", &"jump", &"spin",
				&"juke_left", &"juke_right", &"snap"]:
			Input.action_release(a)
		_press.clear()


func _ready() -> void:
	var args := _parse(OS.get_cmdline_user_args())
	var trials := int(args.get("trials", "30"))
	var strategies: PackedStringArray = String(args.get("strategies", "straight,moves,wall")).split(",")
	var difficulty := StringName(args.get("difficulty", "pro"))
	var out: String = args.get("out", "")
	_apply_overrides(String(args.get("set", "")), difficulty)
	await get_tree().process_frame
	var report := {"difficulty": difficulty, "trials": trials, "strategies": {}}
	for strategy in strategies:
		var m := (load(MATCH_SCENE) as PackedScene).instantiate() as Match
		m.human_team = HUMAN_TEAM
		m.difficulty = difficulty
		m.match_mode = load(PRACTICE)
		add_child(m)
		var bot := Bot.new()
		bot.m = m
		bot.strategy = strategy
		bot.trials_left = trials
		bot.verbose = args.has("verbose")
		bot.rng.seed = int(args.get("seed", "7"))
		for p in PLAYS:
			bot.plays.append(load(p))
		add_child(bot)
		var guard := 0
		while not bot._ended and guard < trials * 60 * 30:
			await get_tree().physics_frame
			guard += 1
		var summary := _summarize(bot.results)
		report["strategies"][strategy] = summary
		print("snap_run_probe %s %s: TD %d/%d (%.0f%%), avg %.1f yd, avg live %.1f s, moves %.1f, wall jumps %.1f, contests %.1f (broken %.1f), lunge misses %.1f" % [
			difficulty, strategy, summary["tds"], summary["n"], summary["td_rate"] * 100.0,
			summary["avg_yards"], summary["avg_live_s"], summary["avg_moves"], summary["avg_wall_jumps"],
			summary["avg_contests"], summary["avg_broken"], summary["avg_lunge_misses"]])
		remove_child(bot)
		bot.free()
		remove_child(m)
		m.queue_free()
		await get_tree().process_frame
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report, "  "))
	get_tree().quit(0)


## --set key=value,key=value: tries a defense number without editing data. Sets
## it on the difficulty profile when the profile has it (the profile wins over
## the base tuning in a match), and on the base defense tuning.
func _apply_overrides(spec: String, difficulty: StringName) -> void:
	if spec == "":
		return
	var base: Resource = load("res://data/difficulty/defense_ai_default.tres")
	var profile: Resource = load("res://data/difficulty/%s.tres" % difficulty)
	for pair in spec.split(","):
		var kv := pair.split("=")
		if kv.size() != 2:
			continue
		var key := StringName(kv[0])
		var value := float(kv[1])
		for r: Resource in [base, profile]:
			if r != null and key in r:
				r.set(key, value)
		print("snap_run_probe override %s = %s" % [key, value])


func _summarize(results: Array[Dictionary]) -> Dictionary:
	var n := results.size()
	var tds := 0
	var yards := 0.0
	var live := 0.0
	var moves := 0.0
	var wj := 0.0
	var contests := 0.0
	var broken := 0.0
	var misses := 0.0
	for r in results:
		contests += r["contests"]
		broken += r["broken"]
		misses += r["lunge_misses"]
		tds += 1 if r["td"] else 0
		yards += r["yards"]
		live += r["live_s"]
		moves += r["moves"]
		wj += r["wall_jumps"]
	var d := maxf(n, 1)
	return {"n": n, "tds": tds, "td_rate": tds / d, "avg_yards": yards / d, "avg_live_s": live / d,
			"avg_moves": moves / d, "avg_wall_jumps": wj / d,
			"avg_contests": contests / d, "avg_broken": broken / d, "avg_lunge_misses": misses / d}


func _parse(argv: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < argv.size():
		if argv[i].begins_with("--") and i + 1 < argv.size():
			out[argv[i].substr(2)] = argv[i + 1]
			i += 2
		else:
			i += 1
	return out
