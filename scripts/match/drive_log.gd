# Structured Drive Chart & Play-by-Play Log (issue #344).
# Pure RefCounted, read-only, JSON-safe: records every play and completed drive
# in a match (start spot, play count, net yards, elapsed time, drive result,
# and per-play records with play name, down/distance, yards, and big-play flags).
class_name DriveLog
extends RefCounted

enum Result { IN_PROGRESS, TOUCHDOWN, TURNOVER_ON_DOWNS, INTERCEPTION, FUMBLE, SAFETY, END_OF_HALF, GAME_END }

var drives: Array[Dictionary] = []
var _active: Dictionary = {}


func reset() -> void:
	drives.clear()
	_active = {}


func active_drive() -> Dictionary:
	return _active


func drive_count() -> int:
	return drives.size() + (0 if _active.is_empty() else 1)


func start_drive(team: int, start_yd: float, quarter: int, clock_s: float) -> void:
	if not _active.is_empty():
		finish_drive(Result.END_OF_HALF, clock_s)
	_active = {
		"drive_number": drives.size() + 1,
		"team": team,
		"start_yd": start_yd,
		"quarter": quarter,
		"start_clock_s": clock_s,
		"end_clock_s": clock_s,
		"net_yards": 0.0,
		"result": Result.IN_PROGRESS,
		"plays": [],
	}


func record_play(down: int, to_go_yd: float, play_name: String, yards_gained: float,
		elapsed_s: float, flags: Array[StringName] = []) -> void:
	if _active.is_empty():
		return
	var flag_strings: Array[String] = []
	for f in flags:
		flag_strings.append(String(f))
	(_active["plays"] as Array).append({
		"down": down,
		"to_go_yd": to_go_yd,
		"play_name": play_name,
		"yards": yards_gained,
		"elapsed_s": maxf(elapsed_s, 0.0),
		"flags": flag_strings,
	})
	_active["net_yards"] = float(_active["net_yards"]) + yards_gained
	_active["end_clock_s"] = maxf(float(_active["end_clock_s"]) - maxf(elapsed_s, 0.0), 0.0)


func finish_drive(result: Result, end_clock_s: float = -1.0) -> Dictionary:
	if _active.is_empty():
		return {}
	_active["result"] = result
	if end_clock_s >= 0.0:
		_active["end_clock_s"] = end_clock_s
	var completed := _active
	drives.append(completed)
	_active = {}
	return completed


## Returns all completed drives for a specific team.
func drives_for_team(team: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in drives:
		if int(d["team"]) == team:
			out.append(d)
	return out


## Total plays logged across all completed and active drives.
func total_plays() -> int:
	var n := 0
	for d in drives:
		n += (d["plays"] as Array).size()
	if not _active.is_empty():
		n += (_active["plays"] as Array).size()
	return n


## Short human-readable recap string for one drive (e.g. "4 plays, 40 yd, TD").
static func summarize_drive(drive: Dictionary) -> String:
	if drive.is_empty():
		return ""
	var count := (drive.get("plays", []) as Array).size()
	var yds := roundi(float(drive.get("net_yards", 0.0)))
	var res := _result_label(int(drive.get("result", Result.IN_PROGRESS)))
	return "%d %s, %d yd, %s" % [count, "play" if count == 1 else "plays", yds, res]


static func _result_label(result: int) -> String:
	match result:
		Result.TOUCHDOWN: return "TD"
		Result.TURNOVER_ON_DOWNS: return "DOWNS"
		Result.INTERCEPTION: return "INT"
		Result.FUMBLE: return "FUMBLE"
		Result.SAFETY: return "SAFETY"
		Result.END_OF_HALF: return "HALF"
		Result.GAME_END: return "END"
	return "LIVE"


func to_dict() -> Dictionary:
	return {
		"drives": drives.duplicate(true),
		"active": _active.duplicate(true),
	}


static func from_dict(d: Dictionary) -> DriveLog:
	var log := DriveLog.new()
	var saved_drives: Variant = d.get("drives", [])
	if saved_drives is Array:
		for item in saved_drives:
			if item is Dictionary:
				log.drives.append((item as Dictionary).duplicate(true))
	var saved_active: Variant = d.get("active", {})
	if saved_active is Dictionary and not (saved_active as Dictionary).is_empty():
		log._active = (saved_active as Dictionary).duplicate(true)
	return log
