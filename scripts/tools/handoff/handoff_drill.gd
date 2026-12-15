# Handoff drill (issue #759): walks the common clip-to-clip handoffs in game at
# real speeds and measures what a per-clip motion QA cannot see.
#
#   godot --headless --path . --fixed-fps 60 res://scenes/tools/handoff_drill.tscn -- \
#       [--only run_to_stop] [--out reports/handoff] [--frames]
#
# One body on a real field is steered with the same commands a CPU body gets. The
# skeleton is sampled on the AnimationTree's mixer_applied signal, after every code
# pose, so the numbers are what is drawn. Per handoff it reports:
#   pop_deg      the biggest one-frame bone turn in the window around the handoff
#   base_deg     the biggest one-frame bone turn in the same run outside the window
#   pop_ratio    pop_deg / base_deg: above POP_RATIO_FLAG the handoff pops
#   slide_mps    median ground speed of a foot that is down (toe joint under SLIDE_HEIGHT_M)
#   slide_p95    the 95th percentile of the same
# Writes <out>/handoff_summary.csv, and with --frames <out>/<handoff>_frames.csv.
# Exit code 0, or 1 when --strict is given and a handoff pops or slides too far.
extends Node

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FIELD_SCENE := preload("res://scenes/match/field.tscn")
const EventsBus := preload("res://scripts/autoload/events.gd")
const ARENA_PATH := "res://data/arenas/capsule_7v7.tres"
const SETTLE_FRAMES := 20
## Frames either side of a handoff that count as "at the handoff".
const WINDOW_FRAMES := 8
const SLIDE_HEIGHT_M := 0.03
const POP_RATIO_FLAG := 2.5
## Pops under this turn are never flagged: a few degrees in one frame is a step.
const POP_MIN_DEG := 12.0
const SLIDE_FLAG_MPS := 0.9
## Stick strengths the steady-state slide check runs at (turbo on at 1.0).
const STEADY_STICKS: Array[float] = [0.15, 0.2, 0.25, 0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 0.9, 0.95, 1.0]

## Each handoff: a name, the frame the handoff happens on (the first frame of the
## second phase), and phases of [frames, stick yaw in degrees or null for no stick,
## turbo held]. The body faces -z (upfield), a stick yaw of 0 pushes it upfield.
const HANDOFFS: Array[Dictionary] = [
	{"name": "idle_to_run_start", "phases": [[30, null, false], [60, 0.0, false]]},
	{"name": "run_to_stop", "phases": [[60, 0.0, false], [40, null, false]]},
	# The same stop at other points of the stride: a pop can hide at one phase.
	{"name": "run_to_stop_p52", "phases": [[52, 0.0, false], [40, null, false]]},
	{"name": "run_to_stop_p56", "phases": [[56, 0.0, false], [40, null, false]]},
	{"name": "run_to_stop_p64", "phases": [[64, 0.0, false], [40, null, false]]},
	{"name": "run_to_stop_p68", "phases": [[68, 0.0, false], [40, null, false]]},
	{"name": "sprint_to_stop", "phases": [[90, 0.0, true], [40, null, false]]},
	{"name": "run_to_cut_45", "phases": [[70, 0.0, false], [50, 45.0, false]]},
	{"name": "run_to_cut_90", "phases": [[70, 0.0, false], [50, 90.0, false]]},
	{"name": "sprint_to_cut_90", "phases": [[90, 0.0, true], [50, 90.0, true]]},
	{"name": "run_to_reverse", "phases": [[70, 0.0, false], [60, 180.0, false]]},
	{"name": "stop_then_restart", "phases": [[60, 0.0, false], [25, null, false], [60, 0.0, false]]},
	{"name": "jog_to_sprint", "phases": [[60, 0.0, false], [60, 0.0, true]]},
	{"name": "sprint_to_jog", "phases": [[90, 0.0, true], [60, 0.0, false]]},
]

var _world: Node3D
var _body: PlayerController
var _skeleton: Skeleton3D
var _frames: Array[Dictionary] = []
var _rows: Array[Dictionary] = []
var _out_dir := "reports/handoff"
var _write_frames := false
var _strict := false
var _only := ""
var _toe_ids: Array[int] = []
var _bone_count := 0
var _visual: PlayerVisual


func _ready() -> void:
	if get_tree().current_scene != self:
		return
	var code: int = await run_from_args(OS.get_cmdline_user_args())
	get_tree().quit(code)


func run_from_args(args: PackedStringArray) -> int:
	var i := 0
	while i < args.size():
		match args[i]:
			"--only":
				i += 1
				_only = args[i]
			"--out":
				i += 1
				_out_dir = args[i]
			"--frames":
				_write_frames = true
			"--strict":
				_strict = true
		i += 1
	await _build_world()
	for n in [&"Idle_A", &"Jog", &"Sprint", &"carrier_idle", &"carrier_jog", &"carrier_sprint"]:
		if _visual.animation_player.has_animation(n):
			print("clip %s %.3f" % [n, _visual.animation_player.get_animation(n).length])
	for h in HANDOFFS:
		if _only != "" and not String(h.name).begins_with(_only):
			continue
		await _run_handoff(h)
	if _only == "":
		for s in STEADY_STICKS:
			await _run_steady(s)
	_write_summary()
	_teardown()
	var bad := 0
	for r in _rows:
		if r.flag != "":
			bad += 1
			printerr("handoff: %s %s" % [r.name, r.flag])
	print("handoff drill: %d rows, %d flagged" % [_rows.size(), bad])
	return 1 if _strict and bad > 0 else 0


func _build_world() -> void:
	_world = Node3D.new()
	add_child(_world)
	var field := FIELD_SCENE.instantiate()
	field.arena = load(ARENA_PATH)
	field.dressing_enabled = false
	field.props_enabled = false
	_world.add_child(field)
	var events := EventsBus.new()
	_world.add_child(events)
	var tackle := Tackle.new()
	tackle.events = events
	_world.add_child(tackle)
	_body = PLAYER_SCENE.instantiate() as PlayerController
	_body.human_controlled = false
	_body.events = events
	_body.tackle = tackle
	_world.add_child(_body)
	_skeleton = _body.find_child("Skeleton3D", true, false) as Skeleton3D
	_bone_count = _skeleton.get_bone_count()
	_visual = _body.get_node("Visual") as PlayerVisual
	_visual.animation_tree.mixer_applied.connect(_sample)
	for n in [&"LeftToes", &"RightToes"]:
		_toe_ids.append(_skeleton.find_bone(n))
	await get_tree().physics_frame


func _reset_body() -> void:
	_body.move_command = Vector3.ZERO
	_body.turbo_command = false
	_body.global_position = Vector3(0.0, 0.1, 10.0)
	_body.velocity = Vector3.ZERO
	_body.rotation.y = 0.0
	_frames.clear()


## Samples the drawn pose: every bone's local rotation, and each toe joint's world
## position.
func _sample() -> void:
	var rots := PackedFloat32Array()
	rots.resize(_bone_count * 4)
	for b in _bone_count:
		var q := _skeleton.get_bone_pose_rotation(b)
		rots[b * 4] = q.x
		rots[b * 4 + 1] = q.y
		rots[b * 4 + 2] = q.z
		rots[b * 4 + 3] = q.w
	var world := _skeleton.get_global_transform_interpolated()
	var toes: Array[Vector3] = []
	for id in _toe_ids:
		toes.append(world * _skeleton.get_bone_global_pose(id).origin)
	_frames.append({"rots": rots, "toes": toes, "speed": _body.get_speed(),
			"clip": String(_visual._move_clip)})


func _step(frames: int, yaw_deg: Variant, turbo: bool) -> void:
	if yaw_deg == null:
		_body.move_command = Vector3.ZERO
	else:
		var a := deg_to_rad(float(yaw_deg))
		_body.move_command = Vector3(-sin(a), 0.0, -cos(a))
	_body.turbo_command = turbo
	for f in frames:
		await get_tree().physics_frame


func _run_handoff(h: Dictionary) -> void:
	_reset_body()
	for f in SETTLE_FRAMES:
		await get_tree().physics_frame
	_frames.clear()
	var marks: Array[int] = []
	for p in h.phases:
		marks.append(_frames.size())
		await _step(p[0], p[1], p[2])
	marks.pop_front()
	for m in marks:
		_measure(String(h.name), m)
	if _write_frames:
		_dump_frames(String(h.name))
	if _only != "" and OS.get_cmdline_user_args().has("--trace-bone"):
		var bi := _skeleton.find_bone("RightUpperLeg")
		for f in range(maxi(marks[0] - 6, 1), mini(marks[0] + 14, _frames.size())):
			print("trace f%d speed %.2f clip %s turn %.1f" % [f, _frames[f].speed, _frames[f].clip, _turn_deg(_frames[f - 1].rots, _frames[f].rots, bi)])


func _run_steady(stick: float) -> void:
	_reset_body()
	for f in SETTLE_FRAMES:
		await get_tree().physics_frame
	_frames.clear()
	_body.move_command = Vector3(0.0, 0.0, -stick)
	_body.turbo_command = stick >= 1.0
	for f in 240:
		await get_tree().physics_frame
	# The last two seconds: the body is at its steady speed and several strides long.
	var settled: Array[Dictionary] = _frames.slice(120)
	var slide := _slide_stats(settled)
	var row := {"name": "steady_stick_%.1f" % stick, "frame": 120, "pop_deg": 0.0, "base_deg": 0.0,
			"pop_ratio": 0.0, "slide_mps": slide.median, "slide_p95": slide.p95,
			"speed": settled[settled.size() - 1].speed, "flag": ""}
	if slide.median > SLIDE_FLAG_MPS:
		row.flag = "slides %.2f m/s (median)" % slide.median
	row["bone"] = "signed %.2f contacts %d" % [slide.signed, slide.count]
	_rows.append(row)


func _turn_deg(a: PackedFloat32Array, b: PackedFloat32Array, bone: int) -> float:
	var qa := Quaternion(a[bone * 4], a[bone * 4 + 1], a[bone * 4 + 2], a[bone * 4 + 3])
	var qb := Quaternion(b[bone * 4], b[bone * 4 + 1], b[bone * 4 + 2], b[bone * 4 + 3])
	return rad_to_deg(qa.angle_to(qb))


## The biggest one-frame turn among the bones that matter for a read (fingers and
## leaf bones skipped), and which bone and frame.
func _max_turn(from: int, to: int) -> Dictionary:
	var best := {"deg": 0.0, "bone": "", "frame": from}
	for f in range(maxi(from, 1), mini(to, _frames.size())):
		for b in _bone_count:
			var n := _skeleton.get_bone_name(b)
			if n.ends_with("_leaf_l") or n.ends_with("_leaf_r") or n == "head_leaf" \
					or "Index" in n or "Little" in n or "Middle" in n or "Ring" in n or "Thumb" in n:
				continue
			var d := _turn_deg(_frames[f - 1].rots, _frames[f].rots, b)
			if d > best.deg:
				best = {"deg": d, "bone": n, "frame": f}
	return best


func _slide_stats(frames: Array[Dictionary]) -> Dictionary:
	var speeds: Array[float] = []
	var signed: Array[float] = []
	for f in range(1, frames.size()):
		for t in frames[f].toes.size():
			var a: Vector3 = frames[f - 1].toes[t]
			var b: Vector3 = frames[f].toes[t]
			# The toe joint sits a little above the sole: height is above the turf.
			if a.y < SLIDE_HEIGHT_M and b.y < SLIDE_HEIGHT_M:
				speeds.append(Vector2(b.x - a.x, b.z - a.z).length() * 60.0)
				signed.append(-(b.z - a.z) * 60.0)
	if speeds.is_empty():
		return {"mean": 0.0, "median": 0.0, "p95": 0.0, "signed": 0.0}
	speeds.sort()
	signed.sort()
	var sum := 0.0
	for s in speeds:
		sum += s
	return {"mean": sum / speeds.size(), "median": speeds[speeds.size() / 2], "count": speeds.size(), "signed": signed[signed.size() / 2], "p95": speeds[mini(int(speeds.size() * 0.95), speeds.size() - 1)]}


func _measure(name: String, mark: int) -> void:
	var lo := maxi(mark - WINDOW_FRAMES, 1)
	var hi := mark + WINDOW_FRAMES
	var at := _max_turn(lo, hi)
	var base := _max_turn(1, lo)
	var base_after := _max_turn(hi, _frames.size())
	var base_deg := maxf(base.deg, base_after.deg)
	var slide := _slide_stats(_frames.slice(lo, hi))
	var ratio: float = at.deg / maxf(base_deg, 1.0)
	var row := {"name": name, "frame": mark, "pop_deg": at.deg, "base_deg": base_deg,
			"pop_ratio": ratio, "slide_mps": slide.median, "slide_p95": slide.p95,
			"speed": _frames[mini(mark, _frames.size() - 1)].speed, "flag": "",
			"bone": at.bone, "at_frame": at.frame,
			"clip": "%s>%s" % [_frames[maxi(mark - 1, 0)].clip, _frames[mini(mark + 3, _frames.size() - 1)].clip]}
	var flags: Array[String] = []
	if at.deg >= POP_MIN_DEG and ratio > POP_RATIO_FLAG:
		flags.append("pops %.0f deg on %s (%.1fx its steady %.0f)" % [at.deg, at.bone, ratio, base_deg])
	if slide.median > SLIDE_FLAG_MPS:
		flags.append("slides %.2f m/s (median)" % slide.median)
	row.flag = "; ".join(flags)
	_rows.append(row)


func _dump_frames(name: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out_dir) if not _out_dir.is_absolute_path() else _out_dir)
	var path := _out_dir.path_join("%s_frames.csv" % name)
	if not _out_dir.is_absolute_path():
		path = ProjectSettings.globalize_path("res://" + path)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line("frame,speed,left_toe_x,left_toe_y,left_toe_z,right_toe_x,right_toe_y,right_toe_z")
	for i in _frames.size():
		var fr: Dictionary = _frames[i]
		f.store_line("%d,%.3f,%s" % [i, fr.speed, ",".join(PackedStringArray(
				[str(fr.toes[0].x), str(fr.toes[0].y), str(fr.toes[0].z),
				str(fr.toes[1].x), str(fr.toes[1].y), str(fr.toes[1].z)]))])


func _write_summary() -> void:
	var dir := _out_dir if _out_dir.is_absolute_path() else ProjectSettings.globalize_path("res://" + _out_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("handoff_summary.csv"), FileAccess.WRITE)
	f.store_line("handoff,frame,speed,pop_deg,base_deg,pop_ratio,slide_mps,slide_p95,bone,flag")
	for r in _rows:
		var line := "%s,%d,%.2f,%.1f,%.1f,%.2f,%.3f,%.3f,%s@%s %s,%s" % [r.name, r.frame, r.speed,
				r.pop_deg, r.base_deg, r.pop_ratio, r.slide_mps, r.slide_p95,
				r.get("bone", ""), r.get("at_frame", 0), r.get("clip", ""), r.flag]
		f.store_line(line)
		print(line)


func _teardown() -> void:
	if _world != null:
		_world.queue_free()
