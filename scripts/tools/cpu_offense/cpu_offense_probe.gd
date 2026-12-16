# CPU offense probe: plays a real CPU-vs-CPU match (the live Match scene, real
# bodies, ball and tackles) headless and measures how the CPU offense plays.
#
#   godot --headless --path . --fixed-fps 60 res://scenes/tools/cpu_offense_probe.tscn -- \
#       [--plays 120] [--seed 1] [--difficulty pro] [--out reports/cpu_offense] [--legacy] [--set field=value]
#
# Per pass play (category PASS or TRICK) it records:
#   throw_s      seconds from the snap to the release, or -1 with no throw
#   open_s       seconds the CPU QB held a throwable ball while a receiver in his read
#                order had OPEN_SEP_YD or more to the nearest defender
#   first_open_s seconds from the snap until a receiver first got that open (-1 never)
#   result       throw / throw_away / sack / scramble / other
#   pass         caught / incomplete / intercepted for a throw
# Per CPU ball carrier (a run, a catch, a scramble):
#   juke, spin, stiff_arm, truck, hurdle and style move counts, and whether a defender
#   came within THREAT_YD (a carry with a chance to use a move).
#   yards        gained on the play (-99 when the defense ended with the ball)
# Writes <out>/summary.json and <out>/plays.csv and prints the summary. A tool, not a
# test: the numbers depend on tuning and move when the game does.
extends Node

const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const OPEN_SEP_YD := 3.0
const THREAT_YD := 3.0

var _target_plays := 120
var _seed := 1
var _difficulty: StringName = &""
var _out_dir := "reports/cpu_offense"
## --legacy: the CPU offense without the quick release and the new carrier moves
## (their tuning fields at 0), for a before/after on the same code.
var _legacy := false
## --set key=value (repeatable): an OffenseAITuning field for both teams, to try a tuning.
var _overrides: Dictionary = {}

## The OffenseAITuning fields --legacy turns off.
const LEGACY_ZERO: Array[StringName] = [&"qb_look_interval_s", &"qb_first_look_s",
	&"qb_wide_open_separation_yd", &"qb_hot_pressure_radius_yd", &"qb_scramble_throw_separation_yd",
	&"carrier_move_stiff_arm_weight", &"carrier_move_hurdle_weight", &"carrier_move_style_chance",
	&"carrier_style_run_chance"]

var _match: Match
var _frames := 0
var _plays: Array[Dictionary] = []
var _carries: Array[Dictionary] = []
var _cur: Dictionary = {}
var _carry: Dictionary = {}
var _carry_body: PlayerController = null
var _live := false
var _snap_frame := 0
var _hooked: Dictionary = {}
var _team_of: Dictionary = {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var a := args[i]
		var v := args[i + 1] if i + 1 < args.size() else ""
		match a:
			"--plays":
				_target_plays = v.to_int()
				i += 1
			"--seed":
				_seed = v.to_int()
				i += 1
			"--difficulty":
				_difficulty = StringName(v)
				i += 1
			"--set":
				var kv := v.split("=")
				if kv.size() == 2:
					_overrides[StringName(kv[0])] = kv[1].to_float()
				i += 1
			"--legacy":
				_legacy = true
				i -= 1
			"--out":
				_out_dir = v
				i += 1
		i += 1
	_spawn()


func _spawn() -> void:
	if _match != null and is_instance_valid(_match):
		remove_child(_match)
		_match.free()
	_hooked.clear()
	_team_of.clear()
	_match = MATCH_SCENE.instantiate() as Match
	_match.human_team = -1
	_match.seed_value = _seed
	_seed += 1
	if _difficulty != &"":
		_match.difficulty = _difficulty
	add_child(_match)
	if _legacy or not _overrides.is_empty():
		for t: DifficultyRamp.Tunings in _match.team_ai:
			var o := t.offense.duplicate() as OffenseAITuning
			if _legacy:
				for key in LEGACY_ZERO:
					o.set(key, 0.0)
			for key: StringName in _overrides:
				o.set(key, _overrides[key])
			t.offense = o
	_match.finished.connect(func(_a: int, _b: int) -> void: call_deferred("_spawn"))
	var bus: Node = _match.events if _match.events != null else Events
	# The Events autoload outlives each match: connect once.
	if not bus.match_phase_changed.is_connected(_on_phase):
		bus.match_phase_changed.connect(_on_phase)
		bus.match_ball_spotted.connect(_on_spotted)
	_match.ball.thrown.connect(_on_thrown)
	_match.ball.caught.connect(func(_c: BallCatcher) -> void: _pass_result(&"caught"))
	_match.ball.wall_caught.connect(func(_c: BallCatcher) -> void: _pass_result(&"caught"))
	_match.ball.incomplete.connect(func() -> void: _pass_result(&"incomplete"))
	_match.ball.intercepted.connect(func(_c: BallCatcher) -> void: _pass_result(&"intercepted"))
	_match.ball.thrown_away.connect(func(_l: Vector3) -> void: _mark(&"throw_away"))
	_match.sack_detector.sacked.connect(func(_p: Node3D, _t: Node3D, _y: float) -> void: _mark(&"sack"))
	for t in _match.rosters.size():
		for body: PlayerController in _match.rosters[t]:
			_team_of[body] = t
			_hook(body)


func _hook(body: PlayerController) -> void:
	if _hooked.has(body):
		return
	_hooked[body] = true
	body.juked.connect(func(_s: int) -> void: _count(body, &"juke"))
	body.spun.connect(func() -> void: _count(body, &"spin"))
	body.stiff_armed.connect(func() -> void: _count(body, &"stiff_arm"))
	body.trucked.connect(func() -> void: _count(body, &"truck"))
	body.hurdled.connect(func() -> void: _count(body, &"hurdle"))
	body.move_recorded.connect(func(r: CarrierMoveRecord) -> void:
		if r.style:
			_count(body, &"style"))


func _count(body: PlayerController, key: StringName) -> void:
	if body != _carry_body or _carry.is_empty():
		return
	_carry[key] = int(_carry.get(key, 0)) + 1


func _now_s() -> float:
	return float(_frames - _snap_frame) / float(Engine.physics_ticks_per_second)


func _mark(result: StringName) -> void:
	if _cur.is_empty() or _cur["result"] != &"other":
		return
	_cur["result"] = result


func _on_spotted(spot_yd: float, defense_has_ball: bool) -> void:
	if _plays.is_empty() or not is_nan(float(_plays.back()["yards"])):
		return
	_plays.back()["yards"] = -99.0 if defense_has_ball else spot_yd - float(_plays.back()["los_team_yd"])


func _pass_result(what: StringName) -> void:
	if not _cur.is_empty() and _cur["throw_s"] >= 0.0 and _cur["pass"] == &"":
		_cur["pass"] = what


func _on_thrown(_r: BallCatcher, _lob: bool) -> void:
	if _cur.is_empty() or _cur["throw_s"] >= 0.0:
		return
	_cur["throw_s"] = _now_s()
	_mark(&"throw")


func _on_phase(phase: int, _prev: int, _try: bool) -> void:
	if phase == MatchStateMachine.Phase.LIVE:
		_live = true
		_snap_frame = _frames
		var play := _match.offense_play
		_cur = {"name": play.display_name if play != null else "",
				"category": int(play.category) if play != null else -1,
				"throw_s": -1.0, "open_s": 0.0, "first_open_s": -1.0, "result": &"other",
				"scramble_s": -1.0, "len_s": 0.0, "pass": &"", "yards": NAN,
				"los_team_yd": _match.to_team_yd(_match.los_field_yd, _match.offense_team)}
	elif _live:
		_live = false
		_end_carry()
		if not _cur.is_empty():
			_cur["len_s"] = _now_s()
			_plays.append(_cur)
		_cur = {}
		if _plays.size() >= _target_plays:
			_finish()


func _physics_process(_delta: float) -> void:
	_frames += 1
	if not _live or _cur.is_empty():
		return
	var off := _match.offense_team
	var driver: AIOffenseDriver = _match.offense_drivers[off]
	var ball := _match.ball
	var carrier := _carrier(ball)
	if carrier != _carry_body:
		_end_carry()
		if carrier != null:
			_carry_body = carrier
			_carry = {"role": _role_of(driver, carrier), "threat": false, "team": int(_team_of.get(carrier, -1))}
	if carrier != null and not _carry.is_empty() and _nearest_enemy_yd(carrier) <= THREAT_YD:
		_carry["threat"] = true
	var coord := driver.coordinator
	if coord == null or coord.qb == null or _cur["category"] == Play.Category.RUN:
		return
	if coord.qb.last_decision == QBAI.Decision.SCRAMBLE and _cur["scramble_s"] < 0.0:
		_cur["scramble_s"] = _now_s()
		_mark(&"scramble")
	var qb_body: PlayerController = driver.players.get(coord.qb.role)
	if qb_body == null or carrier != qb_body or not ball.can_throw():
		return
	for role: StringName in coord.qb.read_order:
		var rec: PlayerController = driver.players.get(role)
		if rec != null and _nearest_enemy_yd(rec) >= OPEN_SEP_YD:
			_cur["open_s"] += 1.0 / float(Engine.physics_ticks_per_second)
			if _cur["first_open_s"] < 0.0:
				_cur["first_open_s"] = _now_s()
			break


func _end_carry() -> void:
	if not _carry.is_empty():
		_carries.append(_carry)
	_carry = {}
	_carry_body = null


func _carrier(ball: Ball) -> PlayerController:
	if ball.state != Ball.State.HELD or ball.holder == null or not is_instance_valid(ball.holder):
		return null
	return ball.holder as PlayerController if ball.holder is PlayerController \
			else ball.holder.get_parent() as PlayerController


func _role_of(driver: AIOffenseDriver, body: PlayerController) -> String:
	for role: StringName in driver.players:
		if driver.players[role] == body:
			return String(role)
	return "def"


func _nearest_enemy_yd(body: PlayerController) -> float:
	var best := INF
	var team := int(_team_of.get(body, -1))
	for t in _match.rosters.size():
		if t == team:
			continue
		for other: PlayerController in _match.rosters[t]:
			if true:
				var d := Vector2(other.global_position.x - body.global_position.x,
						other.global_position.z - body.global_position.z).length()
				best = minf(best, d)
	return best / ArenaData.YARDS_TO_METERS


func _finish() -> void:
	var s := summarize(_plays, _carries)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out_dir) \
			if not _out_dir.begins_with("/") else _out_dir)
	var base := _out_dir if _out_dir.begins_with("/") else "res://" + _out_dir
	var f := FileAccess.open(base + "/summary.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(s, "  "))
	var csv := FileAccess.open(base + "/plays.csv", FileAccess.WRITE)
	if csv != null:
		csv.store_line("name,category,result,pass,yards,throw_s,first_open_s,open_s,scramble_s,len_s")
		for p in _plays:
			csv.store_line("%s,%d,%s,%s,%.1f,%.2f,%.2f,%.2f,%.2f,%.2f" % [p["name"], p["category"], p["result"],
					p["pass"], p["yards"], p["throw_s"], p["first_open_s"], p["open_s"], p["scramble_s"], p["len_s"]])
	print("CPU_OFFENSE_SUMMARY ", JSON.stringify(s))
	get_tree().quit()


## The headline numbers from the per-play and per-carry records.
static func summarize(plays: Array[Dictionary], carries: Array[Dictionary]) -> Dictionary:
	var passes := 0
	var pass_yd := 0.0
	var pass_n := 0
	var run_yd := 0.0
	var run_n := 0
	for p in plays:
		var y := float(p["yards"])
		if is_nan(y) or y <= -99.0:
			continue
		if p["category"] == Play.Category.RUN:
			run_yd += y
			run_n += 1
		else:
			pass_yd += y
			pass_n += 1
	var results := {}
	var throw_times: Array[float] = []
	var thrown := 0
	var caught := 0
	var picks := 0
	var open_not_thrown := 0
	var open_total := 0.0
	for p in plays:
		if p["category"] == Play.Category.RUN:
			continue
		passes += 1
		results[String(p["result"])] = int(results.get(String(p["result"]), 0)) + 1
		if p["throw_s"] >= 0.0:
			throw_times.append(p["throw_s"])
			thrown += 1
			caught += 1 if p["pass"] == &"caught" else 0
			picks += 1 if p["pass"] == &"intercepted" else 0
		open_total += p["open_s"]
		if p["open_s"] >= 1.0 and p["throw_s"] < 0.0:
			open_not_thrown += 1
	throw_times.sort()
	var moves := {"juke": 0, "spin": 0, "stiff_arm": 0, "truck": 0, "hurdle": 0, "style": 0}
	var threatened := 0
	var with_move := 0
	for c in carries:
		if not c["threat"]:
			continue
		threatened += 1
		var any := false
		for k: String in moves:
			moves[k] += int(c.get(StringName(k), 0))
			any = any or int(c.get(StringName(k), 0)) > 0
		if any:
			with_move += 1
	var share := func(n: int, d: int) -> float: return snappedf(float(n) / float(d), 0.001) if d > 0 else 0.0
	return {
		"plays": plays.size(),
		"yards_per_pass_play": snappedf(pass_yd / float(pass_n), 0.1) if pass_n > 0 else 0.0,
		"yards_per_run_play": snappedf(run_yd / float(run_n), 0.1) if run_n > 0 else 0.0,
		"pass_plays": passes,
		"results": results,
		"sack_rate": share.call(int(results.get("sack", 0)), passes),
		"throw_rate": share.call(int(results.get("throw", 0)), passes),
		"scramble_rate": share.call(int(results.get("scramble", 0)), passes),
		"completion_rate": share.call(caught, thrown),
		"interception_rate": share.call(picks, thrown),
		"median_throw_s": snappedf(throw_times[throw_times.size() / 2], 0.01) if not throw_times.is_empty() else -1.0,
		"avg_open_held_s": snappedf(open_total / float(passes), 0.01) if passes > 0 else 0.0,
		"open_1s_not_thrown_rate": share.call(open_not_thrown, passes),
		"threatened_carries": threatened,
		"carries_with_move_rate": share.call(with_move, threatened),
		"moves": moves,
	}
