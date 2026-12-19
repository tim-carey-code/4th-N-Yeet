# Human defense probe: how does it go when a person plays defense? A scripted
# "human" plays one defender through the real match scene (Practice mode, real
# input actions, real tackles, auto-switch on) against the CPU offense, while
# the other defenders are the CPU's. Each trial is one snap.
#
# Strategies (all hold Turbo while chasing):
# - cpu:    no human at all (CPU v CPU); the baseline.
# - idle:   the human never touches the stick (how much the CPU 6 do alone).
# - chase:  steer at the carrier's lead point, press tackle inside press_m.
# - bighit: chase, with Turbo held on the tackle press (big hit attempt).
# - dive:   chase, dive tackle inside dive_m.
#
# Run (Godot on PATH, project imported):
#   godot --headless --fixed-fps 60 --path . res://tools/godot/defense_probe.tscn \
#       -- --trials 60 --strategies cpu,chase,bighit --yeet off --out /tmp/defense.json
# --set name=value,... overrides a HumanControl, TackleTuning or DefenseAITuning
# number for the run (tuning resources are shared, so it lasts the whole run).
# --yeet off turns the Yeet Meter off: in Practice the offense never gives the
# ball back, so its Yeet mode (every one-on-one tackle bounces) runs far more
# often than in a real game.
# Prints one line per strategy: yards per play, TD rate, how the human's tackle
# presses ended (no lunge, whiffed, broken, stumble, grabbed, wrap, big hit),
# and hit tiers of his downs. A bot, not a person: a before/after gauge.
extends Node

const MATCH_SCENE := "res://scenes/match/match.tscn"
const PRACTICE := "res://data/rules/mode_practice.tres"
const HUMAN_TEAM := 1


class Bot:
	extends Node

	var m: Match
	var strategy := "chase"
	var trials_left := 0
	var results: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	var press_m := 2.2
	var dive_m := 3.2
	var verbose := false
	var yeet_off := false
	## [name, value] pairs set on HumanControl, TackleTuning and DefenseAITuning.
	var overrides: Array = []

	var _trial := 0
	var _phase_was := -1
	var _live_frames := 0
	var _reset_next := false
	var _press: Dictionary = {}
	var _ended := false
	var _hooked := false
	var _los_z := 0.0
	var _dir := 1.0
	var _max_gain := 0.0
	var _cool := 0.0
	var _r: Dictionary = {}
	var _scored := false
	var _to_goal := 25.0

	func _ready() -> void:
		process_physics_priority = -100

	var _pressed_body: Node3D = null
	var _pressed_at := -100
	var _cur_was: Node3D = null

	## The body the human pressed tackle with in the last second (auto-switch can
	## move the stick to another body mid-lunge), or the current one.
	func _is_human(body: Node3D) -> bool:
		return body == _pressed_body and _live_frames - _pressed_at < 60

	func _hook() -> void:
		_hooked = true
		for kv: Array in overrides:
			if m.human_control != null and kv[0] in m.human_control:
				m.human_control.set(kv[0], kv[1])
			for r: Resource in [m.tackle.tuning, m.setup.defense_ai]:
				if r != null and kv[0] in r:
					r.set(kv[0], kv[1])
		if yeet_off and m.yeet_meter != null and m.yeet_meter.meter != null:
			m.yeet_meter.meter.enabled = false
		var t := m.tackle
		t.tackle_resolved.connect(func(_c: Node3D, tk: Node3D, o: int) -> void:
			if m.get_phase() != MatchStateMachine.Phase.LIVE:
				return
			var key := "h_" if _is_human(tk) else "c_"
			_r[key + Tackle.Outcome.keys()[o]] = int(_r.get(key + Tackle.Outcome.keys()[o], 0)) + 1)
		t.move_beat_tackle.connect(func(_c: Node3D, tk: Node3D, mv: int) -> void:
			var key: String = ("h_" if _is_human(tk) else "c_") + "evade_" + str(CarrierMoves.State.keys()[mv])
			_r[key] = int(_r.get(key, 0)) + 1)
		t.wall_iframes_beat_tackle.connect(func(_c: Node3D, tk: Node3D) -> void:
			var key: String = ("h_" if _is_human(tk) else "c_") + "evade_wall"
			_r[key] = int(_r.get(key, 0)) + 1)
		t.broken_tackle_contact.connect(func(_c: Node3D, tk: Node3D, armor: bool) -> void:
			var key: String = ("h_" if _is_human(tk) else "c_") + ("armor" if armor else "contest_broken")
			_r[key] = int(_r.get(key, 0)) + 1)
		t.grab_started.connect(func(_c: Node3D, tk: Node3D, _w: float) -> void:
			var key := "h_GRAB" if _is_human(tk) else "c_GRAB"
			_r[key] = int(_r.get(key, 0)) + 1)
		t.hit_landed.connect(func(_c: Node3D, tk: Node3D, _o: int, tier: int, closing: float) -> void:
			if _is_human(tk):
				_r["h_tier"] = tier
				_r["h_closing"] = closing)
		t.carrier_down.connect(func(_c: Node3D, _o: int) -> void:
			if not _r.has("down_by"):
				_r["down_by"] = "human" if _r.has("h_last") else "cpu")
		t.tackle_attempted.connect(func(_c: Node3D, tk: Node3D, _a: int) -> void:
			if _is_human(tk):
				_r["h_last"] = true
			else:
				_r.erase("h_last"))
		for body: PlayerController in m.rosters[HUMAN_TEAM]:
			body.tackle_lunge_missed.connect(func(_a: int, _n: Tackle, _d: DefenseAITuning) -> void:
				if body == _pressed_body:
					_r["h_whiff"] = int(_r.get("h_whiff", 0)) + 1)
		var bus: Node = m.events if m.events != null else get_node(^"/root/Events")
		bus.match_scored.connect(func(team: int, _k: int, _p: int, _a: int, _b: int) -> void:
			if team != HUMAN_TEAM:
				_scored = true)

	func _physics_process(delta: float) -> void:
		if _ended:
			return
		if not _hooked and m.tackle != null:
			_hook()
		_release_pulses()
		var phase := m.get_phase()
		if _reset_next:
			_reset_next = false
			_release_all()
			if trials_left <= 0:
				_ended = true
				return
			m.practice_reset_play(false)
			return
		if phase == MatchStateMachine.Phase.PLAY_CALL and m._human_calling:
			if m.offense_team == HUMAN_TEAM and m.human_team >= 0:
				m.practice_swap_sides()
				return
			var book: Array[Play] = m.setup.defense_playbook
			m._on_play_selected(book[_trial % book.size()], false, -1)
		elif phase == MatchStateMachine.Phase.PRE_SNAP:
			_start_trial_state()
		elif phase == MatchStateMachine.Phase.LIVE:
			_live_frames += 1
			_track()
			_drive(delta)
		if _phase_was == MatchStateMachine.Phase.LIVE and phase != MatchStateMachine.Phase.LIVE:
			_finish_trial()
		_phase_was = phase

	func _start_trial_state() -> void:
		_live_frames = 0
		_pressed_body = null
		_cur_was = null
		_max_gain = 0.0
		_r = {}
		_scored = false
		_cool = 0.0
		_dir = float(Match.attack_dir_of(m.offense_team))
		_los_z = m._los_marker.global_position.z
		_to_goal = m.setup.arena.field_length_yd - m.rules.get_spot_yd()

	func _track() -> void:
		var h := m.ball.holder
		if h == null or not is_instance_valid(h) or m.ball.holding_team() != m.offense_team:
			return
		_max_gain = maxf(_max_gain, (h.global_position.z - _los_z) * _dir / ArenaData.YARDS_TO_METERS)

	func _finish_trial() -> void:
		var r := _r.duplicate()
		r["yards"] = _max_gain
		r["td"] = _scored or _max_gain >= _to_goal - 0.5
		r["live_s"] = _live_frames / 60.0
		results.append(r)
		trials_left -= 1
		_trial += 1
		_reset_next = true

	## One frame of the scripted human defender.
	func _drive(delta: float) -> void:
		_cool = maxf(_cool - delta, 0.0)
		if strategy == "cpu" or strategy == "idle":
			return
		var me := m.human_control.current if m.human_control != null else null
		var ball := m.ball
		if me == null:
			_set_stick(Vector3.ZERO, null)
			return
		if _cur_was != null and me != _cur_was:
			_r["h_switches"] = int(_r.get("h_switches", 0)) + 1
			if _cur_was == _pressed_body and _pressed_body is PlayerController \
					and (_pressed_body as PlayerController).is_in_tackle_lunge():
				_r["h_switch_mid_lunge"] = int(_r.get("h_switch_mid_lunge", 0)) + 1
				if verbose:
					print("mid-lunge switch: ball state %d holder %s lunge %d" % [m.ball.state,
							m.ball.holder, (_pressed_body as PlayerController).lunge_phase])
		_cur_was = me
		var target: Vector3
		var carrier: PlayerController = null
		if ball.state == Ball.State.HELD and ball.holder != null and ball.holding_team() != HUMAN_TEAM:
			carrier = ball.holder as PlayerController
			if carrier == null:
				carrier = ball.holder.get_parent() as PlayerController
		if carrier != null:
			var to := carrier.global_position - me.global_position
			to.y = 0.0
			var my_speed := maxf(Vector2(me.velocity.x, me.velocity.z).length(), 6.0)
			var lead := clampf(to.length() / my_speed, 0.0, 0.6)
			target = carrier.global_position + Vector3(carrier.velocity.x, 0, carrier.velocity.z) * lead
		elif ball.state == Ball.State.IN_FLIGHT:
			target = ball.position_in(ball.flight_time_left())
		else:
			target = ball.global_position
		var d := target - me.global_position
		d.y = 0.0
		_set_stick(d.normalized() if d.length() > 0.2 else Vector3.ZERO, me)
		Input.action_press(&"turbo")
		if verbose and carrier != null and _live_frames % 6 == 0:
			print("t=%.2f me %s dist %.2f lunge %d rec %.2f act %s" % [_live_frames / 60.0, me.name,
					me.global_position.distance_to(carrier.global_position), me.lunge_phase,
					m.human_tackle.recover_s, m._gameplay_input.action])
		if carrier == null or _cool > 0.0:
			return
		var dist := Vector2(carrier.global_position.x - me.global_position.x,
				carrier.global_position.z - me.global_position.z).length()
		if strategy == "dive" and dist < dive_m:
			_pulse(&"dive_tackle")
			_pressed_body = me
			_pressed_at = _live_frames
			_r["h_press"] = int(_r.get("h_press", 0)) + 1
			_cool = 0.4
		elif (strategy == "chase" or strategy == "bighit") and dist < press_m:
			if strategy == "chase":
				Input.action_release(&"turbo")
			_pulse(&"tackle")
			_pressed_body = me
			_pressed_at = _live_frames
			_r["h_press"] = int(_r.get("h_press", 0)) + 1
			_cool = 0.4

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
		for a in [&"move_left", &"move_right", &"move_up", &"move_down", &"turbo", &"tackle",
				&"dive_tackle"]:
			Input.action_release(a)
		_press.clear()


func _ready() -> void:
	var args := _parse(OS.get_cmdline_user_args())
	var trials := int(args.get("trials", "40"))
	var strategies: PackedStringArray = String(args.get("strategies", "cpu,chase,bighit,dive")).split(",")
	var difficulty := StringName(args.get("difficulty", "pro"))
	var out: String = args.get("out", "")
	await get_tree().process_frame
	var report := {"difficulty": difficulty, "trials": trials, "strategies": {}}
	for strategy in strategies:
		var m := (load(MATCH_SCENE) as PackedScene).instantiate() as Match
		m.human_team = -1 if strategy == "cpu" else HUMAN_TEAM
		m.difficulty = difficulty
		m.match_mode = load(PRACTICE)
		add_child(m)
		var bot := Bot.new()
		bot.m = m
		bot.strategy = strategy
		bot.trials_left = trials
		bot.verbose = args.has("verbose")
		bot.yeet_off = args.get("yeet", "on") == "off"
		for pair: String in String(args.get("set", "")).split(",", false):
			var kv := pair.split("=")
			if kv.size() == 2:
				bot.overrides.append([StringName(kv[0]), float(kv[1])])
		bot.press_m = float(args.get("press_m", "2.2"))
		bot.rng.seed = int(args.get("seed", "7"))
		add_child(bot)
		var guard := 0
		while not bot._ended and guard < trials * 60 * 40:
			await get_tree().physics_frame
			guard += 1
		var summary := _summarize(bot.results)
		report["strategies"][strategy] = summary
		print("defense_probe %s %s: %s" % [difficulty, strategy, JSON.stringify(summary)])
		remove_child(bot)
		bot.free()
		remove_child(m)
		m.queue_free()
		await get_tree().process_frame
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report, "  "))
	get_tree().quit(0)


func _summarize(results: Array[Dictionary]) -> Dictionary:
	var n := maxf(results.size(), 1)
	var sums := {}
	var tds := 0
	var yards := 0.0
	var big_plays := 0
	var human_downs := 0
	var tiers := [0, 0, 0, 0, 0]
	for r in results:
		yards += float(r["yards"])
		if float(r["yards"]) >= 15.0:
			big_plays += 1
		if r["td"]:
			tds += 1
		if r.get("down_by", "") == "human":
			human_downs += 1
		if r.has("h_tier"):
			tiers[int(r["h_tier"])] += 1
		for k: String in r.keys():
			if k.begins_with("h_") and typeof(r[k]) == TYPE_INT and k != "h_tier":
				sums[k] = int(sums.get(k, 0)) + int(r[k])
			elif k.begins_with("c_"):
				sums[k] = int(sums.get(k, 0)) + int(r[k])
	var ys: Array[float] = []
	for r in results:
		ys.append(float(r["yards"]))
	ys.sort()
	return {"median_yd": snappedf(ys[ys.size() / 2], 0.1) if not ys.is_empty() else 0.0,
			"live_s": snappedf(results.reduce(func(a: float, r: Dictionary) -> float: return a + float(r["live_s"]), 0.0) / n, 0.1),
			"n": results.size(), "ypp": snappedf(yards / n, 0.1), "td_rate": snappedf(tds / n, 0.01),
			"big_play_rate": snappedf(big_plays / n, 0.01), "human_downs": human_downs,
			"human_tiers": tiers, "counts": sums}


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
